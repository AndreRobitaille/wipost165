# Run inside the public web container after the members release. This only uses
# the authenticated validation path. It must never fall back to a real submit.
require "securerandom"

path = Rails.root.join("app/assets/images", PostHistory.source("corps-community-house").thumbnail)
File.open(path, "rb") do |file|
  upload = ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: "sample.webp", type: "image/webp")
  record = HistoryContribution.new(
    "request_id" => SecureRandom.uuid, "kind" => "identify", "item" => "source-corps-community-house",
    "who" => "Synthetic Example", "spot" => "Second from left",
    "basis" => "scan", "evidence" => "Synthetic upload validation only.",
    "full_name" => "Synthetic Example", "email" => "history-check@example.invalid", "credit" => "Anonymous",
    "permission" => "1", "complete" => "1",
    "attachments" => { "0" => {
      "file" => upload, "caption" => "Public preview for a connection check.",
      "origin" => "Post website", "license" => "public", "rights" => "Validation only. No publication."
    } }
  )
  abort "Invalid check inputs" unless record.valid?
  HistoryIntake.new.verify!(record)
end
puts "Members accepted validation only. No submission or email was requested."
