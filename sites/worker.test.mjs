import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { createWorker } from './worker.mjs';

// Use a disposable checkout for the generated templates and assets.
const root = mkdtempSync(join(process.cwd(), 'tmp', 'post165-templates-'));
after(() => rmSync(root, { recursive: true, force: true }));
mkdirSync(join(root, '.openai'));
writeFileSync(join(root, '.openai/hosting.json'), '{}');
const exportEnv = { ...process.env, RAILS_ENV: 'development', PUBLIC_SITE_PREVIEW: '0', PUBLIC_SITE_EDITION: 'v1', PUBLIC_SITE_COMING_SOON: '0' };
execFileSync('bin/rails', ['runner', 'script/export_site_preview.rb', root], { env: exportEnv, stdio: 'pipe' });
const templates = JSON.parse(readFileSync(join(root, 'worker/templates.json')));
const NOW = Date.parse('2026-10-07T17:00:00Z');
const TOKEN = 'synthetic-test-website-token';
const baseEvent = {
  id: 'public-1', title: 'Public gathering', description: 'Hello\nNext line\n\nAnother paragraph.',
  location: 'Two Rivers', all_day: false, starts_at: '2026-10-24T08:30:00-05:00',
  ends_at: null, starts_on: null, ends_on_exclusive: null, cancelled: false,
  category: 'public_event', updated_at: '2026-10-01T12:00:00Z'
};
const feed = events => ({ schema_version: 1, timezone: 'America/Chicago', complete: true, from: '2026-10-07', to: '2027-01-05', events });
const detail = event => ({ schema_version: 1, timezone: 'America/Chicago', event });
const upstream = (body, headers = {}) => new Response(JSON.stringify(body), { headers: {
  'Content-Type': 'application/json', 'Cache-Control': 'private, max-age=300, must-revalidate', Date: new Date(NOW).toUTCString(), ...headers
} });
async function request(path, fetcher, options = {}) {
  const worker = createWorker(templates, { fetcher, clock: options.clock || (() => NOW) });
  const response = await worker.fetch(new Request(`https://preview.example${path}`, options.request), { PUBLISHER_TOKEN: options.token ?? TOKEN });
  return { response, html: await response.text() };
}

test('an export with sample content enabled cannot overwrite a previous build', t => {
  const target = mkdtempSync(join(process.cwd(), 'tmp', 'post165-sample-check-'));
  t.after(() => rmSync(target, { recursive: true, force: true }));
  mkdirSync(join(target, '.openai'));
  writeFileSync(join(target, '.openai/hosting.json'), '{}');
  mkdirSync(join(target, 'dist'));
  const sentinel = join(target, 'dist/index.html');
  writeFileSync(sentinel, 'previous build');
  const result = spawnSync('bin/rails', ['runner', 'script/export_site_preview.rb', target], {
    env: { ...exportEnv, PUBLIC_SITE_PREVIEW: '1' }, encoding: 'utf8'
  });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Export requires development, V1, live-content mode/);
  assert.equal(readFileSync(sentinel, 'utf8'), 'previous build');
});

test('bookmark and sharing assets are exported and served without publisher access', async () => {
  const worker = createWorker(templates, { fetcher: () => { throw new Error('Unexpected publisher request'); } });
  const paths = ['/favicon.ico', '/favicon-96x96.png', '/apple-touch-icon.png', '/icon-192.png', '/icon.png', '/site.webmanifest', '/sharing/post-165-v1.jpg'];
  for (const path of paths) {
    const bytes = readFileSync(join(root, 'dist/client', path));
    assert.deepEqual(bytes, readFileSync(new URL(`../public${path}`, import.meta.url)));
    let assetRequest;
    const response = await worker.fetch(new Request(`https://preview.example${path}`), {
      ASSETS: { fetch: request => { assetRequest = request; return new Response(bytes); } }
    });
    assert.equal(assetRequest.url, `https://preview.example${path}`);
    assert.deepEqual(Buffer.from(await response.arrayBuffer()), bytes);
  }
});

