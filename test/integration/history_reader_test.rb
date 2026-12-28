require "test_helper"
require "minitest/mock"

class HistoryReaderTest < ActionDispatch::IntegrationTest
  test "the menu and footer lead to one reader with an initial batch and a script-free way in" do
    previous = Rails.configuration.x.public_site_edition
    Publishing::Client.stub(:new, -> { flunk "Reader must be self-contained" }) do
      %w[v1 v2].each do |edition|
        Rails.configuration.x.public_site_edition = edition
        get history_explore_path
        assert_response :success
        assert_select "header nav a[aria-current=page][data-turbo=false][href=?]", history_explore_path, text: "History"
        assert_select "footer nav a[href=?]", history_explore_path, text: "History"
        assert_select "main h1", text: "Our history", count: 1
        assert_select "main a.lead[data-path='story/walsh-field'] img[alt][fetchpriority=high]"
        assert_select "main #history-list a.portrait", count: 3
        assert_select "main #history-list[data-next=?]", history_cards_path(2)
        assert_select "#history-reader[data-catalog=?]", history_catalog_path
        assert_select "#history-reader .ways a", count: 4
        assert_select "main .ways a[href=?]", history_path, text: /Read the timeline/
        assert_select "#history-reader form[role=search] label[for=look]"
        assert_select "main a[data-add=new][href=?]", history_contribution_path
        assert_select "main #all-stories[href=?]", history_explore_path(view: "index", anchor: "see-stories")
        assert_select "#history-reader script[src*='analytics']", count: 0
        assert_select "main [data-record], main [data-story]", count: 0
        assert_select "script[type=module]", text: /import "history_reader"/
        assert_select "main .history-bookmarks a#see-corps-connie[href=?]", "?view=index#see-corps-connie"
        assert_operator response.body.bytesize, :<, 200.kilobytes
      end
    end
  ensure
    Rails.configuration.x.public_site_edition = previous
  end

  test "each story loads once in groups of three, with a direct route for the Wall account" do
    pages = HistoryReader::CARDS.size.fdiv(HistoryReader::BATCH).ceil
    ids = (1..pages).flat_map do |page|
      get history_cards_path(page)
      assert_response :success
      assert_includes response.headers["X-Robots-Tag"], "noindex"
      assert_select "main, script, header, footer", count: 0
      assert_select "a.portrait img[loading=lazy]", count: HistoryReader.cards(page).size
      css_select("a.portrait").map { |link| link["data-path"].delete_prefix("story/") }
    end
    assert_equal HistoryReader::CARDS, ids
    assert_equal ids.uniq, ids
    assert_equal %w[corps-photo service-officer wall-2019], ids.first(3)
    assert_empty PostExploration::STORIES.pluck(:id) - ids - [ HistoryReader::LEAD ]
    assert_not_includes ids, HistoryReader::LEAD
    get history_cards_path(pages + 1)
    assert_response :not_found
  end

  test "the on-demand search catalog includes each public record and no private endpoints" do
    Publishing::Client.stub(:new, -> { flunk "Catalog must not read any members data" }) do
      get history_catalog_path
    end
    assert_response :success
    assert_equal "application/json", response.media_type
    assert_includes response.headers["X-Robots-Tag"], "noindex"
    catalog = response.parsed_body
    assert_equal PostHistory::SOURCES.map(&:id), catalog.fetch("sources").pluck("id")
    assert_equal PostHistory::STORIES.map(&:slug), catalog.fetch("chapters").pluck("id")
    assert_equal PostExploration::STORIES.pluck(:id), catalog.fetch("stories").pluck("id")
    assert_equal PostExploration::PLACES.pluck(:id), catalog.fetch("places").pluck("id")
    assert_equal PostYears::REPORTS.pluck(:id), catalog.dig("years", "reports").pluck("id")
    catalog.fetch("sources").each do |entry|
      %w[image thumbnail].each { |key| assert_match %r{\A/assets/history/.+\.webp\z}, entry.fetch(key) }
    end
    catalog.fetch("chapters").each do |entry|
      html = Nokogiri::HTML5.fragment(entry.fetch("html"))
      assert_empty html.css("script, form, iframe, footer, header, .ph-enlarge")
      html.css("[data-open-record]").each do |link|
        assert_equal "#history/source/#{link["data-open-record"]}", link["href"]
      end
    end
    assert_not_includes response.body, "history_submissions/intake"
    assert_not_includes response.body, "HISTORY_INTAKE_TOKEN"
  end
end
