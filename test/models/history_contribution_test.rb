require "test_helper"
require "support/history_examples"

class HistoryContributionTest < ActiveSupport::TestCase
  include HistoryExamples

  test "each contribution requires contact for follow up, credit and permission independent of public recognition" do
    %w[story fix identify photos].each do |kind|
      values = example_details(kind)
      values["attachments"] = { "0" => example_attachment(example_upload) } if kind == "photos"
      submission = HistoryContribution.new(values)
      assert submission.valid?, submission.errors.full_messages.inspect
      assert_equal "", submission.payload.fetch("phone")
      assert_equal "Anonymous", submission.payload.fetch("credit")
      assert_equal true, submission.payload.fetch("permission")
      assert_equal true, submission.payload.fetch("complete")
      assert_equal kind == "story", submission.payload.key?("account")
      %w[full_name email credit permission complete evidence].each do |field|
        invalid = HistoryContribution.new(values.except(field))
        assert_not invalid.valid?
        assert invalid.errors[field].present?, field
      end
    end
    { full_name: "Jordan", email: "jordan@foo", phone: "call me", request_id: "another-id" }.each do |key, value|
      refute HistoryContribution.new(example_details.merge(key.to_s => value)).valid?
    end
  end

  test "unexplained photos, missing evidence and thin leads cannot be sent" do
    assert_not HistoryContribution.new(example_details("photos")).valid?
    { "when" => "Spring", "where" => "?", "people" => "not sure", "post" => "N/A", "account" => "Research",
      "basis" => "scan", "evidence" => "Please research this", "credit" => "a" * 301 }.each do |field, value|
      assert_not HistoryContribution.new(example_details.merge(field => value)).valid?, field
    end
    %w[web print].each do |source|
      assert_not HistoryContribution.new(example_details.merge("basis" => source)).valid?
    end
    assert_not HistoryContribution.new(example_details("fix").merge("change" => "Left")).valid?
    assert_not HistoryContribution.new(example_details("identify").merge("spot" => "there")).valid?
    assert HistoryContribution.new(example_details.merge("account" => "A volunteer attached the flags to the poles.")).valid?
  end

  test "every file needs a separate description, origin, permission and credit" do
    details = example_details("photos")
    attachment = example_attachment(example_upload)
    %w[caption origin rights file license].each do |key|
      refute HistoryContribution.new(details.merge("attachments" => { "1" => attachment.except(key) })).valid?, key
    end
    [ { "caption" => "picture" }, { "license" => "grant", "rights" => "Alex" }, { "license" => "unconfirmed" } ].each do |change|
      refute HistoryContribution.new(details.merge("attachments" => { "0" => attachment.merge(change) })).valid?
    end
    other = example_attachment(example_upload("second.webp"))
    other["caption"] = "  BAND before   the concert "
    details["attachments"] = { "0" => attachment, "3" => other }
    invalid = HistoryContribution.new(details)
    refute invalid.valid?
    assert_includes invalid.errors["caption_3"].first, "identical"
    other["caption"] = "A different picture after the concert."
    valid = HistoryContribution.new(details)
    assert valid.valid?
    assert_equal [ "band.webp", "second.webp" ], valid.files.map(&:original_filename)
    assert_equal [ attachment, other ].map { |row| row.except("file") }, valid.payload.fetch("attachments")
  end

  test "filename extension, content type, bytes, file limits and form shape must agree" do
    [ example_upload("wrong.jpg"), example_upload("image.png", "image/png"), example_upload("odd\nname.webp"), "not a file" ].each do |file|
      refute HistoryContribution.new(example_details.merge("attachments" => { "0" => example_attachment(file) })).valid?
    end
    files = 3.times.to_h do |i|
      file = example_upload
      file.define_singleton_method(:size) { 15.megabytes }
      [ i.to_s, example_attachment(file).merge("caption" => "Picture number #{i + 1}") ]
    end
    assert HistoryContribution.new(example_details.merge("attachments" => files.except("2"))).valid?
    invalid = HistoryContribution.new(example_details.merge("attachments" => files))
    refute invalid.valid?
    assert invalid.errors[:files].present?
    assert_raises(ActionController::BadRequest) { HistoryContribution.new("attachments" => { "5" => {} }) }
    assert_raises(ActionController::BadRequest) { HistoryContribution.new("attachments" => []) }
    assert_raises(ActionController::BadRequest) { HistoryContribution.new("email" => [ "invalid" ]) }
    assert_raises(ActionController::BadRequest) { HistoryContribution.new("full_name" => "Alex\u0000Name") }
  end

  test "all correction keys resolve to this site, with identification limited to actual photographs" do
    assert_equal PostHistory::STORIES.size + PostHistory::SOURCES.size + PostExploration::BY_STOP.size +
      PostExploration::PLACES.size + PostYears::REPORTS.size, HistoryItem.all.size
    HistoryItem.all.each do |key, item|
      correction = HistoryContribution.new(example_details("fix").merge("item" => key, "target_url" => "https://example.org", "target_title" => "untrusted"))
      assert correction.valid?, key
      assert_equal "https://wipost165.org#{item.path}", correction.payload.fetch("target_url")
      assert_equal item.title, correction.payload.fetch("target_title")
      assert item.title.length.between?(1, 500)
      assert_equal !!item.photograph?, HistoryContribution.new(example_details("identify").merge("item" => key)).valid?, key
    end
    refute HistoryContribution.new(example_details("fix").merge("item" => "https://example.org")).valid?
  end
end
