# The front page needs only the current batch of cards. The search index is
# requested on the first search or item visit and contains only public sources.
module HistoryReader
  BATCH = 3
  LEAD = "walsh-field"
  FEATURED = {
    "corps-photo" => [ "See who’s in the drum and bugle corps photo", "Community House · About 1969" ],
    "basketball" => [ "Earl Fronk scored two points. Why isn’t he in the picture?", "Community House · 1940" ],
    "wall-2019" => [ "The flags along the route of The Wall That Heals", "Two Rivers · 2019" ]
  }.freeze
  # These photographs have direct links from the relevant stories and the full index.
  INDEX_ONLY = %w[city-manager car-show youth-government].freeze
  OPENING = (FEATURED.keys + %w[service-officer homecoming junior-auxiliary troop-22 peace-twice big-book
    sports-show hamilton-firemen drill-handoff postcard memorial-drive hamilton milecki vietnam-medals march-of-dimes]).freeze
  CARDS = (OPENING + (PostExploration::STORIES.pluck(:id) - OPENING - INDEX_ONLY - [ LEAD ])).freeze

  def self.cards(page)
    CARDS.slice((page - 1) * BATCH, BATCH) || []
  end

  def self.catalog
    @catalog ||= JSON.generate(
      chapters: PostHistory::STORIES.map { |story| chapter(story) },
      sources: PostHistory::SOURCES.map { |source| print_record(source) },
      places: with_shares(PostExploration::PLACES, "see-map"),
      stories: PostExploration::STORIES.map do |story|
        story.merge(frames: with_shares(story[:frames], "see"), people: with_shares(story[:people], "see")).compact
      end,
      references: PostExploration::REFERENCES, years: PostYears::DATA.merge(reports: with_shares(PostYears::REPORTS, "years")),
      map: image_path("history/two-rivers-1954.webp")
    ).freeze
  end

  def self.image_path(path)
    Rails.application.assets.resolver.resolve(path)
  end

  def self.print_record(source)
    source.to_h.merge(image: image_path(source.image), thumbnail: image_path(source.thumbnail),
      original: source.original && image_path(source.original),
      share: HistoryItem.find("source-#{source.id}").share)
  end

  # Keep the snippet next to its original for compression. Sharing must be
  # synchronous with the click to open a device's share sheet.
  def self.with_shares(records, prefix)
    records&.map { |record| record.merge(share: HistoryItem.find("#{prefix}-#{record[:id]}").share) }
  end

  # Reuse the chapter partials to keep wording, credits and source links in sync.
  def self.chapter(story)
    markup = PublicSiteController.render(
      partial: "public_site/history/section", locals: { story: story, single: false }
    )
    page = Nokogiri::HTML5.fragment(markup)
    page.xpath(".//comment()").remove
    page.css("header,footer,svg,.ph-enlarge").remove
    page.css("a").each do |anchor|
      target = destination(anchor)
      anchor["href"] = "#history/#{target}" if target
      anchor.css("img").each { |image| image["loading"] = "lazy" }
    end
    { id: story.slug, title: story.title, intro: story.intro, year: story.year, timeline: story.timeline, share: HistoryItem.find("chapter-#{story.slug}").share,
      html: page.at_css("article").inner_html.strip,
      plain: page.text.squish, sources: story.references.map(&:id) }
  end

  def self.destination(anchor)
    return "source/#{anchor['data-open-record']}" if anchor["data-open-record"]

    case anchor["href"]
    when %r{\A/history/explore#see-map-(.+)\z} then "place/#{$1}"
    when %r{\A/history/explore#see-(.+)\z} then "story/#{$1}"
    when %r{\A/history/explore#years-(.+)\z} then "report/#{$1}"
    when %r{\A/history#source-(.+)\z} then "source/#{$1}"
    when %r{\A(?:/history)?#([a-z0-9-]+)\z}, %r{\A/history/([a-z0-9-]+)\z}
      "chapter/#{$1}" if PostHistory.find($1)
    end
  end

  private_class_method :image_path, :print_record, :with_shares, :chapter, :destination
end
