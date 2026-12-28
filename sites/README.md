# Post 165 working V1 preview on Sites

The history explorer, map, timeline and chapter pages use the approved web
images and readings in Rails. The exporter takes assets from the production
build. The local adapter tests check each page and its assets. Updating
this separate preview requires its own publication step.

The design, copy, markup, fonts, assets and browser interactions come from the
Rails application in `AndreRobitaille/wipost165`, via `script/export_site_preview.rb`.
The export generates templates, not sample events or a frozen calendar.
Do not hand-edit generated templates or redesign this separate checkout.

Sites runs a Cloudflare Worker, so `worker/worker.mjs` supplies the database-free
public calendar adapter. It reads only the published events API, server-side,
using the read-only website token stored as the Sites secret `PUBLISHER_TOKEN`.
No AI API key is needed. Credentials, private member data, and the member
introduction feed stay out of source and public assets. Requests fail closed; there is no stale
or sample fallback. HTML is no-store and noindex. Static informational pages
remain usable during calendar outages.

Build: `node build.mjs`. Output: `dist/server/index.js` and `dist/client/`.
Regenerate this checkout from Rails after changing views or assets; use the Sites
workflow to save and deploy the existing project. The old V2 Site and Hetzner
production site are separate and are not updated by this build.

The preview serves the History reader, story batches, search catalog and full
index from the export. Add and correction links open the public Rails site.
The preview handles no submissions and needs no intake credential.
