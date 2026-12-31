# A new rendition of the original gets a new URL wherever that record appears.
class HistoryPreview < Data.define(:key, :source, :headline)
  # A chapter's first reference can be a notice or a list of names. Prefer
  # the illustration in the account when those are different.
  CHAPTER_COVERS = {
    "memorial-drive" => "appeal", "snow-festival" => "snow-throw", "homecoming" => "welcome-servers",
    "forest-view" => "krenke-procession", "a-daughters-letter" => "annette", "boys-state" => "junior-rotarians",
    "pioneers-rest" => "wreath-1986", "blue-star" => "blue-star-behringers", "combined-guard" => "guard-line",
    "wall-escort" => "wall-2019", "park-banners" => nil, "last-bugle" => "guard-dent"
  }.freeze

  def self.chapter_cover(story)
    CHAPTER_COVERS.fetch(story.slug) { story.sources.first&.id }
  end

  def self.image(id)
    new(id, PostHistory.source(id), nil)
  end

  def self.all
    HistoryItem.all.values.map(&:preview).uniq
  end

  def path
    version = if source
      original = Rails.application.assets.resolver.resolve(source.image)
      [ File.basename(original, ".webp"), *crop ].join("-")
    else
      "#{key}-#{Digest::SHA256.hexdigest(headline).first(12)}"
    end
    "/assets/history-cards/#{version}.jpg"
  end

  def alt = source ? source.alt : "#{headline} · Post 165, Two Rivers"

  # Preserve whole photographs. For tall newspaper columns use the
  # selected passage, or open on the top of the column at a readable size.
  def crop
    return [] unless source&.kind == "Newspaper" && source.height > source.width

    source.detail&.fetch(:bounds) || [ 0, 0, source.width, source.width ]
  end
end
