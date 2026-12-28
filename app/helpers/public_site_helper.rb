module PublicSiteHelper
  PUBLIC_ORIGIN = "https://wipost165.org".freeze
  EVENT_MAP_PREFIXES = {
    android: "geo:0,0?q=",
    ios: "https://maps.apple.com/?q=",
    desktop: "https://www.google.com/maps/search/?api=1&query="
  }.freeze
  NON_MAP_LOCATIONS = [
    /\b(t\.?b\.?[adc]|unknown|undecided|pending|(to be|will be) (confirmed|determined|announced|decided|advised)|not (yet )?(recorded|set|known|confirmed|specified))\b/i,
    %r{^(n/?a|none|not applicable|[-?–—]+|teams)$}i,
    %r{https?://|www\.|\b(online|virtual|zoom|webex|skype|webinar|teleconference|conference call|phone (call|only)|(by|via) phone|dial[- ]in|google meet|teams meeting|(microsoft|ms) teams|meet\.google\.com)\b}i
  ].freeze
  # Below 900px the harbor is the full page width. Above that, object-fit: cover in a
  # row at least 590px tall paints about 885–893px of the 3:2 artwork (measured), so a
  # flat 900px slot is the drawn width. 52vw described the column and selected 480/768.
  # No 1800w file: the master is 1536px, and an upscale is neither sharper nor cheaper
  # than the 1536 candidate browsers already pick when the slot is ~1800 (desktop 2x).
  HARBOR_SIZES = "(max-width: 900px) 100vw, 900px".freeze
  HARBOR_SOURCES = [
    [ "two-rivers-harbor-illustration-480.webp", "480w" ],
    [ "two-rivers-harbor-illustration-768.webp", "768w" ],
    [ "two-rivers-harbor-illustration-1024.webp", "1024w" ],
    [ "two-rivers-harbor-illustration-1200.webp", "1200w" ],
    [ "two-rivers-harbor-illustration.webp", "1536w" ]
  ].freeze
  DOCUMENT_TITLE = "American Legion Post 165, Two Rivers".freeze
  HISTORY_DESCRIPTION = "Read about Robert E. Burns, how Memorial Drive got its name and the Sons’ drum and bugle corps in Two Rivers, Wisconsin.".freeze
  SHARING_IMAGE_URL = "#{PUBLIC_ORIGIN}/sharing/post-165-v1.jpg".freeze
  SHARING_IMAGE_ALT = "The American Legion logo on the left, beside Post 165 and Two Rivers on the right, on a blue background.".freeze
  # Static public pages. Upcoming public event URLs are added from the feed.
  SITEMAP_PATHS = (%w[/ /why-the-legion /events /visit /about /history/explore /history /contact /membership /veteran-help] +
    PostHistory::STORIES.map(&:path)).freeze
  PAGE_HEADINGS = {
    "events" => "Events", "visit" => "Visit Us", "about" => "About the Post", "history" => "History of Post 165",
    "history_explore" => "Explore Post 165 history",
    "contact" => "Contact", "membership" => "Membership", "help" => "Veteran Help", "why_legion" => "Why the Legion?"
  }.freeze
  # Page copy with the on-page headline removed. Shared templates use the V1 wording.
  PAGE_DESCRIPTIONS = {
    "v1" => {
      "why_legion" => "Some conversations start a little easier when you’ve both served. Where they go from there is the good part.",
      "home" => "Military service is our common bond. Fellowship, mutual helpfulness, and service to our community keep that bond alive.",
      "events" => "Public occasions over the next three months. Find a date and make a plan. Your first time here? A public event is a good way to get to know us.",
      "visit" => "Start with a public event—it’s a good way to get to know us. We meet the first Tuesday of each month at 6:30 p.m. at the Manitowoc Rifle & Pistol Club.",
      "about" => "Veterans at American Legion Post 165 in Two Rivers, Wisconsin, support fellow veterans and their families, honor military service and serve the community.",
      "history_explore" => "Photographs, letters and newspaper accounts show how Post 165 helped veterans and brought neighbors together in Two Rivers.",
      "history" => HISTORY_DESCRIPTION,
      "contact" => "Questions about a first visit, membership, or getting involved? Mailing address: American Legion Post 165, PO Box 11, Two Rivers, WI 54241.",
      "membership" => "Interested in joining? Learn who’s eligible for the American Legion and how membership works at Post 165 in Two Rivers.",
      "help" => "For questions about veterans benefits, start with the Manitowoc County Veteran Services Office. The Post’s contact channels are not emergency services."
    },
    "v2" => {
      "events" => "Public occasions over the next three months. Plan your first visit.",
      "visit" => "Start with a public event—it’s a good way to get to know us. Regular Post meetings are on the first Tuesday of each month at 6:30 p.m.",
      "contact" => "Questions about coming along, membership, or the Post? Start here. Mailing address: American Legion Post 165, PO Box 11, Two Rivers, WI 54241."
    }
  }.freeze
  COMING_SOON_DESCRIPTION = "Website coming soon. Robert E. Burns American Legion Post 165, Two Rivers, Wisconsin. We’re preparing our new website. Please check back soon.".freeze
  V2_HOME_WITH_PEOPLE = "Veterans. Neighbors. Good company. A few faces to know before you walk in. Meet someone, or see what’s coming up.".freeze
  V2_HOME_WITHOUT_PEOPLE = "Get to know your local American Legion Post. Plan a first visit, or see what’s coming up.".freeze

  def history_credit(source)
    link_to_if(source.page_url, source.credit, source.page_url)
  end

  def history_share_button(story, **options)
    share = HistoryItem.find("chapter-#{story.slug}").share
    tag.button "Share", type: "button", hidden: true, **options,
      data: { share_title: share[:title], share_text: share[:text], share_url: share[:url] }
  end

  def public_document_title
    heading = public_page_heading
    return DOCUMENT_TITLE if heading.blank?

    "#{heading} – #{DOCUMENT_TITLE}"
  end

  def public_page_description
    return COMING_SOON_DESCRIPTION if Rails.configuration.x.public_site_coming_soon
    return not_found_description if @page_error == :not_found
    return unavailable_description if @page_error == :unavailable
    return v2_home_description if !public_site_v1? && action_name == "home"
    return @profile.introduction.to_s.squish.truncate(150) if @profile
    return event_meta_description if @event
    return @history_story.intro if @history_story
    return @history_item.snippet if @history_item
    return "Send a photograph, document, memory or correction about Post 165 to the Post for review." if contribution_page?

    edition = public_site_v1? ? "v1" : "v2"
    PAGE_DESCRIPTIONS.dig(edition, action_name) || PAGE_DESCRIPTIONS.dig("v1", action_name)
  end

  def public_canonical_url
    path = case action_name
    when "person" then @profile ? person_path(@profile) : request.path
    when "event" then @event ? event_path(@event) : request.path
    when "history_story" then @history_story&.path || request.path
    when "history_explore" then @history_item&.share_path || request.path
    else request.path
    end
    "#{PUBLIC_ORIGIN}#{path}"
  end

  def history_sharing_image
    return @history_item.preview if @history_item
    return HistoryItem.find("chapter-#{@history_story.slug}").preview if @history_story
    return HistoryPreview.image("braun-group") if action_name == "history"
    HistoryPreview.image("snow-throw") if action_name == "history_explore"
  end

  def history_detail_page?
    action_name == "history_story" || (action_name == "history_explore" && request.path_parameters.key?(:item))
  end

  def public_website_schema
    PublicDiscovery.website_schema
  end

  def public_organization_schema
    PublicDiscovery.organization_schema
  end

  def public_json_ld_blocks
    blocks = []
    blocks << public_website_schema if action_name == "home"
    blocks << public_organization_schema
    if action_name == "event" && PublicDiscovery.event_schema?(@event)
      blocks << PublicDiscovery.event_schema(@event, url: public_canonical_url)
    end
    blocks
  end

  def person_context
    @remembered_person ? { person: @remembered_person.slug } : {}
  end

  def table_navigation
    case action_name
    when "home", "person" then :people
    when "events", "event" then :events
    when "visit", "contact" then :visit
    end
  end

  def public_contact_email
    PublicPost.email
  end

  def public_contact_phone
    Rails.configuration.x.public_contact_phone.presence
  end

  def public_contact_available?
    public_contact_email.present? || public_contact_phone.present?
  end

  def post_facebook_url
    PublicPost::FACEBOOK_URL
  end

  def public_phone_href
    "tel:#{public_contact_phone.to_s.gsub(/[^+0-9]/, '')}"
  end

  def contribution_page? = controller_name == "history_contributions"

  # Keep the external Google library off the initial rendering path.
  def public_google_tag
    return if contribution_page?
    id = Rails.configuration.x.ga4_measurement_id.to_s.strip
    return unless id.match?(PublicSiteEnv::GA4_MEASUREMENT_ID)

    nonce = content_security_policy_nonce.presence
    script_options = {}
    script_options[:nonce] = true if nonce
    javascript_tag(google_tag_script(id), script_options)
  end

  def self.robots_txt
    <<~TEXT
      # Allow crawlers to read each page's noindex directive during preparation.
      # This file is not access control; the coming-soon setting controls public exposure.
      User-agent: *
      Disallow:

      Sitemap: #{PUBLIC_ORIGIN}/sitemap.xml
    TEXT
  end

  def harbor_illustration_srcset
    HARBOR_SOURCES.map { |name, width| "#{asset_path(name)} #{width}" }.join(", ")
  end

  def launch_harbor_page?
    public_site_v1? && action_name == "home" && @page_error.nil?
  end

  def launch_event_page?
    %w[events event].include?(action_name)
  end

  def launch_page_stylesheet
    return "event_actions" if launch_event_page?
    return "history_contribution" if contribution_page?
    return "history_reader" if action_name == "history_explore" && !@history_index
    return "post_history" if post_history_page?
    return "post_pages" if %w[about membership help].include?(action_name)
    "why_legion" if action_name == "why_legion"
  end

  def public_site_javascript
    if contribution_page?
      return safe_join([ tag.meta(name: "turbo-visit-control", content: "reload"),
        javascript_include_tag("history_contribution", type: "module") ])
    end
    # The document reader owns its fragment history. Turbo restoration would
    # fetch a fresh page on Back and discard the active search and focus.
    if post_history_page?
      return safe_join([ tag.meta(name: "turbo-visit-control", content: "reload"), javascript_inline_importmap_tag ], "\n")
    end

    javascript_importmap_tags(public_site_v1? && !launch_event_page? ? "@hotwired/turbo-rails" : "application")
  end

  def burns_portrait_path
    Rails.application.assets.resolver.resolve("history/burns.webp")
  end

  def first_visit_subject
    @remembered_person ? "First visit to Post 165 — meeting #{@remembered_person.name}" : "First visit to Post 165"
  end

  def event_time(event)
    if event.all_day?
      label = event.starts_on.strftime("%A, %B %-d, %Y")
      if event.ends_on_exclusive && event.ends_on_exclusive > event.starts_on + 1
        label += " – #{(event.ends_on_exclusive - 1).strftime('%B %-d, %Y')}"
      end
      return "#{label} · All day"
    end
    return "Date and time to be confirmed" unless event.starts_at

    event.starts_at.strftime("%A, %B %-d, %Y · %-I:%M %p %Z")
  end

  def event_link_device
    platform = request.headers["Sec-CH-UA-Platform"]
    agent = request.user_agent.to_s
    return :android if platform == '"Android"' || agent.match?(/Android/i)
    return :ios if platform == '"iOS"' || agent.match?(%r{iPhone|iPad|iPod|Macintosh.*Mobile/}i)

    :desktop
  end

  def event_map_urls(location)
    place = location.to_s.squish
    return if place.blank? || NON_MAP_LOCATIONS.any? { |pattern| pattern.match?(place) }

    query = ERB::Util.url_encode(place)
    EVENT_MAP_PREFIXES.transform_values { |prefix| "#{prefix}#{query}" }
  end

  def event_google_calendar_url(event)
    calendar = EventCalendar.new(event, url: public_canonical_url)
    "https://calendar.google.com/calendar/render?#{calendar.google_query}"
  end

  private

  def public_page_heading
    return "Website coming soon" if Rails.configuration.x.public_site_coming_soon
    return "History page unavailable" if @page_error == :not_found && history_detail_page?
    return "That page isn’t here" if @page_error == :not_found
    return "Please check back shortly" if @page_error == :unavailable
    return if action_name == "home"
    return "Meet #{@profile.name}" if @profile
    return @event.title if @event
    return @history_story.title if @history_story
    return @history_item.headline if @history_item
    return "Add to Post 165 history" if contribution_page?

    PAGE_HEADINGS.fetch(action_name)
  end

  def v2_home_description
    @people&.any? ? V2_HOME_WITH_PEOPLE : V2_HOME_WITHOUT_PEOPLE
  end

  def not_found_description
    return "This page is unavailable. The history of Post 165 includes a chronology, photographs and records." if history_detail_page?

    if public_site_v1?
      "That page isn’t here. Visit the public calendar or contact the Post for current information."
    else
      "That page isn’t here. The introduction or event may no longer be available."
    end
  end

  def unavailable_description
    if public_site_v1?
      "Please check back shortly. We can’t load this event right now."
    else
      "Please check back shortly. We can’t load this introduction or event right now."
    end
  end

  def event_meta_description
    parts = []
    parts << "This event has been cancelled." if @event.cancelled?
    parts << "This event has already taken place." if !@event.cancelled? && @event.past?
    parts << @event.description.to_s.squish if @event.description.present?
    parts << event_time(@event)
    parts << @event.location_name if @event.location_name.present?
    parts << "Please check with the Post before making plans."
    parts.join(" ").squish.truncate(150)
  end

  def google_tag_script(id)
    src = "https://www.googletagmanager.com/gtag/js?id=#{id}"
    <<~JS
      window.dataLayer = window.dataLayer || [];
      function gtag(){dataLayer.push(arguments);}
      gtag('js', new Date());
      gtag('config', #{id.to_json}, { send_page_view: false });
      (function() {
        var nonce = document.currentScript && document.currentScript.nonce;
        // Capture the first page and any visits that finish before the deferred tag loads.
        // After that, GA4 Enhanced Measurement handles Turbo's history changes.
        var lastPage;
        function pageURL() { return window.location.href.split("#")[0]; }
        function queuePageView() {
          var url = pageURL();
          if (url === lastPage) return;
          gtag("event", "page_view", {
            page_location: url, page_title: document.title, page_referrer: lastPage || document.referrer
          });
          lastPage = url;
        }
        queuePageView();
        document.addEventListener("turbo:load", queuePageView);

        var interactions = ["pointerdown", "keydown", "touchstart"];
        function inject() {
          interactions.forEach(function(type) { window.removeEventListener(type, inject, true); });
          if (window.__ga4ScriptInjected) return;
          window.__ga4ScriptInjected = true;
          var script = document.createElement("script");
          script.async = true;
          script.fetchPriority = "low";
          script.onload = function() {
            document.removeEventListener("turbo:load", queuePageView);
            // Turbo can push the URL before Google starts listening, then wait for CSS.
            // Count that visit with its new title only if it finishes at the same URL.
            var pending = pageURL();
            if (pending !== lastPage) {
              document.addEventListener("turbo:load", function() {
                if (pageURL() === pending) queuePageView();
              }, { once: true });
            }
          };
          if (nonce) script.nonce = nonce;
          script.src = #{src.to_json};
          document.head.appendChild(script);
        }
        interactions.forEach(function(type) {
          window.addEventListener(type, inject, { capture: true, passive: true });
        });
        window.addEventListener("load", function() {
          if (window.requestIdleCallback) {
            window.requestIdleCallback(inject, { timeout: 1500 });
          } else {
            window.setTimeout(inject, 1500);
          }
        });
      })();
    JS
  end
end
