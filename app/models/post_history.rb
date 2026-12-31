# Curated records for the public site draft. No dependency on the private catalog.
module PostHistory
  Source = Data.define(:id, :kind, :date, :title, :credit, :alt, :note,
    :width, :height, :heading, :text, :chapter, :page_url, :detail, :original, :pictured) do
    def press_photo? = kind == "Newspaper" && !pictured.nil?
    def image = "history/#{id}.webp"
    def thumbnail = "history/#{id}-small.webp"
  end

  Story = Data.define(:slug, :year, :timeline, :label, :title, :intro, :sources, :related, :updated) do
    def references = sources + related.map { |id| PostHistory.source(id) }
    def path = "/history/#{slug}"
    def to_param = slug
  end

  STORIES = YAML.safe_load_file(Rails.root.join("config/post_history.yml")).fetch("chapters").map do |chapter|
    data = chapter.symbolize_keys
    data[:sources] = data.fetch(:sources).map do |source|
      defaults = { heading: nil, text: nil, chapter: data.fetch(:slug), page_url: nil, detail: nil, original: nil, pictured: nil }
      Source.new(**defaults.merge(source.deep_symbolize_keys))
    end.freeze
    Story.new(**{ timeline: false, related: [], updated: "2026-12-28" }.merge(data))
  end.freeze

  TIMELINE, MORE_STORIES = STORIES.partition(&:timeline).each(&:freeze)
  SOURCES = STORIES.flat_map(&:sources).freeze
  BY_ID = SOURCES.index_by(&:id).freeze

  def self.find(slug) = STORIES.find { |story| story.slug == slug }
  def self.source(id) = BY_ID.fetch(id)
end
