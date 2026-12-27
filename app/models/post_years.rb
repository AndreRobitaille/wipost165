# A report has its own date even when the chapter starts decades earlier.
# Only the ordered IDs determine positions. Sharing a link never depends on an index.
module PostYears
  DATA = YAML.safe_load_file(Rails.root.join("config/post_years.yml")).deep_symbolize_keys.freeze
  PAIRS = DATA.fetch(:pairs, {}).freeze
  REPORTS = DATA.fetch(:reports).freeze
  BY_ID = REPORTS.index_by { |entry| entry.fetch(:id) }.freeze
  START = BY_ID.fetch(DATA.fetch(:start)).fetch(:id)
  REFERENCES = PostExploration::REFERENCES.merge(DATA.fetch(:references, {})).freeze
  DECADES = REPORTS.group_by { |entry| entry.fetch(:id).first(3) + "0s" }.freeze
  FIRST_IN_YEAR = REPORTS.map { |entry| entry.fetch(:id) }.uniq { |id| id.first(4) }.freeze
end
