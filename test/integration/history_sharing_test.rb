require "test_helper"
require "minitest/mock"

class HistorySharingTest < ActionDispatch::IntegrationTest
  ORIGIN = PublicSiteHelper::PUBLIC_ORIGIN

  setup do
    @settings = %i[public_site_edition public_site_preview public_site_coming_soon public_site_launch_ready].index_with do |key|
      Rails.configuration.x.public_send(key)
    end
    Rails.configuration.x.public_site_preview = false
    Rails.configuration.x.public_site_coming_soon = false
    Rails.configuration.x.public_site_launch_ready = true
  end

  teardown do
    @settings.each { |key, value| Rails.configuration.x.public_send("#{key}=", value) }
  end

  test "the reader and both chapter viewers share the public item without search or submission data" do
    catalog = JSON.parse(HistoryReader.catalog)
    entries = catalog.values_at("sources", "chapters", "places").flatten + catalog.dig("years", "reports")
    catalog.fetch("stories").each { |s| entries.concat(s.fetch("frames")).concat(s.fetch("people", [])) }
    shares = entries.map { |entry| entry.fetch("share") }.index_by { |share| share.fetch("url") }
    assert_equal HistoryItem.all.size, shares.size
    HistoryItem.all.each_value do |item|
      assert_equal item.share.stringify_keys, shares.fetch(ORIGIN + item.share_path)
      assert_not_includes item.share_path, "#"
      assert_not_includes item.share_path, "?"
      assert_predicate item.headline, :present?
      assert_predicate item.preview.alt, :present?
      assert_includes 1..240, item.snippet.length
      assert item.text.squish.start_with?(item.snippet.delete_suffix("…")), item.key
      assert_equal item.image, item.preview.source if item.image
    end
    PostHistory::STORIES.each do |story|
      item = HistoryItem.find("chapter-#{story.slug}")
      assert_includes story.references, item.preview.source if item.preview.source
      assert_equal story.path, item.share_path
    end
  end

  test "each shared page has its own server rendered article, canonical URL and social preview" do
    examples = {
      "see-walsh-field" => "snow-throw", "see-wall-escort" => "wall-neighbors",
      "see-corps-connie" => "corps-community-house", "source-corps-community-house" => "corps-community-house",
      "source-charter-call" => "charter-call", "see-map-road" => "appeal",
      "years-1954-drill" => "wwii-drill-print"
    }
    host! "www.wipost165.org"
    Publishing::Client.stub(:new, -> { flunk "No publisher for history" }) do
      %w[v1 v2].each do |edition|
        Rails.configuration.x.public_site_edition = edition
        examples.each do |key, image|
          item = HistoryItem.find(key)
          assert_equal history_item_path(key), item.share_path
          get item.share_path, params: { q: "secret search", view: "index", title: "override", utm_source: "test" }
          assert_response :success
          assert_select "#history-reader[data-item=?] article h1", key, text: item.headline
          assert_select "article p.account", text: item.text
          assert_select "article a[href=?]", history_explore_path(view: "index", anchor: key)
          assert_select "head" do |head|
            assert_no_match(/secret search|override|utm_source|www\.wipost165\.org|post-165-v1\.jpg/, head.to_s)
          end
          assert_preview(item.share_path, item.headline, item.snippet, image)
        end
      end
    end
  end

  test "chapter links in the reader open the same accounts as the timeline" do
    chapters = JSON.parse(HistoryReader.catalog).fetch("chapters")
    vietnam = chapters.find { |chapter| chapter.fetch("id") == "vietnam" }
    %w[vietnam-memorial wall-escort].each do |slug|
      assert_includes vietnam.fetch("html"), %(href="#history/chapter/#{slug}")
    end
    chapters.each do |chapter|
      refute_match(/href="#(?!history\/)/, chapter.fetch("html"), chapter.fetch("id"))
    end
  end

  test "an account without an illustration has a dated headline card, never a photo from another occasion" do
    %w[years-1954-rain see-lakefront chapter-vietnam-memorial].each do |key|
      item = HistoryItem.find(key)
      get item.share_path
      assert_response :success
      assert_nil item.preview.source
      assert_includes item.preview.alt, item.headline
      assert_match(/\b19\d\d\b/, item.preview.alt)
      assert_select 'meta[property="og:image"][content=?]', ORIGIN + item.preview.path
      assert_select 'meta[name="twitter:image:alt"][content=?]', item.preview.alt
      assert_match %r{\A/assets/history-cards/#{key}-\h+\.jpg\z}, item.preview.path
    end
  end

  test "the timeline, explorer and standalone chapters use their own illustrations" do
    get history_path
    assert_preview(history_path, "History of Post 165 – #{PublicSiteHelper::DOCUMENT_TITLE}", PublicSiteHelper::HISTORY_DESCRIPTION,
      "braun-group", "website")
    assert_select "#lakefront button[data-share-url=?][data-share-text=?]", ORIGIN + "/history/lakefront", PostHistory.find("lakefront").intro
    get history_explore_path
    assert_preview(history_explore_path, "Explore Post 165 history – #{PublicSiteHelper::DOCUMENT_TITLE}", PublicSiteHelper::PAGE_DESCRIPTIONS.dig("v1", "history_explore"),
      "snow-throw", "website")
    { "lakefront" => "corps-community-house", "memorial-drive" => "appeal", "robert-e-burns" => "burns" }.each do |slug, source|
      chapter = PostHistory.find(slug)
      get chapter.path
      assert_preview(chapter.path, chapter.title, chapter.intro, source)
      assert_select "article button[data-share-text=?]", chapter.intro
      record = css_select("#source-#{source}").sole
      assert_equal HistoryItem.find("source-#{source}").share.stringify_keys, JSON.parse(record["data-sharing"])
    end
  end

  test "unknown keys and unreleased pages cannot publish a preview" do
    %w[source-fake see-unknown chapter-lakefront].each do |key|
      get history_item_path(key)
      assert_response :not_found
      assert_select "h1", text: "History page unavailable"
      assert_private
    end
    Rails.configuration.x.public_site_preview = true
    get history_item_path("see-corps-photo")
    assert_response :success
    assert_private
    Rails.configuration.x.public_site_coming_soon = true
    get history_item_path("see-corps-photo")
    assert_select "#history-reader", count: 0
    assert_private
  end

  private

  def assert_preview(path, title, description, id, type = "article")
    print = PostHistory.source(id)
    image = ORIGIN + HistoryPreview.image(id).path
    assert_match %r{\Ahttps://wipost165\.org/assets/history-cards/#{id}-[\w-]+\.jpg\z}, image
    assert_select "link[rel=canonical][href=?]", ORIGIN + path
    assert_select 'meta[property="og:url"][content=?]', ORIGIN + path, count: 1
    assert_select 'meta[property="og:type"][content=?]', type
    assert_select 'meta[property="og:image:type"][content="image/jpeg"]'
    assert_select 'meta[property="og:image:width"][content="1200"]'
    assert_select 'meta[property="og:image:height"][content="630"]'
    { "title" => title, "description" => description, "image" => image, "image:alt" => print.alt }.each do |key, value|
      assert_select "meta[property=?][content=?]", "og:#{key}", value, count: 1
      assert_select "meta[name=?][content=?]", "twitter:#{key}", value, count: 1
    end
  end

  def assert_private
    assert_includes response.headers["X-Robots-Tag"], "noindex"
    assert_select 'meta[property^="og:"], meta[name^="twitter:"]', count: 0
  end
end
