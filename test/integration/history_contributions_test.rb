require "test_helper"
require "minitest/mock"
require "support/history_examples"

class HistoryContributionsTest < ActionDispatch::IntegrationTest
  include HistoryExamples
  REFERENCE = "H-123456789ABC"
  HEADERS = { "Accept" => "application/json" }.freeze

  setup do
    @settings = %i[public_site_edition public_site_launch_ready ga4_measurement_id].index_with { |k| Rails.configuration.x.public_send(k) }
    Rails.configuration.x.public_site_edition = "v1"
    Rails.configuration.x.public_site_launch_ready = true
    Rails.configuration.x.ga4_measurement_id = "G-1234567890"
  end

  teardown do
    @settings.each { |key, value| Rails.configuration.x.public_send("#{key}=", value) }
  end

  test "one page explains each kind, follow up, sources and permission before sending" do
    Publishing::Client.stub(:new, -> { flunk "No publisher for private submissions" }) do
      %w[photos story fix identify].each do |kind|
        get history_contribution_path(kind:)
        assert_response :success
        assert_private
        assert_select "header .launch-nav a[aria-current=page][href=?]", history_explore_path
        assert_select "form#contribution[method=post][enctype='multipart/form-data'][action=?]", history_contribution_path
        assert_select "nav.hc-types a", count: 4
        assert_select ".hc-types a[aria-current=true][data-kind=?]", kind
        assert_select "input#f-full_name[required][autocomplete=name]"
        assert_select "input#f-email[type=email][required]"
        assert_select "input#f-phone[type=tel]:not([required])"
        assert_select "#f-permission[required], #f-complete[required]", count: 2
        assert_select ".hc-example [data-kinds=?]:not([hidden])", kind
        assert_select "button[type=submit]", text: "Send to Post 165"
        assert_select "input[name*='follow_up']", count: 0
        assert_includes response.body, "can’t research leads"
        assert_includes response.body, "private review"
        assert_includes response.body, "full name and email for follow-up"
        assert_not_includes response.body, "googletagmanager"
        assert_not_includes response.body, "history_submissions/intake"
      end
    end
  end

  test "item-specific forms keep the approved title, original and target, rejecting unknowns" do
    [ [ "fix", "see-corps-connie" ], [ "identify", "source-corps-community-house" ], [ "fix", "chapter-robert-e-burns" ] ].each do |kind, item|
      get history_contribution_path(kind:, item:)
      assert_response :success
      assert_select "form input[name='contribution[item]'][value=?]", item
      assert_select "form .hc-types, form select#f-item", count: 0
      assert_includes css_select("form").sole.text, HistoryItem.find(item).title
    end
    [ [ "invalid", nil ], [ "fix", "invented" ], [ "identify", "see-corps-connie" ],
      [ "identify", "chapter-robert-e-burns" ], [ "story", "see-corps-connie" ] ].each do |kind, item|
      get history_contribution_path(kind:, item:)
      assert_response :not_found
    end
  end

  test "only the server resolves the target, returns the reference and never forwards browser controls" do
    values = example_details("fix").merge("target_url" => "https://example.org", "target_title" => "invented",
      "follow_up" => "0", "access_token" => "not-forwarded", "account" => "unrelated")
    intake = Object.new
    intake.define_singleton_method(:submit) { |contribution| @sent = contribution.payload; REFERENCE }
    HistoryIntake.stub(:new, intake) do
      post history_contribution_path, params: { contribution: values }, headers: HEADERS.merge("History-Validation-Only" => "1")
    end
    assert_response :success
    assert_private
    assert_equal({ "reference" => REFERENCE }, response.parsed_body)
    sent = intake.instance_variable_get(:@sent)
    assert_equal "https://wipost165.org/history/explore#see-corps-connie", sent["target_url"]
    assert_equal HistoryItem.find("see-corps-connie").title, sent["target_title"]
    assert_empty sent.keys & %w[follow_up access_token account website]
    assert_equal values["request_id"], sent["request_id"]
  end

  test "missing details, honeypot, malformed shape and unconfirmed permission do not contact members" do
    HistoryIntake.stub(:new, -> { flunk "Invalid data was sent" }) do
      post history_contribution_path, params: { contribution: example_details.except("email", "full_name", "permission") }, headers: HEADERS
      assert_response :unprocessable_entity
      assert_private
      %w[full_name email permission].each { |field| assert response.parsed_body["errors"][field].present?, field }
      assert_not_includes response.body, example_details["evidence"]
      post history_contribution_path, params: { contribution: example_details.merge("website" => "do not submit") }
      assert_response :unprocessable_entity
      post history_contribution_path, params: { contribution: "wrong shape" }
      assert_response :bad_request
      post history_contribution_path, params: { contribution: example_details("photos") }
      assert_response :unprocessable_entity
      assert_select "#error-files", text: /Choose the photo/
      assert_select "input#f-full_name[value=?]", example_details["full_name"]
    end
  end

  test "multipart file submission also works with no scripts" do
    file = Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/history/corps-community-house-small.webp"), "image/webp")
    params = example_details("photos").merge("attachments" => { "0" => example_attachment(file) })
    client = Object.new
    client.define_singleton_method(:submit) { |record| record.files.sole.rewind; REFERENCE }
    HistoryIntake.stub(:new, client) { post history_contribution_path, params: { contribution: params } }
    assert_response :success
    assert_private
    assert_select ".hc-receipt [data-reference]", text: REFERENCE
    assert_not_includes response.body, params["email"]
  end

  test "delivery errors never echo private details or claim success" do
    { HistoryIntake::Busy => 429, HistoryIntake::Conflict => 409, HistoryIntake::Invalid => 422,
      HistoryIntake::Unavailable => 503 }.each do |error, status|
      client = Object.new
      client.define_singleton_method(:submit) { |_| raise error, "sensitive upstream failure" }
      HistoryIntake.stub(:new, client) do
        post history_contribution_path, params: { contribution: example_details }, headers: HEADERS
      end
      assert_response status
      assert_equal "900", response.headers["Retry-After"] if status == 429
      assert_not response.parsed_body.key?("reference")
      assert_not_includes response.body, "sensitive upstream"
      assert_not_includes response.body, example_details["email"]
    end
  end

  test "large or unbounded uploads are stopped before parsing and the contribution is filtered" do
    limit = HistoryIntakeLimit.new(->(_) { [ 200, {}, [] ] })
    env = { "REQUEST_METHOD" => "POST", "PATH_INFO" => history_contribution_path }
    assert_equal 200, limit.call(env.merge("CONTENT_LENGTH" => 32.megabytes.to_s)).first
    [ nil, "-1", "1,2", (32.megabytes + 1).to_s ].each do |size|
      assert_equal 413, limit.call(env.merge("CONTENT_LENGTH" => size)).first
    end
    assert_equal 413, limit.call(env.merge("CONTENT_LENGTH" => "1", "HTTP_TRANSFER_ENCODING" => "chunked")).first
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal "[FILTERED]", filter.filter("contribution" => example_details)["contribution"]
  end

  test "cross site attempts without an authenticity token are rejected" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    HistoryIntake.stub(:new, -> { flunk "request must be rejected" }) do
      post history_contribution_path, params: { contribution: example_details }, headers: HEADERS
    end
    assert_response :unprocessable_entity
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end

  private

  def assert_private
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_includes response.headers["X-Robots-Tag"], "noindex"
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_includes response.headers["Content-Security-Policy"], "form-action 'self'"
  end
end
