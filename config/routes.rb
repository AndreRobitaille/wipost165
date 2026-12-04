Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  scope format: false do
    get "robots.txt", to: "public_crawl#robots", as: :robots
    get "sitemap.xml", to: "public_crawl#sitemap", as: :sitemap
    get "llms.txt", to: "public_crawl#llms", as: :llms
  end

  root "public_site#home"
  { "home" => "/", "contact-us" => "/contact", "about-post-165" => "/about" }.each do |legacy, destination|
    get legacy, to: redirect(status: 301) { |_params, request|
      URI::Generic.build(path: destination, query: request.query_string.presence).to_s
    }, format: false
  end
  get "people/:id/portrait/:revision/:size.webp", to: "portraits#show", as: :published_portrait,
    constraints: { id: /[A-Za-z0-9_-]+/, revision: /[A-Za-z0-9_-]+/, size: /small|large/ }, format: false
  get "people/:slug", to: "public_site#person", as: :person
  get "events", to: "public_site#events", as: :events
  get "events/:slug/calendar.ics", to: "event_calendars#show", as: :event_calendar, format: false
  get "events/:slug", to: "public_site#event", as: :event
  get "visit", to: "public_site#visit", as: :visit
  get "why-the-legion", to: "public_site#why_legion", as: :why_legion
  get "about", to: "public_site#about", as: :about
  get "contact", to: "public_site#contact", as: :contact
  get "membership", to: "public_site#membership", as: :membership
  get "veteran-help", to: "public_site#help", as: :veteran_help
end