test('live collection uses the fixed public API and keeps its credential out of HTML', async () => {
  let calls = 0;
  const { response, html } = await request('/events?from=private&origin=https://evil.example', async (url, init) => {
    calls++;
    assert.equal(url, 'https://members.wipost165.org/public/v1/events?from=2026-10-07&to=2027-01-05');
    assert.equal(init.headers.Authorization, `Bearer ${TOKEN}`);
    assert.equal(init.redirect, 'manual');
    assert.equal(init.cache, 'no-store');
    return upstream(feed([{ ...baseEvent, private_notes: 'PRIVATE-SENTINEL' }]));
  });
  assert.equal(calls, 1);
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.match(response.headers.get('x-robots-tag'), /noindex/);
  assert.match(html, /Saturday, October 24, 2026 · 8:30 AM CDT/);
  assert.match(html, /href="\/events\/public-1"/);
  assert.doesNotMatch(html, /synthetic-test-website-token|PRIVATE-SENTINEL|EXAMPLE OCCASION|__SITES_|preview-note/);
});

test('static pages and blocked routes never fetch publisher content', async () => {
  const never = () => { throw new Error('Unexpected publisher request'); };
  for (const path of ['/why-the-legion', '/visit', '/contact', '/about', '/history/explore', '/history', '/history/robert-e-burns', '/membership', '/veteran-help']) {
    const { response, html } = await request(path, never, { token: '' });
    assert.equal(response.status, 200);
    assert.match(html, /<h1/);
  }
  for (const path of ['/people', '/people/story/portrait/revision/small.webp', '/public/v1/events', '/api', '/worker/templates.json']) {
    assert.equal((await request(path, never)).response.status, 404);
  }
  assert.equal((await request('/events', never, { request: { method: 'POST' } })).response.status, 405);
});

test('About and the main menu open the reader, which requests cards and public search data separately', async () => {
  const never = () => { throw new Error('Unexpected publisher request'); };
  const about = await request('/about', never);
  const main = about.html.match(/<main\b[^>]*>([\s\S]*?)<\/main>/)[1];
  assert.match(main, /<a\b(?=[^>]*\bid="explore-history")(?=[^>]*\bhref="\/history\/explore")[^>]*>/);
  assert.match(main, /Browse photos and stories/);
  const home = await request('/history/explore', never);
  assert.match(home.html, /\/assets\/history_reader-[\w-]+\.css/);
  assert.match(home.html, /import "history_reader"/);
  const item = await request('/history/explore/see-corps-connie', never);
  assert.equal(item.response.headers.get('Location'), '/history/explore#see-corps-connie');
  assert.equal((await request('/history/explore/see-unknown', never)).response.status, 404);
  assert.equal(home.html.match(/class="portrait"/g).length, 3);
  const more = await request('/history/explore/stories/2', never);
  assert.equal(more.html.match(/class="portrait"/g).length, 3);
  assert.doesNotMatch(more.html, /story\/corps-photo/);
  assert.equal((await request('/history/explore/stories/999', never)).response.status, 404);
  const catalog = await request('/history/explore/catalog', never);
  assert.match(catalog.response.headers.get('content-type'), /application\/json/);
  assert.ok(JSON.parse(catalog.html).stories.some(s => s.id === 'walsh-field'));
  const contribute = await request('/history/contribute?kind=fix&item=see-corps-photo&extra=discard', never);
  assert.equal(contribute.response.headers.get('Location'), 'https://wipost165.org/history/contribute?kind=fix&item=see-corps-photo');
  assert.equal((await request('/history/contribute', never, { request: { method: 'POST' } })).response.status, 405);
  const explorer = await request('/history/explore?view=index', never);
  assert.equal(explorer.response.status, 200);
  assert.match(explorer.html, /<title>Explore Post 165 history/);
  assert.match(explorer.html, /\/assets\/post_history-[\w-]+\.css/);
  assert.match(explorer.html, /import "post_history"/);
  assert.match(explorer.html, /href="#see-map"/);
  assert.match(explorer.html, /\/assets\/history\/two-rivers-1954-[\w-]+\.webp/);
  const stories = Array.from(explorer.html.matchAll(/data-story="([^"]+)"/g), match => match[1]);
  const index = Array.from(explorer.html.matchAll(/data-index="([^"]+)"/g), match => match[1]);
  assert.deepEqual(index.sort(), stories.sort());
  assert.ok(stories.includes('postcard') && stories.includes('walsh-field'));
  for (const id of ['community-house-culligan', 'city-hall-culligan', 'postcard-address', 'map-school', 'pearl-harbor-channel']) {
    assert.ok(explorer.html.includes(`id="see-${id}"`));
    assert.ok(explorer.html.includes(`href="#see-${id}"`));
  }
  for (const image of new Set(explorer.html.match(/\/assets\/history\/[\w-]+\.webp/g))) {
    assert.ok(readFileSync(join(root, 'dist/client', image)).length > 0, image);
  }
  const old = await request('/history/explore.html', never);
  assert.equal(old.response.status, 302);
  assert.equal(old.response.headers.get('Location'), '/history/explore');
});

