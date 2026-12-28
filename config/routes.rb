Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  scope format: false do
    get "robots.txt", to: "public_crawl#robots", as: :robots
    get "sitemap.xml", to: "public_crawl#sitemap", as: :sitemap
    get "llms.txt", to: "public_crawl#llms", as: :llms
  end

  root "public_site#home"
  # Previous public site. Query strings stay on the destination.
  get "home", to: redirect(path: "/", status: 301), format: false
  get "contact-us", to: redirect(path: "/contact", status: 301), format: false
  get "about-post-165", to: redirect(path: "/about", status: 301), format: false
  get "people/:id/portrait/:revision/:size.webp", to: "portraits#show", as: :published_portrait,
    constraints: { id: /[A-Za-z0-9_-]+/, revision: /[A-Za-z0-9_-]+/, size: /small|large/ }, format: false
  get "people/:slug", to: "public_site#person", as: :person
  get "events", to: "public_site#events", as: :events
  get "events/:slug/calendar.ics", to: "event_calendars#show", as: :event_calendar, format: false
  get "events/:slug", to: "public_site#event", as: :event
  get "visit", to: "public_site#visit", as: :visit
  get "why-the-legion", to: "public_site#why_legion", as: :why_legion
  get "about", to: "public_site#about", as: :about
  get "history", to: "public_site#history", as: :history
  get "history/explore", to: "public_site#history_explore", as: :history_explore, format: false
  get "history/explore/stories/:page", to: "history_reader#cards", as: :history_cards,
    constraints: { page: /[1-9][0-9]{0,4}/ }, format: false
  get "history/explore/catalog", to: "history_reader#catalog", as: :history_catalog, format: false
  get "history/explore/:item", to: "public_site#history_explore", as: :history_item, format: false
  get "history/contribute", to: "history_contributions#new", as: :history_contribution, format: false
  post "history/contribute", to: "history_contributions#create", format: false
  get "history/:slug", to: "public_site#history_story", as: :history_story, format: false
  get "contact", to: "public_site#contact", as: :contact
  get "membership", to: "public_site#membership", as: :membership
  get "veteran-help", to: "public_site#help", as: :veteran_help
end
