// Exercise the inline script rendered by Rails without contacting Google.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'

const window = new EventTarget()
const document = new EventTarget()
const scripts = []
window.window = window
window.document = document
window.location = { href: 'https://example.test/visit#main-content' }
document.title = 'Visit'
document.referrer = 'https://example.test/'
document.createElement = () => ({})
document.head = { appendChild: script => scripts.push(script) }

runInNewContext(readFileSync(0, 'utf8'), window)
const configs = window.dataLayer.filter(args => args[0] === 'config')
assert.equal(configs.length, 1)
assert.equal(configs[0][2].send_page_view, false, 'the explicit landing view replaces the config view')
const views = () => [...window.dataLayer].filter(args => args[1] === 'page_view').map(args => ({ ...args[2] }))
document.dispatchEvent(new Event('turbo:load'))
window.location.href = 'https://example.test/visit'
document.dispatchEvent(new Event('turbo:load'))
assert.equal(views().length, 1, 'fragment changes stay on the current page')
assert.equal(scripts.length, 0)
window.dispatchEvent(new Event('pointerdown'))
window.dispatchEvent(new Event('keydown'))
assert.equal(scripts.length, 1)

window.location.href = 'https://example.test/events'
document.title = 'Events'
document.dispatchEvent(new Event('turbo:load'))
document.dispatchEvent(new Event('turbo:frame-load'))
assert.deepEqual(views(), [
  { page_location: 'https://example.test/visit', page_title: 'Visit', page_referrer: 'https://example.test/' },
  { page_location: 'https://example.test/events', page_title: 'Events', page_referrer: 'https://example.test/visit' }
])

// Turbo has pushed this URL, but is waiting for a stylesheet before rendering.
window.location.href = 'https://example.test/contact'
scripts[0].onload()
assert.equal(views().length, 2)
document.title = 'Contact'
document.dispatchEvent(new Event('turbo:load'))
assert.deepEqual(views()[2], {
  page_location: 'https://example.test/contact', page_title: 'Contact', page_referrer: 'https://example.test/events'
})

window.location.href = 'https://example.test/about'
document.title = 'About'
document.dispatchEvent(new Event('turbo:load'))
assert.equal(views().length, 3, 'GA4 handles history changes once loaded')
