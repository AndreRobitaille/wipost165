module HistoryExamples
  def example_details(kind = "story")
    base = {
      "kind" => kind, "request_id" => SecureRandom.uuid,
      "full_name" => "Jordan Example", "email" => "jordan@example.org", "phone" => "",
      "credit" => "Anonymous", "basis" => "witness", "evidence" => "I helped carry the chairs.",
      "permission" => "1", "complete" => "1"
    }
    case kind
    when "identify"
      base.merge("item" => "source-corps-community-house", "who" => "Example Person", "spot" => "Front left")
    when "fix"
      base.merge("item" => "see-corps-connie", "before" => "Left", "change" => "Right")
    else
      base.merge("when" => "Spring 1968", "where" => "Example Hall in Two Rivers", "people" => "The band",
        "post" => "A Post 165 rehearsal", "account" => "I helped set up chairs before the rehearsal.")
    end
  end

  def example_upload(filename = "band.webp", type = "image/webp")
    file = Tempfile.new([ "history-test", ".webp" ], binmode: true)
    file.write(File.binread(Rails.root.join("app/assets/images/history/corps-community-house-small.webp")))
    file.rewind
    ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: filename, type: type)
  end

  def example_attachment(file)
    { "file" => file, "caption" => "Band before the concert", "origin" => "My album",
      "license" => "own", "rights" => "Example family" }
  end
end
