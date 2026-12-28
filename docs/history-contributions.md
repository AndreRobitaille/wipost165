# Receiving Post 165 history

A reader can send a photo, scan, first-hand account, correction or identification.
Every submission goes to a private review queue in LegionPostTools. The public site
has no submission database, public status page or automatic path to publication.

## From a reader to a volunteer

1. A reader opens **Add a photo or story** or uses **Suggest a correction** or
   **Identify someone in this photo** beside an item. A correction refers to that
   specific entry. An identification refers to the whole original photograph.
2. The form shows accepted material, a checklist, a made-up example and all
   relevant questions together. Ask for a date with a year, a place, the people or
   group, the connection to Post 165 and how the contributor knows. Each file
   travels with its own description, origin, permission and credit.
3. A full name and email are required for follow-up. Phone is optional. A request
   for anonymous public credit leaves the private contact details intact.
4. The public Rails app validates the answers and resolves the item against the
   published collection. It sends the answers and uploads to the members app over
   an authenticated connection. The contributor sees a confirmation number only
   after the members app acknowledges receipt.
5. LegionPostTools queues a receipt for the contributor and an alert to the
   current Commander. The members dashboard shows pending work. Open **Officer
   tools → Public website → History submissions** to review the materials.
   The email alert points to the private workspace. Access follows the members
   application's current permissions.
6. A reviewer can ask a specific question, decline, mark a duplicate or accept
   for manual editing. The Post can decline an incomplete submission. Volunteers
   have no obligation to research an unidentified photo or pursue missing details.

## From an accepted submission to the site

Read the [History audience guide](HISTORY_AUDIENCE.md), the [editorial
instructions](../AGENTS.md#post-history-and-public-copy) and the
[editing guide](development.md#editing-the-history). Check the contributor's
permission, requested public credit and supporting records before writing.
For corrections, follow the original item link and check other appearances of
the same information. Preserve the original scans and faithful transcriptions.

Work from authorized material in the private archive. Create only the approved
public text and web renditions for this repository. Check for private addresses,
contact information, correspondence, filenames and embedded metadata. Keep the
submission, contact name and email, private notes and original uploads out of Git.
Use the normal review, tests and authorized public release process. Verify the new
public address, then record that link in LegionPostTools to finish the review.
[LegionPostTools issue 238](https://github.com/AndreRobitaille/LegionPostTools/issues/238)
tracks direct editorial publishing as a future feature.

## Operational boundary

- The browser posts a same-site multipart form to `/history/contribute` with
  Rails forgery protection. Action logs filter the entire contribution. The form
  excludes analytics, forbids third-party submissions and images and uses
  no-store and no-referrer headers.
- The server sends a JSON text field called `payload` and ordered `files[]`
  parts to `POST /history_submissions/intake` at the members origin. Production
  uses a dedicated write-only `history_intake_token` in encrypted credentials.
  This is separate from the publisher's read-only website token. Never put
  either credential in a browser, public log, form or test fixture.
- Use JPEG, PNG, WebP or PDF. Check content, MIME type and extension. Up to
  five files can be sent, with 15 MiB per file, 30 MiB combined and 32 MiB
  for the multipart request. An individual file entry requires a caption,
  origin, license and credit. The members app owns durable private storage.
- A UUID identifies one submission across retries. A repeated identical request
  returns the same receipt. Changing an already accepted request produces a
  conflict. On uncertain delivery, keep the page open and retry with the same
  answers and files. No browser storage is used for drafts. With scripting off,
  select files again after a validation error.
- During an authorized release, the members app must support validation-only
  before running `bin/rails runner script/verify_history_intake.rb` in the public
  web container. It checks authentication, a public sample image and parsing
  using the server-only `History-Validation-Only: 1` header. The members endpoint
  must return `{"valid":true}` without storage or mail. This does not prove inbox
  delivery. Use the members workflow tests for decisions, dashboard, recipient
  routing, reply links and retry behavior.
- Local integration can use `HISTORY_INTAKE_ORIGIN=http://127.0.0.1:PORT` and
  a dedicated local-only `HISTORY_INTAKE_TOKEN` with an isolated members test
  service, test mail and synthetic data. Keep live credentials out of those
  tests. The separate Sites preview has no intake credential, accepts no POSTs
  and links to the public Rails form.
