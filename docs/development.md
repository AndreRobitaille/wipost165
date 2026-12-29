# Local development

For what to build, use [ROADMAP](ROADMAP.md). Read [PURPOSE](PURPOSE.md) and
[UI/UX and visual guidance](UI_UX_GUIDE.md) before shaping public features; this
document covers runtime, data consumption, and verification commands.

Ruby 4.0.10, Rails 8.1, Propshaft, Hotwire/importmap. This is a database-free public
consumer of the reviewed [publishing contract](public-publishing-api-v1.md).
There is no public-site editor, login system, upload endpoint, database connection,
or background worker. The earlier development databases were not dropped; the
application no longer opens them and `bin/setup` does not run migrations.

```sh
bundle install
bin/setup --skip-server
bin/rails server -b 0.0.0.0 -p 3001
```

The root page defaults to the practical V1 launch first pass. The original full
“In good company” people experience is preserved as V2. To compare locally:

```sh
PUBLIC_SITE_EDITION=v1 bin/rails server -b 127.0.0.1 -p 3001
PUBLIC_SITE_EDITION=v2 bin/rails server -b 127.0.0.1 -p 3002
```

Edition is selected at startup, never by URL/query input. V1 uses only events,
does not load featured people or recognition context, and returns 404 on direct
story/portrait routes without contacting the publisher. Its production asset
build excludes local sample artwork in `app/assets/preview`. V2 retains the
original layout, people routes, and consent/withdrawal requirements.

Development
uses the real publishing client by default. Set `PUBLIC_SITE_PREVIEW=1` only to
use the offline labelled sample introductions/events. Production always disables preview even
if that variable is accidentally set to 1. A visitor cannot enable preview through
a query parameter. Missing published content never falls back to the sample people.

`PUBLISHER_ORIGIN` defaults to `https://members.wipost165.org`; it must be an HTTPS
origin without credentials, path, query, or fragment. `.env.example` documents
settings but Rails does not load it automatically. Export them before starting.
The publisher requires a Post-owned, read-only website token. Store it under
`legion_post_tools.website_token` in encrypted Rails credentials; production uses
`config/credentials/production.yml.enc` with its matching key supplied through
`RAILS_MASTER_KEY`. `PUBLISHER_TOKEN` is an optional operator environment override
for development. No personal editorial token belongs in this consumer.
For ordinary local startup, store the same read-only website token under that
key in development credentials with
`VISUAL=nvim EDITOR=nvim bin/rails credentials:edit --environment development`.
Development reads `config/credentials/development.yml.enc`; its matching
`development.key` and encrypted development file stay local and ignored.
It does not load production credentials.
Restart the dev server after changing credentials or preview configuration.
`PUBLIC_CONTACT_EMAIL` and `PUBLIC_CONTACT_PHONE` default to the public channels
from the [owner-supplied source](launch-content-readiness.md). Environment values
override them; an explicit blank hides that channel. With both blank, the contact
page keeps the mailing address and explains that email/phone are unavailable.
It does not pretend to send messages. Dates use the feed's timezone; interval requests use this Post's
America/Chicago calendar date.

## Content and caching

The member profiles and portraits below belong to V2. V1 shares the authenticated
event client and practical pages. Both editions use local sources for the Post
history and the Burns portrait, independent of the publisher.

`Publishing::Transport` makes bounded, non-redirecting HTTPS requests. The client
sends the website bearer token on JSON, image, and conditional requests, and never
passes it to browsers. Cache entries are separated by origin and credential;
401 clears that credential's cached access and fails closed. The client
validates v1 JSON, interval completeness and overlap, identities, dates, and portrait
URLs before use. Portraits must match the publisher's controlled, revisioned route.
Raw HTML from stories/events is escaped. Optional conversation context survives
links between an introduction, events, the first-visit page, and contact.

