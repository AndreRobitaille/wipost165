# The same sources supply the reading view, the short stories and the document viewer.
# Each frame and each person can be linked directly without a client-side data request.
module PostExploration
  DATA = YAML.safe_load_file(Rails.root.join("config/post_exploration.yml")).deep_symbolize_keys.freeze
  REFERENCES = DATA.fetch(:references).freeze
  STORIES = DATA.fetch(:stories).freeze
  PLACES = YAML.safe_load_file(Rails.root.join("config/post_exploration_places.yml"))
    .map(&:deep_symbolize_keys).freeze
  GROUPS = { "service" => "Military service", "town" => "Around Two Rivers" }.freeze
  BY_STOP = STORIES.each_with_object({}) do |story, stops|
    (story[:frames] + story.fetch(:people, [])).each do |stop|
      raise KeyError, "Duplicate history stop" if stops.key?(stop[:id])

      stops[stop.fetch(:id)] = story
    end
  end.freeze

  def self.cover_for(stop)
    story = BY_STOP.fetch(stop)
    frame = story.fetch(:frames).find { |entry| entry[:id] == stop } unless story[:id] == stop
    PostHistory.source(frame ? frame.fetch(:image) : story.fetch(:cover))
  end
end
