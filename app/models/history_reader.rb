# The front page needs only the current batch of cards. The search index is
# requested on the first search or item visit and contains only public sources.
module HistoryReader
  BATCH = 3
  LEAD = "walsh-field"
  FEATURED = {
    "corps-photo" => [ "See who’s in the drum and bugle corps photo", "Community House · About 1969" ],
    "service-officer" => [ "One veteran helps another", "Two Rivers · 1946" ],
    "wall-2019" => [ "The Wall That Heals comes to town", "Two Rivers · 2019" ]
  }.freeze
  CARDS = (FEATURED.keys + (PostExploration::STORIES.pluck(:id) - FEATURED.keys - [ LEAD ])).freeze

  def self.cards(page)
    CARDS.slice((page - 1) * BATCH, BATCH) || []
  end

  def self.catalog
    @catalog ||= JSON.generate(
      chapters: PostHistory::STORIES.map { |story| chapter(story) },
      sources: PostHistory::SOURCES.map { |source| print_record(source) },
      places: PostExploration::PLACES, stories: PostExploration::STORIES,
      references: PostExploration::REFERENCES, years: PostYears::DATA,
      map: image_path("history/two-rivers-1954.webp")
    ).freeze
  end

  def self.image_path(path)
    Rails.application.assets.resolver.resolve(path)
  end

  def self.print_record(source)
    source.to_h.merge(image: image_path(source.image), thumbnail: image_path(source.thumbnail))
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
    { id: story.slug, title: story.title, intro: story.intro, year: story.year,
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
    when %r{\A/history#(.+)\z}, %r{\A/history/([a-z0-9-]+)\z} then "chapter/#{$1}"
    end
  end

  private_class_method :image_path, :print_record, :chapter, :destination
end