Each Puma process has a bounded memory cache. Cached responses retain their
original corrected HTTP age; expiry requires publisher validation. A restart simply
refetches. There is no durable content store to migrate or back up here. A brief
10-second failure backoff reduces repeated requests during outages; it never
permits expired content to be served. Cached validators can be retained for a day
without treating their stale bodies as displayable. Known detail withdrawals clear
cached collections too. Dynamic HTML is no-store and Turbo page snapshots are
disabled. Portraits load through this site's constrained
`/people/:id/portrait/:revision/:size.webp` route. Its server fetches WebP with the
website token and the same bounded private cache; browser responses are no-store.
Images have a neutral failure state; this implementation does not perform the
optional story retry on image error.

The complete upcoming-events window is 90 days. A valid empty feed and an unavailable
feed have different messages. Unknown/withdrawn details are 404; unavailable details
are 503. Static visit/contact information remains accessible during feed outages.
V1 calendar cards open fresh details in a native dialog using the `event-details`
Turbo frame. Success, 404, 503, and render-time expiry all return that frame for
modal requests. Direct URLs and JavaScript-disabled links still render full event
pages. Hover prefetch is disabled on these cards so a full-page response cannot
be substituted for the modal fragment. Closing clears the frame; reopening reads
through the same authenticated client and freshness checks.
In both editions, Add to calendar opens one inline iCalendar event on phones and
tablets. The device handles the file. Desktop visitors choose Apple Calendar
or a prefilled Google Calendar entry. Both include the public detail URL for
schedule changes. All-day entries retain their exclusive end date. Start-only
entries identify the missing end time. Each calendar request rechecks the
published event. Physical locations open directly from the published place text
using Android’s `geo:` handler, an Apple Maps link on iOS or iPadOS, or
Google Maps on desktop.
If content expires while other request work is running, the page is replaced with
an unavailable state rather than returning expired dynamic content.

## Post history

The [history section](design/2026-12-history/README.md) runs in this
Rails checkout. For a loopback review without a live publisher or analytics,
choose a free port and run the following locally.

```sh
PUBLIC_SITE_EDITION=v1 PUBLIC_SITE_PREVIEW=1 PUBLIC_SITE_COMING_SOON=0 \
  GA4_MEASUREMENT_ID='' bin/rails server -b 127.0.0.1 -p 3167
```

The main menu, footer and About photo open `/history/explore`. The server
renders the lead photograph and three cards. The reader requests the next three
from `/history/explore/stories/:page` as the last card reaches the bottom of
the screen. Searching or visiting an item loads `/history/explore/catalog` once.
The catalog reuses the public models and chapter partials. Search runs locally.
Test the name of a person in a photograph, a place and a year with multiple
accounts. Use Back to check the selected filter, visible cards, position and focus.

The full index at `/history/explore?view=index` preserves native anchors and
works without scripts. The timeline at `/history` and individual chapters keep
their original addresses. Reserve `explore` and `contribute` before the chapter
route. History rendering works without the publisher. The [contribution
guide](history-contributions.md) covers intake, private review and manual publication.

Share uses the chapter address or `/history/explore/:item`, for example
`/history/explore/see-corps-connie`. Rails serves the selected item and its
metadata before JavaScript loads. The reader still opens older bookmarks
with fragments. `HistoryItem#share` supplies the headline, short excerpt and
public URL for the device share sheet, Copy message and email. Copy link
keeps just the address. Contribution keys and original targets stay unchanged.

For a local browser check, start Rails on loopback with preview data and make
Playwright and Chromium available. Run the following from this checkout,
adjusting the port and Chromium path if needed.

```sh
HISTORY_CHECK_ORIGIN=http://127.0.0.1:3167 CHROME_BIN=/usr/bin/chromium node test/browser/history_reader.cjs
HISTORY_CHECK_ORIGIN=http://127.0.0.1:3167 CHROME_BIN=/usr/bin/chromium node test/browser/history_timeline.cjs
```

The reader check starts at the home page, loads every story in batches and exercises
search, sharing, correction links, Back and document zoom at three widths.
The timeline check covers the two lists, direct bookmarks, Back and filtering
with a separate pass for bookmarks and navigation without scripts.
Both block external requests and form posts. Exercise actual submissions only
against an isolated members test service with synthetic contact details.

