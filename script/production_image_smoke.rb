require "action_dispatch/testing/integration"
require "nokogiri"
require "json"

def verify!(condition, message)
  raise message unless condition
end

checks = []
%w[v1 v2].each do |edition|
  Rails.configuration.x.public_site_edition = edition
  Rails.configuration.x.public_site_preview = false
  Rails.configuration.x.public_site_coming_soon = false
  Rails.configuration.x.public_site_launch_ready = true
  Rails.configuration.x.public_contact_phone = "+1 (920) 555-0123"
  [ "help@example.test", "" ].each do |email|
    Rails.configuration.x.public_contact_email = email.presence
    request = ActionDispatch::Integration::Session.new(Rails.application)
    request.host! "wipost165.org"
    request.https!
    %w[/membership /contact /veteran-help].each do |path|
      request.get path
      verify!(request.response.status == 200, "#{edition} #{path}: unexpected status")
      html = Nokogiri::HTML(request.response.body)
      main = html.at_css("main")
      verify!(main, "Missing main content")
      if path == "/veteran-help"
        officer = main.at_css('a[href="tel:+19205550123"]')
        verify!(officer&.text&.include?("Call our Service Officer"), "Service Officer phone missing")
      else
        verify!(main.css('a[href^="tel:"]').empty? && !main.text.include?("555-0123"), "Service Officer phone leaked")
      end
      email_links = main.css('a[href^="mailto:"]')
      shows_email = email_links.any? { |link| link["href"].split("?", 2).first == "mailto:help@example.test" }
      verify!(email.present? ? shows_email : email_links.empty?, "#{edition} #{path}: wrong email availability")
      if path == "/membership"
        verify!(main.at_css(".post-join-contact").present? == email.present?, "Empty membership enquiry")
        verify!(main.at_css('a[href="/visit"]'), "Missing meeting-visit action")
      elsif path == "/contact"
        verify!(main.at_css(".launch-contact-pending, .contact-pending").present? == email.blank?, "Wrong postal fallback")
        verify!(main.text.include?("PO Box 11"), "Missing mailing address")
      end
      checks << { edition: edition, path: path, email_enabled: email.present? }
    end
  end
end
request = ActionDispatch::Integration::Session.new(Rails.application)
request.host! "wipost165.org"
request.https!
request.get "/up"
verify!(request.response.status == 200, "Health check failed")
Rails.configuration.x.public_site_edition = "v1"
%w[/about /history /history/explore /history/explore?view=index /history/robert-e-burns /history/contribute].each do |path|
  request.get path
  verify!(request.response.status == 200, "#{path} did not render in the image")
  html = Nokogiri::HTML(request.response.body)
  if path == "/about"
    verify!(html.at_css('.pa-invitation a#explore-history[href="/history/explore"]'), "Missing history link")
  elsif path == "/history/explore"
    verify!(html.css("#history-list a.portrait").size == 3, "Wrong initial story count")
    verify!(html.at_css('#history-reader a[href="/history/contribute"]'), "Missing contribution link")
  elsif path == "/history/contribute"
    verify!(html.at_css("form#contribution #f-email[required]"), "Missing submission form")
    verify!(!request.response.body.include?("googletagmanager"), "Tracking on contribution page")
  else
    verify!(html.at_css("post-history #source-burns"), "Missing Burns document on #{path}")
    verify!(html.at_css("#see-map-school"), "Missing Two Rivers map") if path == "/history/explore?view=index"
  end
  files = request.response.body.scan(%r{/assets/(?:history/[\w-]+\.webp|(?:post_history|history_reader|history_collection|history_share|history_contribution)-[\w-]+\.(?:css|js))}).uniq
  verify!(files.any?, "No history assets on #{path}")
  files.each do |file|
    verify!(Rails.public_path.join(file.delete_prefix("/")).size?, "Missing compiled asset #{file}")
  end
  checks << { edition: "v1", path: path, history_assets: files.size }
end
request.get "/history/explore/see-corps-connie"
verify!(request.response.status == 200, "Shared History item unavailable")
card = Nokogiri::HTML(request.response.body).at_css('meta[property="og:image"]')
verify!(card&.[]("content") == "https://wipost165.org#{HistoryPreview.image("corps-community-house").path}",
  "Wrong shared photograph")
HistoryPreview.all.each do |preview|
  path = preview.path
  verify!(Rails.public_path.join(path.delete_prefix("/")).size?, "Missing History preview #{path}")
end
request.get "/history/explore/stories/2"
verify!(request.response.status == 200 && Nokogiri::HTML(request.response.body).css("a.portrait").size == 3, "Missing second batch")
request.get "/history/explore/catalog"
verify!(request.response.status == 200 && JSON.parse(request.response.body).fetch("sources").size == PostHistory::SOURCES.size, "Incomplete history index")
request.get "/people/synthetic-check"
verify!(request.response.status == 404, "V1 people route exposed")
asset = Nokogiri::HTML(request.response.body).at_css('link[rel="stylesheet"]')&.[]("href")
verify!(asset.present?, "Compiled stylesheet missing")
request.get asset
verify!(request.response.status == 200 && request.response.body.include?("font-display"), "Compiled stylesheet unavailable")
puts JSON.generate(result: "passed", environment: "isolated production image, no network or credentials", checks: checks)