test('the chronology, collection and individual pages are available without the publisher', async () => {
  const never = () => { throw new Error('Unexpected publisher request'); };
  const index = await request('/history', never);
  assert.match(index.html, /id="collection"/);
  const records = Array.from(index.html.matchAll(/data-record="([^"]+)"/g), match => match[1]);
  assert.equal(new Set(records).size, records.length);
  assert.ok(records.includes('history-continuation'));
  assert.ok(records.includes('phoenix-1941'));
  const images = new Set(index.html.match(/\/assets\/history\/[\w-]+\.webp/g));
  assert.equal(images.size, records.length * 2);
  const scripts = new Set(index.html.match(/\/assets\/post_history-[\w-]+\.(?:js|css)/g));
  assert.equal(scripts.size, 2);
  const originals = new Set(index.html.match(/\/assets\/history-originals\/[\w-]+\.jpg/g));
  assert.ok(originals.size >= 6);
  for (const asset of [...images, ...scripts, ...originals]) {
    assert.ok(readFileSync(join(root, 'dist/client', asset)).length > 0, asset);
  }
  const stories = Object.keys(templates.pages).filter(path => path.startsWith('/history/') && path !== '/history/explore');
  const sections = Array.from(index.html.matchAll(/data-section="([^"]+)"/g), match => match[1]);
  assert.equal(sections.pop(), 'more-stories');
  const [timeline, more] = index.html.split('<section id="more-stories"');
  const chapters = html => Array.from(html.matchAll(/<article class="ph-chapter [^"]+" id="([^"]+)"/g), match => match[1]);
  assert.deepEqual(chapters(timeline), sections);
  assert.ok(sections.includes('drill-team'));
  assert.ok(chapters(more).includes('city-manager'));
  assert.deepEqual(stories.slice().sort(), [...sections, ...chapters(more)].map(slug => '/history/' + slug).sort());
  for (const path of stories) {
    assert.ok(index.html.includes(`id="${path.slice('/history/'.length)}"`), path);
    const { response, html } = await request(path, never);
    assert.equal(response.status, 200);
    assert.match(html, /<h1/);
    if (path === '/history/gavel') assert.match(html, /data-record="history-continuation"/);
    assert.doesNotMatch(html, /synthetic-test-website-token|__SITES_|preview-note/);
    const old = await request(path + '.html', never);
    assert.equal(old.response.status, 302);
    assert.equal(old.response.headers.get('Location'), path);
  }
  const missing = await request('/history/missing', never);
  assert.equal(missing.response.status, 404);
  assert.match(missing.html, /href="\/history"/);
  assert.match(missing.html, /href="\/history#collection"/);
});

test('details support a modal and direct URL with escaped text', async () => {
  const event = { ...baseEvent, title: '<script>evil()</script> __SITES_title__', description: '<img src=x onerror=evil()>\nSafe', location: '"quoted" & local', ends_at: '2026-10-24T14:00:00-05:00' };
  for (const modal of [false, true]) {
    const { response, html } = await request('/events/public-1', async () => upstream(detail(event)), { request: { headers: modal ? { 'Turbo-Frame': 'event-details' } : {} } });
    assert.equal(response.status, 200);
    assert.match(html, /&lt;script&gt;evil\(\)&lt;\/script&gt; __SITES_title__/);
    assert.doesNotMatch(html, /<script>evil|<img src=x/);
    assert.match(html, /Until Oct 24, 2:00 PM CDT/);
    assert.match(html, modal ? /<turbo-frame id="event-details">/ : /<html/);
    assert.match(html, modal ? /<h2.*data-event-dialog-target="heading"/ : /<h1 id="event-title"/);
    if (modal) assert.doesNotMatch(html, /<html/);
  }
});

test('cancelled events remain visible but are not promoted on home', async () => {
  const events = [{ ...baseEvent, cancelled: true }, { ...baseEvent, id: 'public-2', title: 'Next active gathering', starts_at: '2026-10-27T08:30:00-05:00' }];
  assert.match((await request('/events', async () => upstream(feed(events)))).html, /CANCELLED/);
  const home = await request('/', async () => upstream(feed(events)));
  assert.match(home.html, /Next active gathering/);
  assert.doesNotMatch(home.html, /Public gathering/);
  const cancelled = await request('/events/public-1', async () => upstream(detail(events[0])));
  assert.match(cancelled.html, /This event has been cancelled/);
  assert.doesNotMatch(cancelled.html, /Plan your first visit →/);
});

test('all-day exclusive ends, DST times, past state and unknown locations match Rails semantics', async () => {
  const allDay = { ...baseEvent, all_day: true, starts_at: null, starts_on: '2026-11-01', ends_on_exclusive: '2026-11-03', location: null };
  let result = await request('/events/public-1', async () => upstream(detail(allDay)));
  assert.match(result.html, /Sunday, November 1, 2026 – November 2, 2026 · All day/);
  assert.match(result.html, /To be confirmed/);
  result = await request('/events/public-1', async () => upstream(detail({ ...baseEvent, starts_at: '2026-11-11T11:00:00-06:00' })));
  assert.match(result.html, /Wednesday, November 11, 2026 · 11:00 AM CST/);
  result = await request('/events/public-1', async () => upstream(detail({ ...baseEvent, starts_at: '2026-10-06T11:00:00-05:00' })));
  assert.match(result.html, /already taken place/);
});

test('published details and downloads use the same calendar dates, location and canonical URL', async () => {
  const path = '/events/public-1';
  const event = { ...baseEvent, title: 'Dinner, music & friends', location: 'Park, 12 Main St', ends_at: '2026-10-24T10:30:00-05:00' };
  const fetchEvent = async () => upstream(detail(event));
  const { html } = await request(path, fetchEvent);
  assert.match(html, /href="\/events\/public-1\/calendar\.ics"/);
  const href = html.match(/href="(https:\/\/calendar\.google\.com[^"]+)"/)[1].replaceAll('&amp;', '&');
  const google = new URL(href);
  assert.equal(google.pathname, '/calendar/render');
  assert.equal(google.searchParams.get('dates'), '20261024T133000Z/20261024T153000Z');
  assert.equal(google.searchParams.get('details'), 'https://wipost165.org/events/public-1');
  assert.equal(google.searchParams.get('location'), event.location);
  assert.match(html, /www\.google\.com\/maps\/search\/\?api=1&amp;query=Park%2C%2012%20Main%20St/);
  assert.match(html, /data-event-device="desktop"/);
  for (const [agent, device, map] of [
    ['Android', 'android', 'geo:0,0?q='],
    ['iPhone', 'ios', 'https://maps.apple.com/?q=']
  ]) {
    const mobile = await request(path, fetchEvent, { request: { headers: { 'User-Agent': agent, 'Turbo-Frame': 'event-details' } } });
    assert.ok(mobile.html.includes(`data-event-device="${device}"`));
    assert.ok(mobile.html.includes(`href="${map}Park%2C%2012%20Main%20St"`));
    assert.match(mobile.html, /class="event-tool event-native-calendar"/);
  }
  const download = await request(path + '/calendar.ics', fetchEvent);
  assert.match(download.response.headers.get('Content-Disposition'), /^inline;/);
  assert.equal(download.response.headers.get('content-type'), 'text/calendar; charset=utf-8');
  assert.match(download.html, /DTSTART:20261024T133000Z\r\nDTEND:20261024T153000Z/);
  assert.ok(download.html.includes('SUMMARY:Dinner\\, music & friends'));
  const allDay = { ...baseEvent, all_day: true, starts_at: null, starts_on: '2026-11-01', ends_on_exclusive: '2026-11-03', location: 'To be confirmed' };
  const allDayFile = await request(path + '/calendar.ics', async () => upstream(detail(allDay)));
  assert.match(allDayFile.html, /DTSTART;VALUE=DATE:20261101\r\nDTEND;VALUE=DATE:20261103/);
  assert.doesNotMatch((await request(path, async () => upstream(detail(allDay)))).html, /View on map/);
  for (const changes of [{ cancelled: true }, { starts_at: '2026-10-07T08:00:00-05:00' }, { title: 'Honor funeral' }]) {
    const load = async () => upstream(detail({ ...baseEvent, ...changes }));
    assert.doesNotMatch((await request(path, load)).html, /Apple Calendar|Google Calendar/);
    assert.equal((await request(path + '/calendar.ics', load)).response.status, 404);
  }
});

