require "marcel"

# A transient request. The members service alone owns the record and its files.
class HistoryContribution
  include ActiveModel::Validations

  FIELDS = {
    "photos" => %w[when where people post],
    "story" => %w[when where people post account],
    "fix" => %w[before change],
    "identify" => %w[who spot]
  }.freeze
  SOURCES = {
    "witness" => [ "I was there or know the person", "How were you involved? What did you see or recognize?" ],
    "family" => [ "A family member told me or wrote it down", "Who was it? How were they involved and what did they tell you or write?" ],
    "scan" => [ "A file I’m including", "Name the file and point out the words or detail that confirm this." ],
    "print" => [ "A newspaper, book or printed record", "Give the title, date, page and the detail that confirms this." ],
    "web" => [ "A website", "Paste a link to the exact page and tell us where to look on it." ]
  }.freeze
  LICENSES = {
    "own" => "I took the photo or created the document",
    "grant" => "The owner gave permission to publish it",
    "public" => "The source allows others to publish it"
  }.freeze
  FILE_TYPES = {
    "image/jpeg" => %w[.jpeg .jpg], "image/png" => %w[.png], "image/webp" => %w[.webp], "application/pdf" => %w[.pdf]
  }.freeze
  MAX_FILES = 5
  MAX_FILE_BYTES = 15.megabytes
  MAX_TOTAL_BYTES = 30.megabytes
  LONG_FIELDS = %w[account change evidence caption].freeze
  FILE_FIELDS = %w[caption origin license rights].freeze
  COMMON = %w[request_id kind full_name email phone credit basis evidence].freeze
  UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
  PLACEHOLDER = %r{\A(?:x+|tbd|test|unknown|unsure|none|don.?t know|not sure|n/?a|idk|[?.-]+)\z}i

  attr_reader :fields, :item, :rows

  validate :check_details, :check_contact, :check_evidence, :check_documents

  def initialize(input)
    @fields = (COMMON + FIELDS.fetch(input["kind"], [])).index_with { |key| value(input[key]) }
    %w[permission complete].each { |key| fields[key] = input[key] == "1" }
    @item = HistoryItem.find(value(input["item"])) if %w[fix identify].include?(kind)
    documents = input.fetch("attachments", {})
    raise ActionController::BadRequest unless documents.respond_to?(:each_pair) && documents.keys.size <= MAX_FILES

    @rows = {}
    documents.each_pair do |index, row|
      raise ActionController::BadRequest unless index.to_s.match?(/\A[0-4]\z/) && row.respond_to?(:each_pair)

      metadata = FILE_FIELDS.index_with { |key| value(row[key]) }
      next if row["file"].blank? && metadata.values.all?(&:blank?)

      @rows[index.to_s] = { file: row["file"], metadata: metadata }
    end
  end

  def kind = fields["kind"]
  def files = rows.values.pluck(:file)

  def payload
    result = fields.merge("attachments" => rows.values.pluck(:metadata))
    result.merge!("target_title" => item.title, "target_url" => item.url) if item
    result
  end

  private

  def value(raw)
    return "" if raw.nil?
    raise ActionController::BadRequest unless raw.is_a?(String) && raw.valid_encoding? && !raw.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/)

    raw.strip
  end

  def check_text(key, text, field = key)
    limit = LONG_FIELDS.include?(key) ? 4_000 : 300
    if text.blank?
      errors.add(field, "Please answer this question.")
    elsif text.size > limit
      errors.add(field, "Please use at most #{limit} characters.")
    elsif text.match?(PLACEHOLDER)
      errors.add(field, "Give a specific detail you can confirm.")
    elsif %w[account caption].include?(key) && text.scan(/[[:alnum:]]+/).size < 3
      errors.add(field, "Describe the people and what was happening, or the part of the document that matters.")
    end
  end

  def check_details
    errors.add(:base, "Please reopen the form and try again.") unless UUID.match?(fields["request_id"])
    errors.add(:kind, "Choose what you’d like to add.") unless FIELDS.key?(kind)
    FIELDS.fetch(kind, []).each { |key| check_text(key, fields[key]) }
    if %w[fix identify].include?(kind)
      errors.add(:item, "Choose the matching item.") if item.nil? || (kind == "identify" && !item.photograph?)
    elsif fields["when"].present? && !fields["when"].match?(/\b(?:18|19|20)\d{2}s?\b/)
      errors.add(:when, "Include a year, even if it’s approximate. For example, summer 1968.")
    end
    if kind == "fix" && fields["change"].present? && fields["change"] == fields["before"]
      errors.add(:change, "Give the corrected wording. It currently matches the original.")
    end
    if kind == "identify" && fields["spot"].split.size < 2
      errors.add(:spot, "Give the row and position or a detail that points to the person.")
    end
  end

  def check_contact
    %w[full_name email credit].each { |key| check_text(key, fields[key]) }
    if fields["full_name"].split.count { |part| part.match?(/\p{L}/) } < 2
      errors.add(:full_name, "Enter your first and last names.")
    end
    email = fields["email"]
    unless URI::MailTo::EMAIL_REGEXP.match?(email) && email.split("@").last.include?(".")
      errors.add(:email, "Enter an email address like alex@example.org.")
    end
    if fields["phone"].present? && !fields["phone"].gsub(/\D/, "").size.between?(7, 20)
      errors.add(:phone, "Include a phone number with area code or leave this blank.")
    end
    errors.add(:phone, "Use at most 300 characters.") if fields["phone"].size > 300
    %w[permission complete].each { |key| errors.add(key, "Please confirm this before sending.") unless fields[key] }
  end

  def check_evidence
    evidence = fields["evidence"]
    errors.add(:basis, "Choose how you know.") unless SOURCES.key?(fields["basis"])
    check_text("evidence", evidence)
    if fields["basis"] == "web" && !evidence.match?(%r{https?://[^\s/]+\.[^\s]+}i)
      errors.add(:evidence, "Include a link to the exact page and say what it confirms.")
    elsif fields["basis"] == "print" && !evidence.match?(/\b(?:18|19|20)\d{2}\b/)
      errors.add(:evidence, "Give the publication, year, page and supporting passage.")
    elsif evidence.split.size < 3 || evidence.match?(/\b(no (?:evidence|source|proof)|(?:do not|don’t|don't) know (?:who|anything)|please research)\b/i)
      errors.add(:evidence, "Give a specific memory or record a volunteer can check.")
    end
  end

  def check_documents
    if rows.empty? && (kind == "photos" || fields["basis"] == "scan")
      errors.add(:files, "Choose the photo or document you described.")
    end
    total = 0
    captions = Set.new
    rows.each do |n, row|
      file, details = row.values_at(:file, :metadata)
      if valid_upload?(file)
        total += file.size
      else
        errors.add("file_#{n}", "Choose a JPEG, PNG, WebP or PDF up to 15 MB with the matching file extension.")
      end
      details.each { |key, text| check_text(key, text, "#{key}_#{n}") }
      unless LICENSES.key?(details["license"])
        errors.add("license_#{n}", "Confirm permission to publish this file or remove it.")
      end
      unless captions.add?(details["caption"].squish.downcase)
        errors.add("caption_#{n}", "These captions are identical. What makes this file different?")
      end
      if details["license"] != "own" && details["rights"].split.size < 3
        errors.add("rights_#{n}", "Include the credit and how you received permission or the terms for reuse.")
      end
    end
    errors.add(:files, "Keep all the files together under 30 MB.") if total > MAX_TOTAL_BYTES
  end

  def valid_upload?(file)
    return false unless file.is_a?(ActionDispatch::Http::UploadedFile) && file.size.between?(1, MAX_FILE_BYTES)
    name = file.original_filename.to_s
    return false if !name.valid_encoding? || !name.size.between?(1, 255) || name.match?(/[[:cntrl:]"]|[\\\/]/)

    FILE_TYPES[file.content_type]&.include?(File.extname(name).downcase) && Marcel::MimeType.for(file.tempfile) == file.content_type
  end
end
