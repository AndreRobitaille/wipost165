require "test_helper"
require "minitest/mock"

class PostHistoryTest < ActionDispatch::IntegrationTest
  STORIES = PostHistory::STORIES
  ORIGIN = PublicSiteHelper::PUBLIC_ORIGIN
  SOURCE_HOSTS = %w[
    www.amlegionauxwi.org www.classreport.org www.dejamartin.com www.lamberteckert.com www.lakeshorefamilyfuneralhomes.com www.virtualwall.org www.wisconsinmaritime.org
    www.va.gov www.presidency.ucsb.edu doa.wi.gov www.govinfo.gov www.lesterlibrary.org wilegion.org
    manitowoccountywi.gov my.lwv.org www.mthorebhistory.org
    archive.org guides.loc.gov ww2gp.org static1.squarespace.com www.legacy.com nara-1940-census.s3.us-east-2.amazonaws.com
    www.wichmannfuneralhomes.com wisconsinhistory.org happeningnext.com
    archives.cotedor.fr catalog.archives.gov highlandscurrent.org www.tributearchive.com alumni.oswego.edu www.ancestry.com prologue.blogs.archives.gov
    content.mpl.org www.flickr.com img1.wsimg.com wilenet.widoj.gov wisal.org www.weather.gov
    arc.lib.montana.edu blogs.loc.gov www.archives.gov asset.library.wisc.edu www.wbay.com vvaveteran.org mccmeetings.blob.core.usgovcloudapi.net
    d3n9y02raazwpg.cloudfront.net ussvicb.org theclio.com lakeshorecommunityfoundation.org
    www.2manitowoc.com www.fold3.com www.legion.org www.newspapers.com www.seehafernews.com
    16thinfassn.org dma.wi.gov history.army.mil npgallery.nps.gov prd-tnm.s3.amazonaws.com search.library.wisc.edu
    trsnowfest.org woodtype.org worldwartwoveterans.org www.32nd-division.org www.8af.org
    www.atlanticarea.uscg.mil www.history.navy.mil www.manitowoccountyhistory.org
  ].freeze

  test "full scans and publisher pages stay available in the catalog and the native index" do
    get history_path
    assert_response :success
    catalog = JSON.parse(HistoryReader.catalog).fetch("sources").index_by { |entry| entry.fetch("id") }
    %w[brefczynski-division wiltgen-marker wiltgen-signed wiltgen-roster day-registration day-registration-back milecki-may milecki-july milecki-leave milecki-duty milecki-return milecki-card milecki-reverse].each do |id|
      item = PostHistory.source(id)
      assert_equal "history-originals/#{id}.jpg", item.original
      assert_equal image_path_for(item.original), catalog.fetch(id).fetch("original")
      assert_select "#source-#{id} a.ph-original[href=?]", image_path_for(item.original)
      assert_select "#source-#{id} .ph-credit a[href=?]", item.page_url
    end
    %w[kennedy-park medals-family day-salute guard-roster].each do |id|
      item = PostHistory.source(id)
      assert_equal "history-originals/page-#{item.page_url.split('/').last}.jpg", item.original
      assert_select "#source-#{id} a.ph-original[href=?]", image_path_for(item.original), text: "Open full newspaper page (JPG)"
      assert_select "#source-#{id} .ph-credit a[href=?]", item.page_url
      assert_equal item.text, css_select("#source-#{id} .ph-transcription").sole.text
    end
  end

  test "readers can follow the named children, the speaker and the military notices without scripts" do
    get history_explore_path(view: "index")
    assert_response :success
    assert_select "#see-vietnam-medals .px-body", text: /Steven, 10, Gail, 8, Susan, 15/
    assert_select "#years-1978-brefczynski a[href$='293711540/']"
    assert_select "#years-1978-brefczynski a[href$='109215059/']"
    assert_select "#years-1971-parade a[href$='12553/download#page=61']"
    assert_select "#years-2007-museum a[href$='293039790/']"
    assert_select "#years-2007-gilbert a[href$='293429891/']"
    assert_select "#years-2008-fuerbringer a[href$='293454763/']"
    assert_select "#years-1962-yearbook [data-open-record='1962-annual-group']"
    assert_select "#years-1977-salute .py-body", text: /Mary Klein/
    assert_select "#years-1995-milecki a[href*='621520686']"
    assert_select "#see-milecki .px-body", text: /2024311/
    assert_select "#years-2026-preparations a[href$='8fad451e1cb54f6584cee1cfdc817d41.pdf#page=2']"
    assert_select "#years-1991-mott [data-open-record=mott-1991]"
    assert_select "#years-1997-day [data-open-record=day-1997]"
    assert_select "#see-guard-duker .px-image[data-open-record=ducat-honors]"
    assert_select "#years-2015-ducat a[href$='108213201/']"
    assert_select "#years-2026-becker .py-body", text: /May 26, 2026/
    assert_select "#years-2026-dent a[href$='wayne-c-dent']"
    assert_select "#years-2024-cayemberg a[href$='Kenneth-Cayemberg']"
    assert_select "#years-2011-council [data-open-record=parade-invitation-2011]"
  end

  test "the memorial column preserves printed service codes and distinguishes the issue date" do
    get history_story_path("last-bugle")
    assert_response :success
    assert_select "article", text: /Korea in 1951 and 1952.*WWII.*disagree/m
    assert_select "#source-bugle-2026-12 a.ph-original[href$='.pdf#page=14']", text: "Open full issue (PDF)"
    assert_select "#source-bugle-2024-10 .ph-transcription", text: /Cayemberg\s+WWII/
    assert_select "#source-bugle-2026-12 .ph-transcription", text: /John R. Becker\s+K/
    assert_select "#source-post-bugle-aug .ph-transcription", text: /Dorothy E. Ramsey\s+PG\s+Pamela Carlson\s+P/
    assert_select "article a[href$='/ronald-gordon']"
    assert_select "#source-gordon-1964 .ph-transcription", text: /Ronald Gordon.*Director 4/m
    assert_equal "2026-12-31", PostHistory.find("last-bugle").updated
    assert_equal "2026-12-31", PostHistory.find("early-years").updated
  end

  test "the Community House lineup links each identified player to evidence and keeps the absences clear" do
    get history_explore_path(view: "index")
    names = css_select("#see-basketball [data-person] h3").map(&:text)
    assert_equal [ "John Christensen", "Robert Pries", "Mark Cope", "Martin Kozlowski",
      "Walter Vertz", "Lawrence Gonia", "Laddie Gonia" ], names
    assert_select "#see-basketball .px-body", text: /Fronk was at work.*two free throws/
    assert_select "#see-basketball-lawrence a[data-open-record=gonia-family]"
    assert_select "#see-basketball-laddie a[data-open-record=gonia-athletics]"
    assert_select "#see-junior-auxiliary a[href='#see-junior-meeting']"
    assert_select "#see-junior-meeting .px-body", text: /Valders.*Jackie.*Katherine/
    assert_select "#see-homecoming-supper .px-body", text: /750 veterans/
    assert_select "#see-homecoming-pocket .px-image[data-open-record=welcome-token]"
    assert_select "#years-2025-branch .py-follow[href='#years-2025-subfest']"
  end

  test "readers can compare the Army card, the two Bobbies, and the blanket without scripts" do
    get history_explore_path(view: "index")
    {
      "postcard-return" => %w[burns-burial burns-return],
      "postcard-bobbie" => %w[annette postcard-message],
      "snow-blankets" => %w[boater-portrait blanket-pink],
      "bugle-gordon" => %w[gordon-1964 guard-roster]
    }.each do |stop, pair|
      assert_equal pair, css_select("#see-#{stop} .px-pair .px-image").pluck("data-open-record")
    end
    assert_select "#see-postcard-address a[href='https://www.ancestry.com/search/collections/61174/records/2314652']"
    assert_select "#see-postcard-dijon a[data-open-record=burns-dijon][data-region]"
    assert_select "#see-drill-kneeling a[href$='APHSNMUI24BSZY8X']"

    get history_story_path("robert-e-burns")
    assert_select "article p a[href='https://www.ancestry.com/search/collections/61174/records/2314652']"
    assert_select "article p a[href=?]", history_path(anchor: "source-history-signers")
    assert_select "#source-burns-register .ph-transcription", text: /October 9, 1918.*eleven.*Hospital 17.*October 17, 1918/m
    assert_select "#source-burns-burial .ph-transcription", text: /Grave #58.*Dijon/m
    assert_select "#source-burns-return .ph-transcription", text: /Cold Spring.*Received at Destination.*5-25-21/m
  end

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
      assert_equal links + [ about_path, history_explore_path, contact_path ], css_select("header #{menu} a").pluck("href")
      assert_select "header nav[aria-label] a[aria-current=page][href=?]", about_path, text: "About the Post", count: 1
      assert_select "aside.preview-note[aria-label]"
      assert_select ".table-nav a[aria-current]", count: 0
      get visit_path
      assert_select "header #{menu} a[href=?][aria-current]", about_path, count: 0
      assert_select "nav a[href=?][aria-current=page]", visit_path, count: 1
    end
  end

  test "About puts current programs before the invitation to explore history" do
    %w[v1 v2].each do |edition|
      Rails.configuration.x.public_site_edition = edition
      Rails.configuration.x.public_site_preview = true
      get about_path
      assert_response :success
      assert_select "main section.pa-invitation[aria-labelledby=pa-heading] a#explore-history[href=?]", history_explore_path, text: /Browse photos and stories/, count: 1
      assert_operator response.body.index('id="about-community"'), :<, response.body.index('id="pa-heading"')
      assert_select "main a[href=?]", history_explore_path(anchor: "see-postcard")
      assert_select "main img[alt][src=?]", image_path_for(PostHistory.source("burns").image)
      assert_select "main a[href=?]", visit_path
      assert_select "main a[href=?]", veteran_help_path
      assert_match(/named for .*Robert E\. Burns of Two Rivers/, css_select("main").sole.text.squish)
      assert_not_includes css_select("main").sole.text.squish, "These stories draw on"
      assert_no_match(/scrapbook/i, css_select('meta[name="description"]').sole["content"])
      assert_select "footer a[data-turbo=false][href=?]", history_explore_path, text: "History"
      assert_select "body script[type=module]", text: /import "post_history"/, count: 0
    end
  end

  test "the full index offers veterans’ stories and Two Rivers accounts before scripts run" do
    get history_explore_path(view: "index")
    explorer = css_select("post-explore").sole
    assert_equal %w[#see-membership-night #see-wall-2019], explorer.css(".px-door").pluck("href")
    assert_equal PostExploration::GROUPS.values, explorer.css(".px-topic h3").map(&:text)
    assert_equal PostExploration::STORIES.pluck(:id).sort, explorer.css("[data-index]").pluck("data-index").sort
    assert_select "#see-stories form[role=search][hidden] input[type=search][aria-label]"
    assert_select "#see-stories [role=status]"
    assert_select "#see-stories a[href=?]", history_path(anchor: "collection")
    assert_select "post-explore a[href=?]", history_path
    assert_not_includes explorer.text.squish, "These stories draw on"
    assert_empty explorer.css(".px-branches p")
    assert_equal "Search all photographs and documents", explorer.at_css(".px-collection-link").text.squish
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

  test "close readings point into the original images and written records retain direct source links" do
    get history_explore_path(view: "index")
    assert_select "#see-allen-flag a[data-region][data-open-record=manitowoc-visitors]"
    assert_select "#see-gonias a[data-region][data-open-record=edition-1949]"
    assert_select "#see-postcard-unit a[data-region][data-open-record=edition-1949]"
    assert_select "#see-postcard-annette a[href='#see-postcard-bobbie']"
    assert_select "#see-postcard-bobbie a[href='#see-postcard-unit']"
    assert_select "#see-postcard-poppies a[data-open-record=gonia-aux-1953]"
    assert_select "#see-banners-2024 .px-records a[href*=seehafernews]"
    assert_select "#see-allen-records .px-records a[href*=fold3]", count: 2

    PostExploration::STORIES.each do |story|
      story[:frames].each do |frame|
        page = css_select("#see-#{frame[:id]}").sole
        assert frame.key?(:image) ^ frame.key?(:records), frame[:id]
        assert_not_empty page.css(".px-notes li")
        if (detail = frame[:detail] || (frame[:image] && PostHistory.source(frame[:image]).detail))
          source = PostHistory.source(frame.fetch(:image))
          x, y, width, height = detail.fetch(:bounds)
          assert [ x, y ].none?(&:negative?)
          assert [ width, height ].all?(&:positive?)
          assert_operator x + width, :<=, source.width
          assert_operator y + height, :<=, source.height
          link = page.css("a[data-open-record='#{source.id}'][data-region]").sole
          assert_equal detail[:bounds].join(" "), link["data-region"]
          assert_equal detail[:label], link.text.squish
          assert_equal image_path_for(source.image), link["href"]
        end

        next unless (records = frame[:records])

        assert_empty page.css(".px-print img")
        assert_equal records.pluck(:summary), page.css(".px-records dd").map(&:text)
        references = records.map { |record| PostExploration::REFERENCES.fetch(record.fetch(:source).to_sym) }
        assert_equal references.pluck(:url), page.css(".px-records dt a").pluck("href")
        assert_equal references.pluck(:label), page.css(".px-records dt a").map(&:text)
        notes = page.css(".px-notes a[href^='https:']").pluck("href")
        assert_empty references.pluck(:url) - notes
        assert_equal notes.uniq, notes
      end
    end
  end

  test "the founding notices and the council motion retain their own readings and page links" do
    stops = { "charter-call" => "charter-call", "open-meeting" => "high-school-invitation", "memorial-motion" => "memorial-motion" }
    get history_explore_path(view: "index")
    stops.each do |stop, id|
      item = PostHistory.source(id)
      credit = css_select("#see-#{stop} figcaption span a").sole
      assert_equal item.page_url, credit["href"]
      assert_equal item.credit, credit.text
      assert_select "#see-#{stop} .px-image[data-open-record=?]", id
    end

    get history_story_path("early-years")
    stops.each_value do |id|
      item = PostHistory.source(id)
      assert_select "article [data-open-record=?]", id
      assert_select "#source-#{id} .ph-credit a[href=?]", item.page_url
      assert_equal item.text, css_select("#source-#{id} .ph-transcription").sole.text
      next unless item.detail

      link = css_select("article a.ph-picture[data-open-record='#{id}']").sole
      assert_equal item.detail.fetch(:bounds).join(" "), link["data-region"]
      assert_equal image_path_for(item.image), link["href"]
    end
    assert_select "#source-charter-call .ph-transcription", text: /six living members.*bring another service man/m
    assert_select "#source-high-school-invitation .ph-transcription", text: /LEGEON.*whether a member.*compensation/m
    assert_select "#source-memorial-motion .ph-transcription", text: /Robert E. Burns Post.*Motion carried/m
  end

  test "Mezera’s advice and the Blue Star opening are the same credited passages in both views" do
    { "service-officer" => "mezera-claim", "blue-star" => "blue-star-launch" }.each do |chapter, id|
      item = PostHistory.source(id)
      get history_story_path(chapter)
      assert_select "article a[data-region][data-open-record=?]", id
      assert_select "article figcaption a[href=?]", item.page_url, text: item.credit
      assert_equal item.text, css_select("#source-#{id} .ph-transcription").sole.text

      get history_explore_path(view: "index")
      assert_select "#see-#{chapter} .px-image[data-open-record=?]", id
      assert_select "#see-#{chapter} figcaption a[href=?]", item.page_url, text: item.credit
      assert_select "#see-#{chapter} figcaption [data-region=?]", item.detail.fetch(:bounds).join(" ")
    end
    assert_select "#see-service-officer .px-notes [data-open-record=mezera-recruit-face]"
    assert_select "#source-mezera-claim .ph-transcription", text: /I at once advised him/
    assert_select "#source-blue-star-launch .ph-transcription", text: /Post #165.*Lodge #1380/
  end

  test "historical errors stay in the source with corrections beside them" do
    get history_story_path("allen-flag")
    assert_match(/mother.*1919.*sister.*June 1921/, css_select("article figcaption").sole.text.squish)
    assert_match(/mother.*1919/, css_select("#source-manitowoc-visitors .ph-transcription").sole.text.squish)
    assert_select "article a[href=?]", "https://www.newspapers.com/image/1027759393/"
    assert_equal "August 22, 1944", PostHistory.source("watson").date
    assert_includes PostHistory.source("watson").note, "lacks the month"

    get history_explore_path(view: "index")
    assert_select "#see-allen-records .px-records", text: /lobar pneumonia/
    assert_equal "November 11, 1936", PostHistory.source("roll-entry").date
    assert_select "#see-allen-records .px-notes a[href=?]", PostHistory.source("roll-entry").page_url
    assert_select "[data-explorer-index]:not([hidden]) #source-roll-entry summary"
    assert_select "#see-allen-flag .px-body", text: /mother.*1919.*sister.*1921/
  end

  test "the wedding notice, Army card and obituaries identify William Allen’s sister" do
    notices = %w[1027898772 1028110937 291412603].map { |id| "https://www.newspapers.com/image/#{id}/" }
    get history_story_path("allen-flag")
    article = css_select("article").sole
    notices.each { |url| assert article.at_css("a[href='#{url}']"), url }
    assert_equal 2, article.css("a[href*='fold3.com']").size
    text = article.text.squish
    assert_includes text, "Two men stood guard there."
    assert_match(/June 17, 1921.*June 18/, text)
    assert_match(/Violet Kabot.*Violet Cabot.*Eva Allen/, text)
    assert_match(/Violet Allen and Mike Cabot.*December 5, 1905/, text)
    assert_includes text, "Eva Violet Allen Kabat"
    assert_select "#source-manitowoc-visitors .ph-description", text: /Eva Violet Allen Kabat/
    assert_select "article a[href=?]", history_explore_path(anchor: "see-allen-records")

    get history_explore_path(view: "index")
    panel = css_select("#see-allen-records").sole
    citations = panel.css(".px-records dt a").pluck("href")
    assert_equal notices, citations.grep(/newspapers/)
    assert_equal 2, citations.grep(/fold3/).length
    assert_match(/Violet Allen and Mike Cabot.*Violet Kabot.*Violet Cabot.*Eva Allen.*Eva Violet Allen/, panel.text.squish)
    assert_select "#see-allen-records .px-body", text: /point to Eva Violet Allen Kabat.*Post 165/
    assert_select "#see-allen-escort .px-body", text: /Two men stood guard there\./
  end

  test "the Sons’ dinner photograph connects the families and distinguishes the four newspaper dates" do
    photograph = PostHistory.source("sons-dinner")
    assert_equal "Published January 26, 1940", photograph.date
    assert_equal "https://www.newspapers.com/image/1028112043/", photograph.page_url
    assert_match(/More than 60 sons.*Jackie Delmore.*Dickie Anderley/, photograph.text)
    assert_includes photograph.note, "January 18 banquet"
    assert_includes photograph.note, "more than 130 fathers and sons"
    get history_story_path("claytons")
    article = css_select("article").sole
    %w[1028107466 1028108918 1028111440 1028112043].each do |id|
      assert article.at_css("a[href='https://www.newspapers.com/image/#{id}/']"), id
    end
    assert_match(/Christmas party on December 21.*January 18, 1940.*fathers were the guests/, article.text.squish)
    assert_select "article a[href=?]", history_story_path("gavel")
    assert_select "article a[href=?]", history_explore_path(anchor: "see-sons-dinner")
    assert_select "article figure a.ph-picture[data-open-record=sons-dinner]", count: 1

    get history_explore_path(view: "index")
    assert_select "#see-claytons .px-action[href='#see-sons-dinner']"
    assert_select "#see-sons-dinner .px-kicker", text: /January 18, 1940/
    assert_select "#see-sons-dinner figcaption a[href=?]", photograph.page_url, text: /Reporter Photo/
    assert_select "#see-sons-dinner .px-body", text: /Jackie Delmore.*Dickie Anderley.*devil’s food cake.*1934/
    assert_select "#see-sons-dinner .px-action[href='#see-claytons-installation']"
    assert_select "#see-sons-dinner .px-follow[href='#see-transport-oak']"
    assert_select "#see-transport-oak .px-follow[href='#see-sons-dinner']"
  end

  test "the 1966 invitation leads to the Sons commander’s plea and the county jubilee" do
    notice = PostHistory.source("vietnam-membership")
    assert_equal "https://www.newspapers.com/image/1029161903/", notice.page_url
    assert_includes notice.text, "Viet Nam Vets Are Accepted"
    assert_includes notice.note, "national change in eligibility"
    get history_story_path("vietnam")
    assert_select "article figcaption a[href=?]", notice.page_url, text: notice.credit
    assert_select "article a[data-open-record=vietnam-membership][data-region=?]", notice.detail[:bounds].join(" ")
    text = css_select("article").sole.text.squish
    assert_match(/You veterans in Two Rivers.*commander of Post 165.*Wisconsin commander W. H. Emanuel/, text)
    assert_select "article p a[data-open-record=postcard-address]"
    assert_select "#source-postcard-address .ph-transcription", text: /Co\. H\. 127 Inf\./
    assert_match(/Company H, 127th Infantry.*October 9.*November 11, 1918.*November 11, 1968.*Squadron 165.*a cease fire in Vietnam/, text)
    assert_match(/February 1969.*color guard.*county celebration of the American Legion’s 50th anniversary.*Mishicot/, text)
    %w[1028130843 293690340 293739575].each do |id|
      assert_select "article a[href=?]", "https://www.newspapers.com/image/#{id}/"
    end

    get history_explore_path(view: "index")
    assert_select "#see-gonias .px-follow[href='#see-vietnam']"
    assert_select "#see-claytons .px-follow[href='#see-vietnam-armistice']"
    assert_select "#see-vietnam .px-action[href='#see-vietnam-panel']"
    assert_select "#see-vietnam-panel .px-action[href='#see-vietnam-armistice']"
    assert_select "#see-vietnam-shedivy .px-action[href='#see-vietnam-inductees']"
    assert_select "#see-vietnam [data-open-record=vietnam-membership][data-region]"
    assert_select "#see-vietnam-armistice .px-body", text: /Squadron 165.*his own hope.*cease fire/
    assert_select "#see-vietnam-armistice .px-records", text: /1918.*Post sponsored his squadron.*color guard/m
    assert_select "#see-vietnam-armistice .px-action[href='#see-vietnam-belz']"
    assert_select "#see-vietnam-inductees .px-action[href='#see-wall-2019']"
    assert_select "#see-vietnam-belz .px-action[href='#see-vietnam-memorial']"
    assert_select "#see-vietnam-armistice .px-follow[href='#see-postcard-address']"
    assert_select "#see-postcard-address .px-follow[href='#see-vietnam-armistice']"
  end

  test "flag plans, the dedication and joint purchase have distinct newspaper pages" do
    pages = %w[292841512 292843959 292843989].map { |id| "https://www.newspapers.com/image/#{id}/" }
    get history_story_path("vietnam")
    assert_select "article a[href=?]", history_story_path("vietnam-memorial"), text: /1985/
    get history_story_path("vietnam-memorial")
    article = css_select("article").sole
    pages.each { |url| assert article.at_css("a[href='#{url}']"), url }
    text = article.text.squish
    assert_match(/May 24.*Post 165.*Disabled American Veterans.*planned.*800 flags.*May 27.*six Two Rivers men/, text)
    assert_match(/auxiliaries bought the monument together.*city landscaped.*VFW Post 1248.*accepted it for Two Rivers/, text)
    assert_select "article a[href=?]", history_explore_path(anchor: "see-vietnam-memorial")

    get history_explore_path(view: "index")
    assert_select "#see-park-banners .px-follow[href='#see-vietnam-memorial']"
    assert_select "#see-vietnam-memorial .px-kicker", text: /May 27, 1985/
    assert_select "#see-vietnam-memorial .px-chapter[href=?]", history_path(anchor: "vietnam-memorial")
    assert_select "#years-1985-memorial a[href=?]", history_path(anchor: "vietnam-memorial")
    assert_equal pages, css_select("#see-vietnam-memorial .px-records dt a").pluck("href")
    assert_select "#see-vietnam-memorial .px-records dd", text: /planned more than 800/
    assert_select "#see-vietnam-memorial .px-body", text: /Vietnam Veterans Memorial Park.*auxiliaries bought the monument together/
    assert_select "#see-vietnam-memorial .px-follow[href='#see-banners-2024']"
  end

  test "photographs and map locations lead to the Post’s own work" do
    get history_explore_path(view: "index")
    assert_select "#see-city-hall-gonia a[href='#see-gonias']"
    assert_select "#see-city-hall-clayton a[href='#see-claytons-detail']"
    assert_select "#see-map-school a[href='#see-boys-state']"
    assert_select "#see-gonias-laddie a[href='#see-open-meeting']"
    assert_select "#see-open-meeting .px-chapter[href=?]", history_path(anchor: "early-years")
    assert_select "#see-charter-call .px-action[href='#see-open-meeting']"
    assert_select "#see-open-meeting .px-action[href='#see-memorial-motion']"
    assert_select "#see-memorial-motion .px-follow[href='#see-park-banners']"
    assert_select "#see-map-road .px-body", text: /voted to reconsider.*Connell Drive/
    assert_select "#see-memorial-drive-vote .px-pair [data-open-record=drive-editorial]"
    assert_select "#see-map-park a[href='#see-sports-show']"
    assert_select "#see-map-park a[href='#see-banners-2024']"
    assert_select "#see-boys-state .px-body", text: /Post 165 sponsored.*Koprowski.*Rotary sponsored.*Rocheleau/
    assert_select "#see-boys-state-reports .px-body", text: /Post and Auxiliary officers/
    assert_select "#see-blue-star .px-kicker", text: /Post 165 and Elks Lodge 1380/
    assert_select "#see-banners-2024 .px-records", text: /Post 165 and VFW Post 1248/
    assert_select "#see-record-drive a[href='#see-record-drive-scrap']"
  end

  test "numbered photographs have an equivalent name selector, native links and evidence for each person" do
    get history_explore_path(view: "index")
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

  test "Squadron 165 photographs belong to the corps chapter and keep their own dates" do
    get history_story_path("lakefront")
    assert_select "article h1", text: /drum and bugle corps/
    assert_equal %w[corps-community-house sons-braun sons-meeting sal-may-1936 color-guards],
      css_select("#lakefront figure [data-open-record]").pluck("data-open-record")
    assert_select "#lakefront a[href=?]", history_explore_path(anchor: "see-corps-photo")
    assert_select "#lakefront a[href=?]", history_explore_path(anchor: "see-corps-portraits")
    assert_select "#source-corps-community-house .ph-record-date", text: "Circa 1969"
    assert_select "#source-corps-community-house .ph-transcription", text: /Connie.*Dean Hirvela.*Roy Hirvela.*Kay.*Jeff S\..*Tim/m
    assert_select "#source-sons-braun .ph-record-date", text: "Undated"
    assert_select "#source-corps-rules .ph-transcription", text: /corps whistle/
    assert_select "#source-corps-memorial-1943 .ph-transcription", text: /Many of the boys are now in the service/

    get history_explore_path(view: "index")
    assert_equal %w[sons-braun corps-community-house], css_select("#see-corps-portraits .px-image").pluck("data-open-record")
    assert_select "#years-1969-green-bay .py-image figcaption", text: /Community House.*circa 1969/
    assert_select "#years-1969-green-bay a[href='#see-corps-photo']"
    assert_select "#see-corps-photo .px-chapter[href=?]", history_path(anchor: "lakefront")
  end

  test "Dean’s six identifications preserve the initial and the approximate location on the fourth row" do
    get history_explore_path(view: "index")
    names = [ "Connie", "Dean Hirvela", "Roy Hirvela", "Kay", "Jeff S.", "Tim" ]
    assert_equal names, css_select("#see-corps-photo [data-person] h3").map(&:text)
    assert_equal %w[up down up up down side], css_select("#see-corps-photo figure nav a").pluck("data-pointer")
    assert_select "#see-corps-connie .px-body", text: /lower left.*gold/
    assert_select "#see-corps-dean .px-body", text: /far left.*top row.*chaplain.*co-commander.*VFW Post 1248/
    assert_select "#see-corps-roy .px-body", text: /between the bass drums.*second vice commander.*Milwaukee, New Holstein, Shoto and Kiel/
    assert_select "#see-corps-kay .px-body", text: /lower right.*polar bear/
    assert_select "#see-corps-jeff .px-body", text: /right.*top row.*Jeff S\./
    assert_select "#see-corps-tim .px-body", text: /right side of the fourth row/
    %w[293590742 293548729].each do |page|
      assert_select "#see-corps-photo .px-notes a[href=?]", "https://www.newspapers.com/image/#{page}/"
    end
  end

  test "the 1954 map links every place to a story and stays separate from the collection" do
    get history_explore_path(view: "index")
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
    get history_explore_path(view: "index")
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
    get history_explore_path(view: "index")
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

  test "the publication date of the Forest View photograph is distinct from the day of the salute" do
    photo = PostHistory.source("forest-salute")
    assert_equal "Veterans Day observance, November 1960", photo.date
    assert_equal "https://www.newspapers.com/image/1028294910/", photo.page_url
    assert_includes photo.credit, "Two Rivers Reporter, Nov. 12, 1960, p. 12-M"
    assert_match(/publication date.*Thursday.*Friday.*uncertain/, photo.note)
    assert_match(/\[Handwritten\] Nov 12 1960.*At 11 a\.m\. Thursday/m, photo.text)
    get history_story_path("forest-view")
    assert_select "article figcaption a[href=?]", photo.page_url, text: photo.credit
    assert_select "article p", text: /Veterans Day observance in November 1960/
    assert_equal photo.text, css_select("#source-forest-salute .ph-transcription").sole.text

    get history_explore_path(view: "index")
    %w[claytons-detail thirteenth-salute forest-view forest-view-detail].each do |stop|
      assert_select "#see-#{stop} .px-kicker", text: /November 1960/
      assert_select "#see-#{stop} figcaption a[href=?]", photo.page_url, text: photo.credit
    end
  end

  test "the chronology and standalone chapters link to the same story or place" do
    get history_path
    links = {
      "robert-e-burns" => "postcard", "memorial-drive" => "map-road", "snow-festival" => "walsh-field",
      "wartime-two-rivers" => "map-school", "hamilton" => "hamilton", "homecoming" => "community-house",
      "forest-view" => "map-forest", "veterans-day" => "city-hall",
      "early-years" => "charter-call", "a-daughters-letter" => "postcard-unit",
      "service-officer" => "mezera-camp", "sports-show" => "sports-show", "claytons" => "claytons-detail",
      "boys-state" => "boys-state", "allen-flag" => "allen-flag", "post-commanders" => "gonias",
      "lakefront" => "corps-photo", "vietnam" => "vietnam", "blue-star" => "blue-star", "park-banners" => "park-banners"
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
        get history_explore_path, params: { view: "index", person: "example", utm_source: "test" }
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
        assert_select "footer a[href=?]", history_explore_path, text: "History"
        assert_local_material
      end
    end
  end

  test "the chronology has a single title, stable anchors and the collection" do
    get history_path
    assert_response :success
    assert_select "link[rel=canonical][href=?]", "#{ORIGIN}/history"
    assert_select 'meta[name="description"][content=?]', PublicSiteHelper::HISTORY_DESCRIPTION
    assert_select "main h1", text: "History of Post 165", count: 1
    assert_select ".ph-cover[fetchpriority=high][src=?]", image_path_for(PostHistory.source("braun-group").image)
    assert_select "#robert-e-burns img[src=?][width='1220'][height='1225'][alt]", image_path_for(PostHistory.source("burns").image)
    assert_select ".ph-cover-heading p", count: 0
    assert_not_includes css_select("main").sole.text.squish, "These stories draw on"
    assert_select "main #collection", count: 1
    slugs = STORIES.map(&:slug)
    assert_select "#collection [data-record]", count: PostHistory::SOURCES.size
    assert_equal slugs.sort, css_select("main article.ph-chapter").pluck("id").sort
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
      links = css_select("main article[id='#{story.slug}'] .ph-references details a[data-open-record]")
      assert_equal story.references.map(&:id), links.pluck("data-open-record")
    end
  end

  test "the timeline and more stories are separate reading lists with descriptive links" do
    get history_path
    timeline = PostHistory::TIMELINE.map(&:slug)
    extras = PostHistory::MORE_STORIES.map(&:slug)
    assert_equal timeline, css_select(".ph-reading > article").pluck("id")
    assert_equal timeline + [ "more-stories" ], css_select(".ph-picker [data-section]").pluck("data-section")
    assert_equal extras, css_select("#more-stories details:not([open]) > article").pluck("id")
    assert_equal STORIES.map(&:slug).sort, (timeline + extras).sort
    assert_equal %w[robert-e-burns early-years], timeline.first(2)
    %w[december-meeting city-manager service-certificates].each { |slug| assert_includes extras, slug }
    assert_select ".ph-picker a[href='#memorial-drive']", text: /1928.*Memorial Drive.*name/m
    assert_select ".ph-picker a[href='#drill-team']", text: /1930.*state titles.*drill team/m
    assert_select ".ph-picker a[href='#vietnam-memorial']", text: /1985.*six men.*Vietnam/m
    assert_select ".ph-picker a[href='#wall-escort']", text: /2019.*The Wall That Heals/m
    assert_select ".ph-picker a[href='#more-stories']", text: /More stories/
    assert_select "#more-stories .ph-extra-title", text: /City Manager Robert Broucek.*Legion card/
    PostHistory::TIMELINE.each do |story|
      assert_equal "#{story.year} #{story.label}", css_select(".ph-picker a[href='##{story.slug}']").sole.text.squish
    end
    assert_equal PostHistory::MORE_STORIES.map(&:title), css_select("#more-stories .ph-extra-title").map(&:text)
  end

  test "native document links and expandable notes are present before the search and reader load" do
    get history_path
    STORIES.each do |story|
      option = css_select("select[name=chapter] option[value='#{story.slug}']").sole
      assert_equal story.related, option["data-related"].split
      assert_not_empty story.references
    end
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
      if record.page_url
        assert_equal record.page_url, item.css(".ph-credit a").sole["href"]
        assert_nil URI.parse(record.page_url).query
      end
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

  test "the June 2023 notice and the Fessler memorial link to their respective sources" do
    get history_story_path("last-bugle")
    assert_response :success
    assert_select "#source-bugle-2023-06 .ph-transcription", text: /Ronald A[.] Gordon +V/
    assert_select "article a[href*='www.classreport.org/main/selectmessage.asp'][href*='item=356066']", count: 1
    assert_select "article a[data-open-record=guard-roster]", text: "joint honor guard roster"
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
          sequence = story.timeline ? PostHistory::TIMELINE : PostHistory::MORE_STORIES
          index = sequence.index(story)
          neighbors = [ (sequence[index - 1] if index.positive?), sequence[index + 1] ].compact
          assert_equal neighbors.map(&:path), css_select(".ph-previous-next a[rel]").pluck("href")
          assert_select "main .ph-back a[href=?]", history_contribution_path
          assert_select "main .ph-actions a[href='#collection']"
          assert_select "main .ph-actions a[href=?]", history_contribution_path(kind: "fix", item: "chapter-#{story.slug}")
          assert_select "main .ph-actions button[data-share-title=?]", story.title
          assert_equal story.references.map(&:id), css_select("main #collection [data-record]").pluck("data-record")
          assert_includes sitemap, "<loc>#{ORIGIN}#{story.path}</loc><lastmod>#{story.updated}</lastmod>"
          assert_local_material
        end
      end
    end
  end

  test "links within the history and their fragments resolve to unique destinations" do
    documents = [ about_path, history_explore_path, history_path, history_contribution_path, *STORIES.map(&:path) ].index_with do |path|
      get path == history_explore_path ? history_explore_path(view: "index") : path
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

  test "the membership print leads to the work veterans did and the commander’s recollection" do
    get history_story_path("membership-night")
    assert_select "article img[alt*='gavel']"
    assert_select "article a[data-open-record=schaden-members]"
    assert_match(/poor night at the Post meeting/, css_select("article").sole.text)
    assert_match(/Graves Registration and Building/, css_select("article").sole.text)
    assert_match(/finance officer and Earl Daetz as commander/, css_select("article").sole.text)

    get history_explore_path(view: "index")
    assert_select "#see-membership-tv a[data-region][data-open-record=schaden-members]"
    assert_select "#see-membership-officers a[href$='1028295219/']"
    %w[central-park membership-memory].each do |id|
      assert_select "#see-#{id} .px-notes a[href$='1028294335/']"
      assert_select "#see-#{id} .px-body", text: /monument.*[Aa]nother year.*square.*hand brushes/
    end
  end

  test "the two returning delegates and the county courthouse have their own school and Legion records" do
    get history_explore_path(view: "index")
    assert_select "#see-boys-state .px-image[data-open-record=junior-rotarians]"
    assert_equal %w[koprowski-yearbook rocheleau-yearbook], css_select("#see-boys-state-reports .px-image").pluck("data-open-record")
    assert_select "#see-boys-state-reports .px-body", text: /June 29.*July 7/
    assert_select "[data-story=boys-state] .px-branches a[href='#see-youth-government']"
    assert_select "#see-youth-government .px-body", text: /Post 165 and Auxiliary Unit 165.*among the 107/
    assert_select "#see-youth-government figcaption a[href$='#page=8']"
  end

  test "the car show, certificates and nomination lead to the specific public reports" do
    get history_explore_path(view: "index")
    assert_select "#see-car-show a[data-open-record=car-show-guard][data-region]"
    assert_select "#see-car-show a[href='#see-vietnam-armistice']"
    assert_select "#source-car-show-guard .ph-transcription", text: /Photo submitted by Post 165 Chaplin/
    assert_select "#see-service-certificates .px-body", text: /Havlichek.*30 years.*Mott.*50/
    assert_select "#see-wiesner a[href='#see-wiesner-peers']"
    assert_select "#see-wiesner-peers .px-records a", count: 3

    get history_story_path("wiesner")
    assert_select "article a[href*='seehafernews.com']", text: /name forward/
    assert_select "article a[href*='wilenet.widoj.gov']"
    assert_select "article a[href*='legion.org']", text: /national Law Enforcement Officer/
    assert_select "#source-wiesner-award .ph-credit", text: /Owen J. Bagwell/
  end

  test "the same installation records the speakers, officers and sheepshead players" do
    get history_explore_path(view: "index")
    assert_select "#see-boys-state-reports a[href='#see-july-cards']"
    assert_select "#see-july-cards .px-notes a[href$='1028288424/']"
    assert_select "#see-july-cards a[href='#see-membership-officers']"
    assert_select "#source-joint-officers .ph-transcription", text: /Stueck.*Wisniewski.*Crabb.*sheepshead/
  end

  test "the Wall escort leads from the photographs in Two Rivers to the names on Panel 38E" do
    get history_explore_path(view: "index")
    assert_select "#see-wall-2019 .px-action[href='#see-wall-escort']"
    assert_select "#see-wall-escort .px-body", text: /Patty Schnorr.*riders.*1968/
    assert_select "#see-wall-escort [data-open-record=wall-neighbors][data-region]"
    assert_select "#see-wall-escort .px-notes a[href*='wbay.com']"
    assert_select "#see-wall-escort .px-follow[href='#see-vietnam-panel']"
    assert_select "#years-2019-wall a[href='#see-wall-2019']", text: /motorcycle escort/
    assert_select "#years-2019-wall a[href=?]", history_path(anchor: "wall-escort")
    assert_select "#see-wall-2019 .px-chapter[href=?]", history_path(anchor: "wall-escort")
    assert_select "#see-wall-escort .px-chapter[href=?]", history_path(anchor: "wall-escort")

    get history_story_path("vietnam")
    assert_select "article a[href=?]", history_story_path("wall-escort"), text: /2019/
    assert_select "#source-wall-neighbors"
    get history_story_path("wall-escort")
    assert_select "article a[data-open-record=wall-neighbors]", text: /Joshua Clark/
    assert_select "article", text: /Patty Schnorr.*Chapter 731/m
  end

  test "the council's five poppy stops and the Memorial Day program remain separate events" do
    get history_explore_path(view: "index")
    assert_select "#see-buddy-poppy-council .px-body", text: /five stops.*Post 1248.*Post 165/
    assert_select "#years-2023-poppies .py-body", text: /VFW Post 1248.*American Legion Post 165/
    assert_select "#years-2024-roll .py-body", text: /planned to read 62 names/
    assert_select "#source-poppies-council .ph-credit a[href$='#page=3']"
  end

  test "the Wisconsin Sons supplied the dogs and the Post 165 family visited the children" do
    get history_story_path("operation-alf")
    assert_select "article img[alt*='stuffed dog']"
    assert_match(/Mark Grams.*Post 165 family.*Wisconsin Sons.*back at school/i, css_select("article").sole.text.squish)
    assert_select "#source-alf-visit .ph-credit a[href$='#page=10']"
    get history_explore_path(view: "index")
    assert_select "#see-operation-alf a[href='#see-alf-children']"
    assert_select "#see-alf-children .px-body", text: /Wisconsin Sons.*stuffed dogs.*school/
    assert_select "#years-2023-family .py-body", text: /Post 165 family.*Wisconsin Sons/
    assert_select "#see-alf-children a[href='#see-blue-star']"
  end

  test "dated reports are complete native links in reading order including multiple accounts in one year" do
    get history_explore_path(view: "index")
    ids = PostYears::REPORTS.pluck(:id)
    assert_equal ids.uniq, ids
    assert_equal ids.map { it.first(4) }.sort, ids.map { it.first(4) }
    assert_equal ids, css_select("#years [data-year-report]").pluck("data-year-report")
    assert_equal ids.map { |id| "#years-#{id}" }, css_select("#years nav a").pluck("href")
    assert_equal ids, css_select(".py-dates option").pluck("value")
    assert_equal ids.map { it.first(3) + "0s" }.uniq, css_select(".py-jump option").pluck("value")
    assert_equal ids.uniq { it.first(4) }, PostYears::FIRST_IN_YEAR
    assert_select "#years[data-start=?]", PostYears::START
    pages = css_select("#years article").index_by { it["data-year-report"] }
    PostYears::REPORTS.each do |item|
      id = item.fetch(:id)
      assert_match(/\A\d{4}-[a-z\d-]+\z/, id)
      report = pages.fetch(id)
      assert_not report.key?("hidden")
      assert_equal item.fetch(:title), report.at_css("h3").text
      assert_equal item.fetch(:body), report.at_css(".py-body").text
      assert_includes item.fetch(:date), id.first(4)
      assert item.key?(:image) || item[:records].present?, id
      expected_notes = item[:image] && item[:records].present? ? 1 : 0
      assert_equal expected_notes, report.css("details.py-notes").size, id
      assert item.fetch(:records).any? unless item.key?(:image)
      links = report.css("a").pluck("href")
      assert_includes links, history_path(anchor: PostHistory.find(item.fetch(:chapter)).slug)
      pair = item.fetch(:follow)
      assert_equal 2, pair.length, id
      assert_includes ids, pair.first
      assert_not_equal id, pair.first
      assert_equal "#years-#{pair.first}", report.at_css(".py-follow")["href"]
      assert_includes links, "#see-#{item[:stop].first}" if item[:stop]
      item.fetch(:records, []).each do |record|
        assert_equal 3, record.size, id
        assert_includes links, PostYears::REFERENCES.fetch(record.first.to_sym).fetch(:url)
      end
      if item[:image]
        assert_equal item[:image], report.at_css(".py-image a")["data-open-record"]
        assert_equal item[:caption], report.at_css(".py-image figcaption").text
        page = PostHistory.source(item[:image]).page_url
        assert_equal page, report.at_css(".py-image figcaption a")["href"] if page.present?
      end
    end
  end

  test "every document comparison opens the right region of each source and includes a text description" do
    get history_explore_path(view: "index")
    pairs = PostYears::REPORTS.filter_map { it[:pair]&.to_sym }.uniq
    assert_equal pairs.sort, PostYears::PAIRS.keys.sort
    PostYears::REPORTS.select { it[:pair] }.each do |report|
      pair = PostYears::PAIRS.fetch(report.fetch(:pair).to_sym)
      panel = css_select("#years-#{report[:id]} .py-pair").sole
      assert_equal pair[:caption], panel.at_css("p").text
      assert_equal 2, panel.css("a").size
      assert_equal 2, pair.fetch(:pictures).size
      panel.css("a").zip(pair.fetch(:pictures)).each do |link, picture|
        source = PostHistory.source(picture.fetch(:image))
        x, y, w, h = picture.fetch(:bounds)
        assert [ x, y ].none?(&:negative?)
        assert [ w, h ].all?(&:positive?)
        assert_operator x + w, :<=, source.width
        assert_operator y + h, :<=, source.height
        assert_equal source.id, link["data-open-record"]
        assert_equal image_path_for(source.image), link["href"]
        assert_equal [ x, y, w, h ].join(" "), link["data-region"]
        assert_equal picture.fetch(:alt), link.at_css("img")["alt"]
        assert_includes link.text, picture.fetch(:label)
      end
    end
  end

  test "Pat Day’s photograph leads to the same opening and to the slip by the booklet" do
    get history_explore_path(view: "index")
    assert_select ".px-overview a.px-book[href='#years-1999-book']"
    assert_select "#years-1999-book details.py-pair[open]"
    assert_select "#years-1999-book .py-image [data-open-record=day-book]"
    assert_equal %w[day-opening open-book], css_select("#see-book-opening .px-image").pluck("data-open-record")
    assert_select "#see-book-commanders [data-open-record=five-commanders]"
    assert_select "#see-book-historian .px-body", text: /Luke Taddy.*1991/
    assert_select "#see-flags-1990 .px-notes a[href$='1029037122/']"
    assert_select "#see-adjutant-1998 .px-notes a[href$='1029170156/']"
    get history_story_path("big-book")
    assert_select ".ph-opening [data-open-record=day-opening]"
    assert_select ".ph-opening [data-open-record=open-book]"
    assert_select "#source-day-book .ph-credit a[href$='291356417/']"
    assert_select "blockquote", text: /We want to see it grow/
    assert_select "#source-day-opening .ph-description", text: /quarter turn/
  end

  test "the Post and Sons are distinct in the two meetings and the cemetery coverage" do
    get history_explore_path(view: "index")
    assert_select "#see-sons-convention .px-body", text: /traveling trophy.*Loyalty Day/
    assert_select "#see-sons-state-officers .px-body", text: /Americanism Trophy.*Achievement Trophy/
    assert_select "#years-1972-invitation .py-body", text: /planned.*November 1/
    assert_select "#years-1974-route .py-evidence a[href$='293635259/']"
    assert_select "#see-pioneers-salute .px-image[data-open-record=salute-1977]"
    assert_select "#see-pioneers-flags .px-body", text: /Taddy was there for Post 165.*Shimulunas.*Disabled American Veterans/
    assert_select "#see-gavel-memory .px-body", text: /Mezera.*Château-Thierry/
  end

  test "the report finder uses every dated account and the linked account’s own photograph" do
    %w[v1 v2].each do |edition|
      Rails.configuration.x.public_site_edition = edition
      get history_explore_path(view: "index")
      assert_response :success
      assert_select "#years-find nav a", count: PostYears::REPORTS.size
      assert_select "a[data-find-report][href='#years-find'][hidden]", count: 1
      assert_select ".py-search[hidden] form[role=search] input[type=search][aria-controls=py-found]", count: 1
      assert_select ".py-search[hidden] [aria-live=polite][aria-atomic=true]", count: 1
      assert_select ".py-empty a[href=?]", history_path(anchor: "collection")
      links = css_select("#py-found li a")
      assert_equal PostYears::REPORTS.reverse.map { |report| "#years-#{report.fetch(:id)}" }, links.pluck("href")
      assert_equal PostYears::REPORTS.reverse.pluck(:title), links.map { |a| a.at_css("strong").text }
      assert_equal PostYears::REPORTS.reverse.map { |entry| PostHistory.find(entry.fetch(:chapter)).label }, links.pluck("data-subject")
      assert_equal PostYears::REPORTS.reverse.pluck(:date), links.map { |a| a.at_css("small").text }

      expected = css_select("[data-record]").index_by { |record| record["data-record"] }
      (links + css_select(".py-follow")).each do |link|
        key = link["href"].delete_prefix("#years-")
        source = PostYears::BY_ID.fetch(key)[:image]
        img = link.at_css("img")
        if source
          assert_equal expected.fetch(source).at_css("img")["src"], img["src"], key
          assert_empty img["alt"]
          assert_equal "lazy", img["loading"]
        else
          assert_nil img
        end
      end
    end
  end

  test "local records distinguish the partnership, endorsement and the council’s vote" do
    assert_equal 1999, PostHistory.find("blue-star").year
    get history_story_path("blue-star")
    assert_select "article", text: /Elks revived the custom in 1996.*joined them in 1999.*endorsement came in 2002/m
    assert_select "article a[href='https://www.newspapers.com/image/293371875/']", text: /8–0/
    assert_select "article a[href='https://www.newspapers.com/image/293374523/']", text: /Gerald Wojta/
    get history_explore_path(view: "index")
    assert_select "#see-blue-star-behringers .px-image[data-open-record=blue-star-behringers]"
    assert_select "#see-blue-star-city", text: /May 4.*photo illustration/m
    assert_select "#see-blue-star-2010", text: /23 military families.*Wisconsin Blue Star Mothers/m
    assert_select "#years-2010-banners .py-pair [data-region]", count: 2
    assert_select "#years-2021-dedication", text: /4815 Memorial Drive.*Jeff Dawson/m
    assert_select "#years-2024-roll", text: /planned to read 62 names/m
    assert_select "#years-2025-subfest .py-pair [data-region]", count: 2
  end

  test "the drill squad handoff and the indoor service lead to three families" do
    get history_story_path("drill-team")
    %w[flag flag-caption rain-march rain-service gonia-1958 richard-walters clayton-owen].each do |id|
      assert_select "article a[data-open-record=?]", id
      assert_select "#source-#{id}"
    end
    assert_select "article", text: /six Gold Star mothers/i
    get history_explore_path(view: "index")
    assert_select "#see-drill-fathers a.px-action[href='#see-drill-sons']"
    assert_select "#see-drill-rain a.px-action[href='#see-drill-after-rain']"
    assert_select "[data-story=drill-handoff] .px-related a[href='#see-drill-rain']"
    assert_select "#see-hamilton-firemen .px-action[href='#see-fire-station']"
    assert_select "#see-armory-nursing .px-action", count: 0
    assert_select "#years-1954-drill .py-pair a[data-open-record=flag]"
    assert_select "#years-1954-rain .py-body", text: /smaller procession/
    assert_select "#years-1955-camp .py-body", text: /answer is to render service/
    assert_select "#see-walters-detail", text: /Clayton/
  end

  test "the new speaker took his card on Tuesday and the photograph appeared on Thursday" do
    get history_explore_path(view: "index")
    assert_select "#see-city-manager .px-kicker", text: /February 2, 1960/
    assert_select "#source-broucek-caption a[href='https://www.newspapers.com/image/1028284942/']"
    assert_select "#see-city-manager .px-mount nav a", count: 4
    assert_select "#see-city-manager-broucek h3", text: "Robert L. Broucek"
    assert_select "#see-city-manager-president .px-kicker", text: "Community House · 1960"
    assert_select "#years-1960-manager .py-image figcaption", text: /February 4/
    assert_select "#years-1959-toys", text: /Auxiliary/
    assert_select "#see-snow-schmitt .px-body", text: /Seventeen years later/
    assert_select "#years-1986-county details.py-notes a[href='https://www.newspapers.com/image/1029030505/']"
  end

  test "a memorial and a museum proposal share one meeting report but have different outcomes" do
    get history_explore_path(view: "index")
    %w[1968-panel 1968-museum].each do |report|
      assert_select "#years-#{report} a[href='https://www.newspapers.com/image/291589523/']"
    end
    assert_select "#years-1968-panel .py-pair [data-region]", count: 2
    %w[blaha-wisconsin brefczynski-wisconsin].each do |id|
      source = PostHistory.source(id)
      detail = source.detail
      # A full-width row fits like the entire page on phones. Focus on name and branch.
      assert_operator detail[:bounds][2], :<, source.width / 2
      assert_select "#see-vietnam-panel .px-comparison a[data-open-record=?][data-region=?]", id, detail[:bounds].join(" "), text: detail[:label]
    end
    assert_select "#see-vietnam-panel .px-body", text: /former Two Rivers resident.*Madison.*38E/
    assert_select "#see-museum-support .px-body", text: /locally built.*Groton.*1970/
    assert_select "#years-1968-museum .py-follow[href='#years-2025-subfest']"
    get history_story_path("vietnam")
    assert_select "article p", text: /September 1968.*plans to contact.*service officer Joe Shedivy Jr/
    assert_select "article p", text: /assigned.*Shedivy and Luke Taddy.*coffee/
    assert_select "article a[href=?]", history_explore_path(anchor: "years-1970-skating")
    get history_story_path("vietnam-memorial")
    assert_select "article p", text: /City Council president Joseph Shedivy Jr.*accepted it for Two Rivers/
  end

  test "the same people appear in different roles in later accounts" do
    get history_explore_path(view: "index")
    assert_select "#see-hopson-taps .px-body", text: /Gary Hopson, 11/
    assert_select "#see-hopson-both .px-body", text: /Pioneers Rest.*Patrick Deprey.*Mishicot Road/
    assert_select "#years-1967-patio .py-body", text: /Hirvela.*Gary Hopson.*sergeant at arms/
    assert_select "#years-1968-burns .py-body", text: /intended to frame/
    assert_select "#years-1968-mail [data-open-record=copeskey-senior]"
    assert_select "#years-1969-oak-creek .py-body", text: /Hirvela.*adjutant/
    assert_select "#years-1969-wheelchair a[href='https://www.newspapers.com/image/293548729/']"
    assert_select "#years-1970-skating .py-body", text: /Daetz.*Bauknecht/
    assert_select "#years-1970-park a[href='https://www.newspapers.com/image/293727620/']"
    assert_select "#years-1971-parade", text: /Donald Taddy was to help his father/
    assert_select "#years-1971-command .py-body", text: /installed Loren Loiselle/
    assert_select "#years-2023-taps .py-body", text: /police honor guard.*VFW Post 1248 and American Legion Post 165/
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
