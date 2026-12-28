# Only the key comes from a visitor. Resolve the exact title and permanent
# address here, including identifications inside a photograph and year reports.
class HistoryItem < Data.define(:key, :path, :title, :text, :image_id, :headline, :preview_id)
  def initialize(key:, title:, text:, path: "/history/explore##{key}", image_id: nil, headline: title, preview_id: image_id)
    super
  end

  def self.find(key)
    all[key]
  end

  def self.all
    @all ||= build.index_by(&:key).freeze
  end

  def url = "#{PublicSiteHelper::PUBLIC_ORIGIN}#{path}"
  def image = image_id && PostHistory.source(image_id)
  def photograph? = key.start_with?("source-") && image&.kind == "Photograph"

  # Contributions keep their original target and full identifying label.
  # A link preview needs a server-visible address and a shorter headline.
  def share_path = key.start_with?("chapter-") ? path : "/history/explore/#{key}"

  def preview
    return HistoryPreview.image(preview_id) if preview_id

    HistoryPreview.new(key, nil, key.start_with?("chapter-") ? title : headline)
  end

  def share
    { title: headline, text: snippet, url: "#{PublicSiteHelper::PUBLIC_ORIGIN}#{share_path}" }
  end

  def snippet
    copy = text.squish
    return copy if copy.size <= 190

    # Avoid splitting names or leaving an open quotation. Allow a little
    # extra room for a single long sentence, such as a group photograph.
    ending = /(?<=[.!?]”|[.!?]) (?=[A-Z“0-9])/
    stop = copy.rindex(ending, 190)
    while stop
      excerpt = copy.first(stop)
      return excerpt unless excerpt.match?(/\b(?:[A-Z]|Mr|Mrs|Dr|St|Jr)\.\z/) || excerpt.count("“") != excerpt.count("”")

      stop = copy.rindex(ending, stop - 1)
    end
    copy.truncate(240, separator: " ", omission: "…")
  end

  def self.build
    items = PostHistory::STORIES.map do |chapter|
      new(key: "chapter-#{chapter.slug}", path: chapter.path, title: "#{chapter.title} · #{chapter.year}",
        text: chapter.intro, headline: chapter.title, preview_id: HistoryPreview.chapter_cover(chapter))
    end
    PostHistory::SOURCES.each do |source|
      key = "source-#{source.id}"
      headline = source.id == "closing-taps" ? "Memorial Day program in Two Rivers" : source.title
      items << new(key:, path: "/history##{key}", title: "#{source.title} · #{source.date}", text: source.note,
        image_id: source.id, headline: "#{headline} · #{source.date}")
    end
    PostExploration::STORIES.each do |story|
      story.fetch(:frames).each do |frame|
        key = "see-#{frame.fetch(:id)}"
        title = [ story[:title], frame[:heading], frame[:time] ].compact.uniq.join(" · ")
        items << new(key:, title:, text: frame.fetch(:text), image_id: frame[:image],
          headline: "#{frame.fetch(:heading)} · #{frame.fetch(:time)}")
      end
      story.fetch(:people, []).each do |person|
        key = "see-#{person.fetch(:id)}"
        title = "#{person[:name]} · #{story[:title]}"
        items << new(key:, title:, text: person.fetch(:description), image_id: story.fetch(:cover))
      end
    end
    PostExploration::PLACES.each do |place|
      key = "see-map-#{place.fetch(:id)}"
      items << new(key:, title: "#{place[:name]} · #{place[:where]}", text: place.fetch(:text),
        headline: place.fetch(:name), preview_id: place.fetch(:links).first.fetch(:image))
    end
    PostYears::REPORTS.each do |report|
      key = "years-#{report.fetch(:id)}"
      title = "#{report[:title]} · #{report[:date]}"
      items << new(key:, title:, text: report.fetch(:body), image_id: report[:image])
    end
    items
  end
  private_class_method :build
end
