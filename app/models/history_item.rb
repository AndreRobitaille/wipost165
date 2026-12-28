# Only the key comes from a visitor. Resolve the exact title and permanent
# address here, including identifications inside a photograph and year reports.
class HistoryItem < Data.define(:key, :path, :title, :text, :image_id)
  def self.find(key)
    all[key]
  end

  def self.all
    @all ||= build.index_by(&:key).freeze
  end

  def url = "#{PublicSiteHelper::PUBLIC_ORIGIN}#{path}"
  def image = image_id && PostHistory.source(image_id)
  def photograph? = key.start_with?("source-") && image&.kind == "Photograph"

  def self.build
    items = PostHistory::STORIES.map do |chapter|
      new("chapter-#{chapter.slug}", chapter.path, "#{chapter.title} · #{chapter.year}", chapter.intro, nil)
    end
    PostHistory::SOURCES.each do |source|
      key = "source-#{source.id}"
      items << new(key, "/history##{key}", "#{source.title} · #{source.date}", source.note, source.id)
    end
    PostExploration::STORIES.each do |story|
      story.fetch(:frames).each do |frame|
        key = "see-#{frame.fetch(:id)}"
        title = [ story[:title], frame[:heading], frame[:time] ].compact.uniq.join(" · ")
        items << new(key, "/history/explore##{key}", title, frame[:text], frame[:image])
      end
      story.fetch(:people, []).each do |person|
        key = "see-#{person.fetch(:id)}"
        items << new(key, "/history/explore##{key}", "#{person[:name]} · #{story[:title]}", person[:description], story[:cover])
      end
    end
    PostExploration::PLACES.each do |place|
      key = "see-map-#{place.fetch(:id)}"
      items << new(key, "/history/explore##{key}", "#{place[:name]} · #{place[:where]}", place[:text], nil)
    end
    PostYears::REPORTS.each do |report|
      key = "years-#{report.fetch(:id)}"
      items << new(key, "/history/explore##{key}", "#{report[:title]} · #{report[:date]}", report[:body], report[:image])
    end
    items
  end
  private_class_method :build
end
