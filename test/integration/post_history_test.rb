require "test_helper"
require "minitest/mock"

class PostHistoryTest < ActionDispatch::IntegrationTest
  STORIES = PostHistory::STORIES
  ORIGIN = PublicSiteHelper::PUBLIC_ORIGIN
  SOURCE_HOSTS = %w[
    16thinfassn.org dma.wi.gov history.army.mil npgallery.nps.gov prd-tnm.s3.amazonaws.com search.library.wisc.edu
    trsnowfest.org woodtype.org worldwartwoveterans.org www.32nd-division.org www.8af.org
    www.atlanticarea.uscg.mil www.history.navy.mil www.manitowoccountyhistory.org
  ].freeze

  setup do
    @settings = %i[public_site_edition public_site_preview public_site_coming_soon public_site_launch_ready].index_with do |key|
      Rails.configuration.x.public_send(key)
    end
    Rails.configuration.x.public_site_edition = "v1"
    Rails.configuration.x.public_site_preview = false
    Rails.configuration.x.public_site_coming_soon = false
    Rails.configuration.x.public_site_launch_ready = true
  end

  teardown do
    @settings.each { |key, value| Rails.configuration.x.public_send("#{key}=", value) }
  end

  test "the explorer has a reserved address distinct from chapter slugs" do
    assert_equal "/history/explore", history_explore_path
    assert_routing({ method: :get, path: history_explore_path }, controller: "public_site", action: "history_explore")
    assert_routing({ method: :get, path: history_story_path("bugles") }, controller: "public_site", action: "history_story", slug: "bugles")
    assert_nil PostHistory.find("explore")
    assert_equal 1, PublicSiteHelper::SITEMAP_PATHS.count(history_explore_path)
  end

  test "both editions put About before contact and identify the current page" do
    %w[v1 v2].each do |edition|
      Rails.configuration.x.public_site_edition = edition
      Rails.configuration.x.public_site_preview = true
      get about_path
      assert_response :success
      menu = edition == "v1" ? ".launch-nav" : ".quick-nav"
      links = edition == "v1" ? [ root_path, why_legion_path, events_path, visit_path ] : [ events_path ]
      assert_equal links + [ about_path, contact_path ], css_select("header #{menu} a").pluck("href")
      assert_select "header nav[aria-label] a[aria-current=page][href=?]", about_path, text: "About the Post", count: 1
      assert_select "aside.preview-note[aria-label]"
      assert_select ".table-nav a[aria-current]", count: 0
      get visit_path
      assert_select "header #{menu} a[href=?][aria-current]", about_path, count: 0
      assert_select "nav a[href=?][aria-current=page]", visit_path, count: 1
    end
  end

  test "About offers the explorer and the continuous history" do
    %w[v1 v2].each do |edition|
      Rails.configuration.x.public_site_edition = edition
      Rails.configuration.x.public_site_preview = true
      get about_path
      assert_response :success
      assert_select "main a#explore-history[href=?]", history_explore_path, text: /Explore Post 165 history/, count: 1
      assert_select "main a[href=?]", history_path, minimum: 1
      assert_select "main a[href=?]", history_explore_path(anchor: "see-postcard")
      assert_select "main img[alt][src=?]", image_path_for(PostHistory.source("burns").image)
      assert_select "main a[href=?]", visit_path
      assert_select "main a[href=?]", veteran_help_path
      assert_match(/named for .*Robert E\. Burns of Two Rivers/, css_select("main").sole.text.squish)
      assert_not_includes css_select("main").sole.text.squish, PublicSiteHelper::HISTORY_SCOPE
      assert_no_match(/scrapbook/i, css_select('meta[name="description"]').sole["content"])
      assert_select "footer a[data-turbo=false][href=?]", history_path, text: "History"
      assert_select "body script[type=module]", text: /import "post_history"/, count: 0
    end
  end

  test "the explorer offers military service and Two Rivers stories before scripts run" do
    get history_explore_path
    explorer = css_select("post-explore").sole
    assert_equal %w[#see-airman #see-walsh-field], explorer.css(".px-door").pluck("href")
    assert_equal PostExploration::GROUPS.values, explorer.css(".px-topic h3").map(&:text)
    assert_equal PostExploration::STORIES.pluck(:id).sort, explorer.css("[data-index]").pluck("data-index").sort
    assert_select "#see-stories form[role=search][hidden] input[type=search][aria-label]"
    assert_select "#see-stories [role=status]"
    assert_select "#see-stories a[href=?]", history_path(anchor: "collection")
    assert_select "post-explore a[href=?]", history_path
    assert_includes explorer.text.squish, PublicSiteHelper::HISTORY_SCOPE
    assert_equal PostHistory::SOURCES.map(&:id), css_select("[data-explorer-index] [data-record]").pluck("data-record")

    stories = explorer.css("[data-story]").index_by { |article| article["data-story"] }
    assert_equal PostExploration::STORIES.pluck(:id), stories.keys
    labels = explorer.css("[data-story] nav.px-branches[aria-label]").pluck("aria-label")
    assert_equal stories.size, labels.uniq.size, "Each related-stories menu needs a distinct name without JavaScript"
    PostExploration::STORIES.each do |story|
      article = stories.fetch(story[:id])
      assert_equal story[:id], story[:frames].first[:id]
      assert_equal story[:frames].pluck(:id), article.css("[data-stop]").pluck("data-stop")
      story[:frames].each do |frame|
        page = article.at_css("#see-#{frame[:id]}")
        assert_equal frame[:heading], page.at_css("h2").text
        assert_equal history_path(anchor: frame[:chapter] || story[:chapter]), page.at_css(".px-chapter")["href"]
        images = [ frame[:image], frame[:paired] ].compact
        assert_equal images, page.css("figcaption a[data-open-record]").pluck("data-open-record")
        assert_equal images.map { |id| image_path_for(PostHistory.source(id).image) }, page.css("figure img").pluck("src")
        citations = [ frame[:image], frame[:cite], frame[:alsoRecord] ].compact.uniq
        assert_equal citations, page.css("details [data-open-record]").pluck("data-open-record")
      end
    end
    assert_select "#see-postcard a[href='#see-postcard-address']"
  end

  test "numbered photographs have an equivalent name selector, native links and evidence for each person" do
    get history_explore_path
    assert_select "#see-community-house-culligan a[href='#see-city-hall-culligan']"
    PostExploration::STORIES.select { |story| story[:people] }.each do |story|
      group = css_select("#see-#{story[:id]}").sole
      ids = story[:people].pluck(:id)
      assert_equal ids, group.css("[data-person]").pluck("data-person")
      assert_equal [ story[:id], *ids ], group.css("select[aria-label] option").pluck("value")
      pins = group.css("figure nav a")
      assert_equal ids.map { |id| "#see-#{id}" }, pins.pluck("href")
      story[:people].zip(pins).each do |person, pin|
        assert_includes pin["aria-label"], person[:name]
        %w[x y].each { |coord| assert_includes (0..100), Float(pin["data-#{coord}"]) }
        entry = group.at_css("#see-#{person[:id]}")
        assert_equal person[:name], entry.at_css("h2, h3").text
        assert entry.at_css("a[href='#see-#{person[:to]}']")
        assert_equal person[:source], entry.at_css("a[data-open-record]")["data-open-record"]
      end
    end
  end

  test "the 1954 map links every place to a story and stays separate from the collection" do
    get history_explore_path
    assert_select "nav a[href='#see-map']", text: /1954 map/
    assert_select "#see-map img[src=?][alt]", image_path_for("history/two-rivers-1954.webp"), count: 1
    assert_select "#see-map figcaption", text: /Geological Survey.*approximate/m
    assert_select "#see-map figcaption a[href^='https://prd-tnm.s3.amazonaws.com/']"
    assert_select "#see-map [data-open-record]", count: 0
    ids = PostExploration::PLACES.pluck(:id)
    assert_equal ids, css_select("#see-map [data-place]").pluck("data-place")
    assert_equal ids, css_select("#see-map [data-mapped]").pluck("data-mapped")
    assert_equal ids.map { |id| "map-#{id}" }, css_select("#see-map select option").pluck("value")

    PostExploration::PLACES.each do |place|
      section = css_select("#see-map-#{place[:id]}").sole
      assert_equal place[:name], section.at_css("h3").text
      assert_select "#see-map nav a[href=?][aria-label]", "#see-map-#{place[:id]}"
      assert_not_empty place[:links]
      assert_equal place[:links].map { |link| "#see-#{link[:to]}" }, section.css("a").pluck("href")
      place[:links].each { |link| assert_includes PostExploration::BY_STOP, link[:to] }
    end
  end

  test "Washington High links to the Pearl Harbor account and the Navy photograph keeps its own credit" do
    get history_explore_path
    assert_select "#see-map-school a[href='#see-pearl-harbor']"
    assert_select "#see-pearl-harbor a[href='#see-pearl-harbor-channel']"
    assert_select "#see-pearl-harbor-channel figcaption", text: /U\.S\. Navy.*NH 50766/
    assert_select "#see-pearl-harbor-channel a[data-open-record=phoenix-1941]"
    assert_select "#see-pearl-harbor-channel a[href=?]", history_path(anchor: "wartime-two-rivers")

    get history_story_path("wartime-two-rivers")
    assert_select "main article figcaption", text: /U\.S\. Navy.*NH 50766/
    assert_select "#collection #source-phoenix-1941", count: 1 do
      assert_select "a[href=?]", image_path_for(PostHistory.source("phoenix-1941").image)
      assert_select "details", text: /Naval History and Heritage Command/
    end
  end

  test "13th Street compares the classmates and identifies only the two pallbearers in both accounts" do
    get history_explore_path
    assert_select "#see-map-school a[href='#see-thirteenth']"
    assert_select "#see-map-forest a[href='#see-thirteenth-pallbearers']"
    watson = PostHistory.source("watson-george")
    assert_equal watson, PostExploration.cover_for("red-arrow-watson")
    assert_select "[data-story=thirteenth] a[href='#see-red-arrow-watson'] img[src=?]", image_path_for(watson.thumbnail)
    portraits = css_select("#see-thirteenth").sole
    assert_equal %w[krenke-photo watson-george], portraits.css("figure .px-image").pluck("data-open-record")
    assert_equal [ "Roy Krenke", "George Watson" ], portraits.css("figcaption a").map { |link| link.text.squish }

    comparison = css_select("#see-thirteenth-pallbearers").sole
    sources = %w[krenke-burial watson-buried]
    assert_equal sources, comparison.css("figure .px-image").pluck("data-open-record")
    assert_equal [ "Roy Krenke", "Frederick Watson" ], comparison.css("figcaption a").map { |link| link.text.squish }
    lists = comparison.css("figcaption ul[aria-label]")
    assert_equal 2, lists.size
    shared = [ "Donald Koeser", "Virgil Ariens" ]
    names = lists.zip(sources).map do |list, id|
      entries = list.css("li").map { |item| item.text.squish }
      assert_equal 6, entries.uniq.size
      reading = PostHistory.source(id).text.squish
      entries.each { |name| assert reading.include?(name), "Check the pallbearers against #{id}" }
      assert_equal shared, list.css("mark").map(&:text).sort
      entries
    end
    assert_equal shared, (names.first & names.last).sort

    get history_story_path("forest-view")
    assert_select "article a[href=?]", history_explore_path(anchor: "see-thirteenth-pallbearers")
    shared.each { |name| assert_includes css_select("article").sole.text, name }
  end

  test "the chronology and standalone chapters link to the same story or place" do
    get history_path
    links = {
      "robert-e-burns" => "postcard", "memorial-drive" => "map-road", "snow-festival" => "walsh-field",
      "wartime-two-rivers" => "map-school", "hamilton" => "hamilton", "homecoming" => "community-house",
      "forest-view" => "map-forest", "veterans-day" => "city-hall"
    }
    chronology = css_select("main").sole
    links.each do |slug, stop|
      href = history_explore_path(anchor: "see-#{stop}")
      assert chronology.at_css("article##{slug} a[href='#{href}']"), slug
      get history_story_path(slug)
      assert_select "main article a[href=?]", href
    end
  end

  test "the full width explorer has native navigation, history assets and no publisher dependency" do
    Publishing::Client.stub(:new, -> { raise "The history explorer should not contact the publisher" }) do
      %w[v1 v2].each do |edition|
        Rails.configuration.x.public_site_edition = edition
        get history_explore_path, params: { person: "example", utm_source: "test" }
        assert_response :success
        assert_equal "no-store", response.headers["Cache-Control"]
        assert_select "title", text: "Explore Post 165 history – #{PublicSiteHelper::DOCUMENT_TITLE}"
        assert_select "link[rel=canonical][href=?]", "#{ORIGIN}/history/explore"
        assert_select "main h1", count: 1
        assert_select "main .launch-reading", count: 0
        target = edition == "v1" ? "main-content" : "table-content"
        assert_select "a.skip[href=?]", "##{target}", text: "Skip to main content"
        assert_select "##{target}[tabindex='-1']", count: 1
        assert_select "#company .history-content" if edition == "v2"
        assert_select "footer a[href=?]", history_path, text: "History"
        assert_local_material
      end
    end
  end

  test "the chronology has stable anchors, the current scope and the collection" do
    get history_path
    assert_response :success
    assert_select "link[rel=canonical][href=?]", "#{ORIGIN}/history"
    assert_select 'meta[name="description"][content=?]', PublicSiteHelper::HISTORY_SCOPE
    assert_select "main h1", text: "History of Post 165", count: 1
    assert_select ".ph-cover[fetchpriority=high][src=?]", image_path_for(PostHistory.source("braun-group").image)
    assert_select "#robert-e-burns img[src=?][width='1220'][height='1225'][alt]", image_path_for(PostHistory.source("burns").image)
    assert_includes css_select("main").sole.text.squish, PublicSiteHelper::HISTORY_SCOPE
    assert_select "main #collection", count: 1
    slugs = STORIES.map(&:slug)
    assert_select "#collection [data-record]", count: PostHistory::SOURCES.size
    assert_equal slugs, css_select("nav [data-section]").pluck("data-section")
    assert_equal slugs, css_select("main article.ph-chapter").pluck("id")
    assert_equal STORIES.map(&:year).sort, STORIES.map(&:year)
    assert_equal slugs.uniq, slugs
    %w[robert-e-burns early-years memorial-drive gavel snow-festival bugles a-daughters-letter
       drill-team scrapbook homecoming post-commanders wartime-two-rivers hamilton forest-view veterans-day].each do |slug|
      assert_includes slugs, slug
    end
    STORIES.each do |story|
      assert_equal story, PostHistory.find(story.slug)
      assert_select "main [id=?]", story.slug, count: 1
      assert_select "main article a[href=?]", history_story_path(story), count: 1
      links = css_select("main article[id='#{story.slug}'] details a[data-open-record]")
      assert_equal story.references.map(&:id), links.pluck("data-open-record")
    end
  end

  test "native document links and expandable notes are present before the search and reader load" do
    get history_path
    assert_select "form[role=search][hidden]" do
      assert_select "input[type=search][aria-controls=ph-results]"
      assert_select "select[name=chapter] option", count: STORIES.length + 1
      assert_select "select[name=kind] option", count: PostHistory::SOURCES.map(&:kind).uniq.length + 1
      assert_select "button[type=reset]"
    end
    items = css_select("#ph-results [data-record]")
    records = items.index_by { |el| el["data-record"] }
    assert_equal records.size, items.size
    assert_equal PostHistory::SOURCES.map(&:id), records.keys
    PostHistory::SOURCES.each do |record|
      item = records.fetch(record.id)
      assert_match(/\A[a-z0-9-]+\z/, record.id)
      assert_equal "source-#{record.id}", item["id"]
      assert_equal record.chapter, item["data-chapter"]
      assert_equal record.kind, item["data-kind"]
      assert_equal record.width.to_s, item["data-width"]
      assert_equal record.height.to_s, item["data-height"]
      assert_equal image_path_for(record.image), item.at_css("a[data-open-record]")["href"]
      assert_equal image_path_for(record.thumbnail), item.at_css("img")["src"]
      assert_equal record.alt, item.at_css("img")["alt"]
      assert_equal record.title, item.at_css("strong").text
      assert item.at_css("details summary")
      assert_includes item.at_css("details").text, record.credit
      assert_includes item.at_css("details").text, record.note
      assert_equal record.text, item.at_css(".ph-transcription").text if record.text
    end
  end

  test "history assets contain only the collection pairs and the separate Two Rivers map" do
    assets = PostHistory::SOURCES.flat_map { |record| [ record.image, record.thumbnail ] }
    assets << "history/two-rivers-1954.webp"
    assert_equal assets.uniq, assets
    files = Rails.root.glob("app/assets/images/history/**/*").select(&:file?)
    assert_equal assets.sort, files.map { |file| file.relative_path_from(Rails.root.join("app/assets/images")).to_s }.sort
    files.each do |file|
      assert_not file.symlink?
      assert_equal "WEBP", file.binread(12).byteslice(8, 4)
    end
  end

  test "both editions serve history and individual pages without contacting the publisher" do
    Publishing::Client.stub(:new, -> { raise "History should not contact the publisher" }) do
      %w[v1 v2].each do |edition|
        Rails.configuration.x.public_site_edition = edition
        get history_path
        assert_response :success
        assert_select "main h1", count: 1
        assert_local_material

        sitemap = PublicDiscovery.sitemap_xml(events: [])
        STORIES.each do |story|
          get history_story_path(story)
          assert_response :success
          assert_equal story.path, history_story_path(story)
          assert_select "title", text: "#{story.title} – #{PublicSiteHelper::DOCUMENT_TITLE}"
          assert_select "link[rel=canonical][href=?]", "#{ORIGIN}#{story.path}"
          assert_select "meta[name=description][content=?]", story.intro
          assert_select "main h1", text: story.title
          assert_select "main .ph-back a[href=?]", history_path(anchor: story.slug)
          assert_select "main .ph-back a[href='#collection']"
          assert_equal story.references.map(&:id), css_select("main #collection [data-record]").pluck("data-record")
          assert_includes sitemap, "<loc>#{ORIGIN}#{story.path}</loc><lastmod>#{story.updated}</lastmod>"
          assert_local_material
        end
      end
    end
  end

  test "links within the history and their fragments resolve to unique destinations" do
    documents = [ about_path, history_explore_path, history_path, *STORIES.map(&:path) ].index_with do |path|
      get path
      assert_response :success
      css_select("main").sole
    end
    documents.each do |path, doc|
      ids = doc.css("[id]").map { |el| el["id"] }
      assert_equal ids.uniq, ids, path
      if doc.at_css("post-history")
        records = doc.css("[data-record]").map { |el| el["data-record"] }
        linked = doc.css("[data-open-record]").map { |el| el["data-open-record"] }
        assert_empty linked - records, path
        assert_equal records.uniq, records, path
        assert_equal records.map { |id| "source-#{id}" }, doc.css("[data-record]").map { |el| el["id"] }, path
      end
      doc.css("a[href]").each do |link|
        if (id = link["data-open-record"])
          assert_equal image_path_for(PostHistory.source(id).image), link["href"], id
        end
        uri = URI.parse(link["href"])
        next unless uri.relative?
        next unless uri.path.empty? || uri.path == history_path || uri.path.start_with?("#{history_path}/")

        destination = documents.fetch(uri.path.presence || path)
        next if uri.fragment.blank?

        assert destination.at_css("[id='#{uri.fragment}']"), link["href"]
      end
    end
  end

  test "the namesake and charter accounts preserve attribution and date precision" do
    get history_story_path("robert-e-burns")
    text = css_select("main").sole.text.squish
    assert_includes text, "Robert E. Burns"
    assert_includes text, "October 9, 1918"
    assert_includes text, "Company H"
    assert_includes text, "127th Infantry"
    assert_match(/entry 387/i, text)
    assert_select "article a[href=?]", history_story_path("a-daughters-letter"), text: /October 12, 1949/
    assert_no_match(/first casualty|first (?:man|soldier) (?:to|killed)/i, text)

    get history_story_path("early-years")
    text = css_select("main").sole.text.squish
    assert_includes text, "Ellingboe"
    assert_includes text, "January 12"
    assert_includes text, "January 20"
    assert_match(/grant/i, text)
    assert_match(/recei(?:pt|ved)/i, text)
    assert_includes text, "Schroeder Hall"
  end

  test "the tree counts, festival matches and bugle request stay distinct" do
    get history_path
    assert_match(/925.*900.*thousand/, css_select("#memorial-drive").sole.text.squish)
    assert_match(/1938.*Manitowoc.*draw.*Appleton/, css_select("#snow-festival").sole.text.squish)
    assert_match(/about six.*Fort Jackson.*final number/, css_select("#bugles").sole.text.squish)
    assert_match(/planned a reception.*600/, css_select("#homecoming").sole.text.squish)
  end

  test "unknown story addresses have a history-specific recovery page" do
    %w[unlisted-story about].each do |slug|
      get "/history/#{slug}"
      assert_response :not_found
      assert_match(/noindex/, response.headers["X-Robots-Tag"])
      assert_select "main a[href=?]", history_path
      assert_select "main a[href=?]", history_path(anchor: "collection")
      assert_not_includes css_select("main").sole.text, slug
    end
    get "/history/bugles.json"
    assert_response :not_found
  end

  private

  def image_path_for(image)
    Rails.application.assets.resolver.resolve(image)
  end

  def assert_local_material
    section = css_select("main").sole
    assert_select "link[rel=stylesheet][href*=post_history]"
    assert_select "head script[type=importmap]", text: /post_history/
    assert_select "head meta[name=turbo-visit-control][content=reload]"
    assert_select "head script[type=module]", text: /import "(application|@hotwired\/turbo-rails)"/, count: 0
    assert_select "body script[type=module]", text: /import "post_history"/
    assert_select "main dialog[aria-labelledby=ph-record-title] button[data-act=close]"
    assert_no_match %r{file://|/(?:home|Users)/|archive/|mailto:|tel:|\.(?:csv|txt|zip)\b}i, section.to_html
    assert_empty section.css("iframe, object, embed")
    assert_select "main img:not([src])", count: 1
    assert_select "dialog .ph-pan img:not([src])[alt='']", count: 1
    section.css("img[src]").each do |img|
      assert_match %r{\A/assets/history/[\w/-]+\.webp\z}, img["src"]
      assert img.key?("alt")
    end
    section.css("a[href]").each do |link|
      uri = URI.parse(link["href"])
      next if uri.relative?

      assert_equal "https", uri.scheme
      assert_includes SOURCE_HOSTS, uri.host
    end
  end
end