test('empty calendar differs from unavailable and unavailable has no sample fallback', async () => {
  assert.match((await request('/events', async () => upstream(feed([])))).html, /No upcoming public dates/);
  for (const status of [401, 429, 500, 503, 302]) {
    const result = await request('/events', async () => new Response('private upstream details', { status }));
    assert.match(result.html, /calendar is temporarily unavailable/);
    assert.doesNotMatch(result.html, /private upstream details|No upcoming public dates|EXAMPLE/);
  }
  assert.match((await request('/', async () => { throw new Error(TOKEN); })).html, /public calendar is temporarily unavailable/);
  assert.equal((await request('/events/public-1', async () => upstream(detail(baseEvent)), { token: '' })).response.status, 503);
});

test('404 and 503 details retain their status, modal frame, and retry behavior', async () => {
  for (const status of [404, 401, 503]) {
    const result = await request('/events/public-1', async () => new Response('secret', { status }), { request: { headers: { 'Turbo-Frame': 'event-details' } } });
    assert.equal(result.response.status, status === 404 ? 404 : 503);
    assert.match(result.html, /<turbo-frame id="event-details">/);
    assert.doesNotMatch(result.html, /secret/);
    if (status !== 404) assert.match(result.html, /event-dialog#retry/);
  }
});

test('invalid, partial, stale, oversized and mismatched responses fail closed', async () => {
  const cases = [
    () => upstream({ ...feed([baseEvent]), complete: false }),
    () => upstream({ ...feed([baseEvent]), from: '2026-10-06' }),
    () => upstream({ ...feed([baseEvent]), timezone: 'not/a-zone' }),
    () => upstream(feed([baseEvent, baseEvent])),
    () => upstream(feed([{ ...baseEvent, starts_at: '2026-02-30T10:00:00Z' }])),
    () => upstream(feed([{ ...baseEvent, category: 'internal' }])),
    () => upstream(feed([{ ...baseEvent, starts_at: '2027-05-01T10:00:00Z' }])),
    () => upstream(feed([baseEvent]), { Age: '300' }),
    () => upstream(feed([baseEvent]), { Date: new Date(NOW - 301000).toUTCString() }),
    () => upstream(feed([baseEvent]), { 'Cache-Control': 'public, max-age=300' }),
    () => upstream(feed([baseEvent]), { 'Content-Length': '3000000' }),
    () => new Response('{bad json', { headers: { 'Content-Type': 'application/json' } })
  ];
  for (const fetcher of cases) assert.match((await request('/events', fetcher)).html, /calendar is temporarily unavailable/);
  assert.equal((await request('/events/another-id', async () => upstream(detail(baseEvent)))).response.status, 503);
});

test('freshness expiry while reading hides data; later requests revalidate withdrawal', async () => {
  let now = NOW;
  const expired = await request('/events/public-1', async () => {
    const response = upstream(detail(baseEvent), { Age: '299' });
    const originalGetReader = response.body.getReader.bind(response.body);
    response.body.getReader = () => { now += 2000; return originalGetReader(); };
    return response;
  }, { clock: () => now });
  assert.equal(expired.response.status, 503);
  let calls = 0;
  const worker = createWorker(templates, { clock: () => NOW, fetcher: async () => ++calls === 1 ? upstream(detail(baseEvent)) : new Response('', { status: 404 }) });
  const req = new Request('https://preview.example/events/public-1');
  assert.equal((await worker.fetch(req, { PUBLISHER_TOKEN: TOKEN })).status, 200);
  assert.equal((await worker.fetch(req, { PUBLISHER_TOKEN: TOKEN })).status, 404);
  assert.equal(calls, 2);
});
