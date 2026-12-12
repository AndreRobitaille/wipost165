# Page speed and navigation, December 12, 2026

## Public site

Lighthouse 13.8.0 in Chromium 159 checked the nine pages in the public sitemap
on mobile and desktop. Mobile performance ranged from 85 on Veteran Help to 92
on Home. Largest Contentful Paint (LCP) ranged from 0.8 to 2.1 seconds on mobile.
Desktop performance was 100 throughout. All 18 runs scored 100 on automated
accessibility, best practices and SEO checks. These are [lab measurements](https://developers.google.com/speed/docs/insights/v5/about).
Real visitor timings, assistive technology use and search rankings remain unmeasured.

| Public page | Mobile performance / 100 | Mobile LCP (seconds) |
| --- | ---: | ---: |
| Home | 92 | 1.5 |
| Why the Legion? | 90 | 2.1 |
| Events | 89 | 0.8 |
| Event details | 90 | 1.0 |
| First visit | 87 | 0.8 |
| Contact | 90 | 0.8 |
| About the Post | 88 | 0.8 |
| Membership | 88 | 0.8 |
| Veteran Help | 85 | 0.8 |

The public runs included the deferred Google script, about 181 KiB per cold
load. Analytics accepted three preliminary test requests before I corrected
the request filter. All 18 runs above blocked collection. I did not check the
Analytics dashboard.

## Local comparison

Both builds used production Rails settings, precompiled assets, compression, a
synthetic event and a cold browser cache. The baseline was `928d0ab`. Google’s
external script and collection were blocked in both builds to isolate the site's
own work. The public site's event, network and third-party costs differ.

| Page | Mobile transfer before (KiB) | After (KiB) |
| --- | ---: | ---: |
| Home | 218 | 201 |
| Why the Legion? | 855 | 224 |
| Events | 132 | 133 |
| Event details | 114 | 115 |
| First visit | 131 | 115 |
| Contact | 111 | 95 |
| About the Post | 134 | 117 |
| Membership | 115 | 99 |
| Veteran Help | 114 | 98 |

The phone selected an 864-pixel painting and a 224-pixel emblem. The brushwork
is slightly softer at close inspection. Both images keep the original framing,
and larger screens can still request the original painting. The emblem sizes
use lossless WebP after resizing, with the original PNG as a fallback.

On an emulated 412-pixel phone with 150 ms latency, about 1.6 Mbps down and a
fourfold CPU slowdown, median LCP fell from 2.53 to 1.21 seconds on *Why the
Legion?* and from 1.44 to 1.32 seconds on Home over three cold runs per build.
The two event pages retained their full controls and grew by about 1 KiB each.

Preloading both body fonts delayed the first readable content by roughly 0.1
seconds on several pages, so the site uses
[adjusted fallback fonts](https://web.dev/articles/css-size-adjust) while Noto
downloads. Mobile Lighthouse layout shift fell from 0.100 to 0.006 on Veteran
Help. About rose from 0.004 to 0.033, and desktop Membership rose from 0.005
to 0.026. Some paragraph text still reflows when the fonts arrive.
The settled Veteran Help captures matched
the original pixels on [phone](2026-12-12-pagespeed/veteran-help-412.png) and
[desktop](2026-12-12-pagespeed/veteran-help-1440.png).

## Navigation and page views

- Home → Why the Legion? → Events → First visit → About → Membership → Contact
  → Veteran Help → Home took eight page requests, down from 15 for the same eight
  clicks. [Page-specific styles](https://turbo.hotwired.dev/handbook/drive#removing-assets-when-they-change)
  can change without starting the whole document over. A direct informational
  visit loads one local JavaScript module instead of ten. Event pages retain
  their calendar, map and dialog controls.
- After leaving an event, the canonical link and structured data describe only
  the destination. Turbo replaces the body on navigation, which is why the
  [JSON-LD lives there](https://developers.google.com/search/docs/appearance/structured-data/intro-structured-data).
- With the actual Google tag on local pages and collection intercepted, Home →
  First visit → Contact → Home previously produced seven page views. The same
  route now produces four. A separate ten-visit route produced ten page views.
  Tests covered early navigation, a stylesheet that finished after Google
  loaded, browser Back and Forward, and the event dialog.
  Opening the dialog or using the skip link adds no page view.
- The site queues the first page and visits that Google missed while loading.
  [GA4 Enhanced Measurement](https://developers.google.com/analytics/devguides/collection/ga4/views)
  must continue to observe browser history for subsequent visits. The stream
  settings were unchanged.

## Other checks

- Chromium covered 26 viewport widths from 320 to 1920 pixels, enlarged text,
  keyboard focus, Escape, opening fresh event details twice, navigation back,
  and direct event links with JavaScript disabled. Firefox 162 and WebKit 27.2
  also passed the nine-page desktop and phone navigation checks. Android, iPhone
  and iPad emulation checked the calendar and map destinations. Actual external
  apps and physical devices were outside the test.
- Production-mode V2 pages with synthetic data also passed checks for assets,
  structured data and horizontal overflow at 390 and 1440 pixels.
- All 13 external link destinations responded. MyLegion required cookies to
  complete its redirects. No form was submitted and no call or text was sent.
- A simulated publisher DNS failure previously caused HTTP 500 on Home, Events,
  event details and the sitemap. The first two now retain the outage notice and
  useful links. Missing live details return 503 with a retry interval. Static
  pages and the sitemap still load.
- The dependency check flagged [CVE-2026-144293](https://github.com/advisories/GHSA-q3c8-h5pg-2836)
  and [CVE-2026-144294](https://github.com/advisories/GHSA-xr87-hm5c-qpwp) in
  `websocket-driver` 0.9.1. Updating only that gem to 0.9.2 cleared the audit.

## Repeat the checks

Run `bin/ci` for the offline page view, publishing failure and markup tests.
For a local speed comparison, use the same fixtures and server settings on both
builds. Run Lighthouse with a fresh profile and add `--preset=desktop` for the
second pass. Use one argument per block pattern.

```sh
lighthouse http://127.0.0.1:3001/why-the-legion \
  --blocked-url-patterns='*googletagmanager.com/*' \
  --blocked-url-patterns='*collect*' \
  --blocked-url-patterns='*google-analytics.com/*' \
  --blocked-url-patterns='*doubleclick.net/*' \
  --only-categories=performance,accessibility,best-practices,seo
```

For a separate analytics check, intercept all outbound requests before opening
a local page. Allow only local resources and the Google tag script. Inspect
the blocked `page_view` requests for counts, titles, locations and referrers.
Count the events in batched requests individually.