### Editing the history

Start with the [standing instructions](../AGENTS.md#post-history-and-public-copy).
Review the same event in the timeline, the individual chapter, Explore,
By year and the source viewer. Preserve historical transcriptions and scans.
If a frame address changes, resolve the old fragment in both the combined reader and the full index before
lookup. Use the current address in the page and in new links.

1. Check the [fact notes](public-page-facts.md#7-about-the-post) and record
   the evidence for new claims. Preserve uncertainty about dates and
   attribution beside the relevant passage. The timeline metadata and
   discovery summary use `PublicSiteHelper::HISTORY_DESCRIPTION`. Keep
   this description out of the page body. Avoid a fixed date range.
2. Use the reviewed editorial data in `config/post_history.yml` and the
   `PostHistory` model. Keep each slug stable for the chronology fragment,
   About links and individual page. Use a concise introduction suitable
   for metadata. Write a short `label` for Contents and a `title` that
   identifies the subject even when shared on its own. Set `timeline: true`
   to include the chapter in the continuous chronology. Other chapters open
   individually in More stories. Both lists share the search index and
   sources. See the [selection examples](design/2026-12-history/README.md#timeline-review-december-28-2026).
   Set `updated` when the copy changes. In
   `PublicPageRevisions` adjust the dates for About, the explorer and the history index
   when their text changes. The sitemap and static templates use the same
   `PostHistory::STORIES` list. Use `PostHistory::SOURCES` to count the
   collection and check each image pair. Give each source a unique ID under one
   chapter. A second chapter can include the ID in `related`. For example,
   the gavel account links to Ellingboe’s history this way. Each chapter
   displays its own `references` and the full collection lists each item once.
   Keep each document’s `id="source-…"` in the HTML so that the same bookmark
   also works when the JavaScript reader is unavailable.
3. Add short stories in `config/post_exploration.yml`. Reference the
   existing source and chapter IDs. The first frame uses the story ID.
   Each additional frame or person needs a distinct ID for its
   `#see-…` bookmark. Keep the numbered photograph links in the same
   order as the caption and name selector. Verify each person’s evidence
   link and the destination of their story link. For a link to a specific
   frame, check the thumbnail against that frame. Search results should
   show the matched image and restore the story cover when cleared.
   Check paired images against both captions and the two original records.
   The By year reader uses `config/post_years.yml`. Keep each report ID
   stable (for example, `1999-book`) and file the entry in date order.
   Several accounts can share a year. The first entry is the year’s
   destination. Link to the relevant chapter and a specific stop, give
   dates to photographs independently of the event, and distinguish a
   notice from a report of what happened. Use `follow` for a related
   account. Each `pairs` crop uses the same full-image coordinates as
   the document viewer. Check the picker at 320 pixels, the finder,
   Back, a direct `#years-…` link and the native list without scripts.
4. Map locations live in `config/post_exploration_places.yml`. Each
   `#see-map-…` destination links to one or more stories. Check both
   the location and the label against the map’s SVG viewBox. Keep the
   1954 map separate from the collection and its image pairs.
5. Select historically relevant clippings and federal records for focused,
   credited display regardless of provider, and link existing hosted clips
   so readers can see the evidence. Include useful alternative text and a
   reading of the passage. Preserve the printed wording and put corrections
   in the note. Keep the working catalog separate from served assets.
6. Run `rails-check test test/integration/post_history_test.rb` and `bin/ci`.
   Check both editions, direct links, keyboard focus, Back, reduced motion,
   no-script reading, phone layouts and image enlargement. Inspect the rendered pages and
   referenced assets for private material before sharing a review.

### History assets and review

For each document the reader expects a full WebP and a small WebP in
`app/assets/images/history/`. The map is separate. In `config/post_history.yml`
add `page_url` to link a credit to its original page.
When a matching original scan is available, set `original` to the logical path
of the complete JPEG below `app/assets/images/history-originals/`. Several
clippings from one page can share `history-originals/page-ID.jpg`. Keep the
source credit and URL together with the scan. Check both reader modes and
compare the deployed bytes with the original. Keep notes and search logs
outside the assets. A source or story frame
can give a `detail` with a short `label` and `bounds` in full-image pixels
(left, top, width, height). Use a frame detail when two stories point to
different parts of a page. Check the rectangle, Fit and the native image
link on a phone. Use `records` for a frame comparing short accounts with
links to the individual documents. The `references` list adds further links
to Sources. The working image register belongs outside the asset tree.

Install ImageMagick (`magick` or `convert`) for `bin/ci` and asset compilation.
Precompilation runs `bin/rails history:previews` to build 1200×630 JPEGs in
`public/assets/history-cards/` from public WebPs. Keep the illustrated record
on the page in sync with `HistoryPreview::CHAPTER_COVERS` when a chapter uses
a different image from its first source. Accounts without their own illustration
use a card with the headline and date.

Production and the Sites exporter use `public/assets`. Development and test
each use their own manifest under `tmp/assets` so a production build cannot
mask subsequent local edits. The adapter tests generate an isolated copy
under `tmp/`. A separate private preview should serve only selected rendered
pages and their assets. Never serve the archive or working directory.

## Verification

### Indexing and sharing during development

Each public page, including the coming-soon page, has its own title and a
description taken from that page’s copy, without repeating the on-page headline.
Static titles use the plain page name, including History of Post 165. Each history
reader uses its story title. The document title is
`Page – American Legion Post 165, Two Rivers`; the home page uses only
`American Legion Post 165, Two Rivers`. A self-referencing canonical URL uses
`https://wipost165.org` and omits query strings, including V2 recognition context.
Indexable pages include matching Open Graph and X/Twitter large-image card tags,
with a 1200×630 JPEG, dimensions, MIME type and image description. History uses
the selected item’s preview. Other pages use the shared site image.
The homepage provides `WebSite` JSON-LD for Google's site name, with the Post's
`Organization` as its publisher. Indexable pages include that Organization block.
Event pages add `Event` JSON-LD from the fields already shown on the page.
Its description is the event's own text when that text is present.
All image and sharing URLs use the fixed public origin. Development, preview, coming soon,
missing pages, and feed outages stay `noindex, nofollow, nosnippet, noimageindex`.
`PUBLIC_SITE_LAUNCH_READY=1` takes effect only in production. The deployment
configuration enables it for the approved V1 launch; coming-soon and static preview
override it.
This setting does not change which feed is read or hide the local page body.

After the selected edition's final content review, the authorized release sets
`PUBLIC_SITE_COMING_SOON=0` and `PUBLIC_SITE_LAUNCH_READY=1`. Successful pages then
drop the noindex rule. Canonical URLs stay on `https://wipost165.org` for both
public hostnames. Missing and unavailable pages and portrait errors remain noindex.
Valid empty collections can be indexed at launch. Sharing tags and site-name
JSON-LD follow the same readiness/error checks and are omitted from noindex pages
and event-dialog fragments. Social services may retain previews independently;
withdrawing a page cannot erase copies already cached by another service.

All public page heads also link stable root URLs for a square 96×96 PNG favicon,
a 16/32/48 ICO, a 180×180 Apple touch icon, and a browser-mode web manifest with
192/512 PNGs. These files need no publisher access. The official emblem is fitted
proportionately on an opaque white square; Rails' placeholder icons are replaced.
See [sharing assets and verification](design/2026-10-sharing/README.md) for sources,
regeneration, and platform checks after an authorized release.

Robots directives are crawler instructions, not access controls or guarantees
about third-party previews. Keep coming-soon enabled publicly until the selected
edition's content and exposed routes are reviewed. V1 keeps member profile
routes unavailable regardless of the introductions the publisher holds. V2 requires
fictional story/portrait withdrawal before public exposure. `/robots.txt` allows
crawling so crawlers can read per-response noindex rules, including while the
coming-soon page is public, and references `https://wipost165.org/sitemap.xml`.
While coming soon is on, that sitemap lists only the homepage: every public route
serves the same holding page. Otherwise each main page includes `lastmod` from a recorded content date for
that page, and upcoming public event pages include `lastmod` from the event's
published `updated_at`. Past events stay off the sitemap
and their pages keep returning 200. Honor funerals and other withheld categories
stay off the calendar, the sitemap, `/llms.txt`, and structured data. Person URLs
stay off the sitemap and rely on their canonical tags. `/llms.txt` is generated
from the same published facts and upcoming public events. Optional
`GA4_MEASUREMENT_ID` adds the Google tag on public pages, including coming soon,
when set. A blank value omits it. `/up` and event-dialog fragments do not load
the tag. This app has no members or admin area, and no active
Content-Security-Policy. Search Console is verified by DNS, so this site does not
emit a verification meta tag. See the
[metadata verification note](verification/2026-09-27-launch-metadata.md) for checks
and platform limitations. Tests simulate launch readiness locally without a
production feed or personal API token.

### Page speed and Analytics

V1 loads Turbo on every page and adds the JavaScript controllers on the calendar
and event details. Page-specific styles follow Turbo visits. Structured data
travels with the page body so the previous event leaves when its page does.
After replacing either original Why the Legion image, run
`ruby script/build_why_images.rb` with ImageMagick 7 to rebuild the WebP sizes.

The deferred Google tag queues the landing page and early Turbo visits. Once
the tag loads, the GA4 stream’s **Page changes based on browser history events**
setting handles later visits. Keep that setting enabled with this implementation.
Google’s [page view guide](https://developers.google.com/analytics/devguides/collection/ga4/views)
explains why disabling the initial config view still allows history events.
Leave `GA4_MEASUREMENT_ID` blank for local work. The
[December checks](verification/2026-12-12-pagespeed.md) cover how to compare
loads and test navigation without sending synthetic visits to Analytics.

### Commands

```sh
bin/ci
bin/publisher-check
```

`bin/ci` runs style, gem/JS advisories, Brakeman, database-free application tests,
autoload checks, and production assets. Tests use synthetic contract fixtures and
injected HTTP responses, not the private app or its data. `bin/publisher-check` is
a separate read-only check of the configured live feed using production credentials
by default. For V1 it checks the upcoming collection and up to ten event details. V2 also
checks featured stories and their portrait variants. It fails on missing/revoked authentication and does
not publish content. A successful empty feed verifies connectivity, not real content
readiness or portrait delivery.

After asset changes, `bin/rails assets:clobber` removes generated production assets
if a previous CI build masks development assets; restart a running development
server afterward. Do not remove another process's PID file or stop another app.

See [hosting and releases](deployment/hosting-direction.md) for Kamal setup and
[implementation preview notes](design/2026-09-rails-implementation/README.md) for
browser evidence and current launch limits.

## Working preview on Sites

Sites hosts a Worker adapter, with HTML templates and assets generated from these
Rails views. It serves the same V1 routes, live published events, and Turbo dialogs.
It never fetches people or uses the private editorial API. The read-only website
token lives in the Site's secret `PUBLISHER_TOKEN`, outside source and browser
code. No AI API key is used. Static information is exported at build time; the
calendar is fetched server-side on each page/detail request, bounded to four
seconds and 2 MiB, validated against the reviewed v1 contract and five-minute
freshness limit. Browser HTML is no-store; there is no stale/sample fallback.

See [identity and refresh procedure](design/2026-10-harbor-study/sites-preview/README.md).
`sites/worker.mjs` contains only the Sites transport/rendering adapter. Change
visual design and copy in Rails, then regenerate; do not maintain a second design
in the Sites checkout. `bin/ci` includes focused adapter tests after compiling
assets. Node 22 or newer is required for these tests; no npm dependencies are
needed for the published Worker.
