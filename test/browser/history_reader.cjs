// Optional local browser regression. See docs/development.md. This runner
// blocks off-site and non-GET requests, including real form submissions.
const assert = require("node:assert/strict")
const { chromium } = require("playwright")
const site = new URL(process.env.HISTORY_CHECK_ORIGIN || "http://127.0.0.1:3167")
assert.equal(site.hostname, "127.0.0.1")
const reader = site.origin + "/history/explore"

async function check(browser, width) {
  const page = await browser.newPage({
    viewport: { width, height: 800 }, isMobile: width < 500, hasTouch: width < 500
  })
  const errors = []
  const batches = []
  page.on("pageerror", error => errors.push(error.message))
  page.setDefaultTimeout(10000)
  await page.route("**/*", route => {
    const request = route.request()
    const url = new URL(request.url())
    if (url.origin !== site.origin || request.method() !== "GET") return route.abort()
    if (url.pathname.startsWith("/history/explore/stories/")) batches.push(url.pathname)
    return route.continue()
  })

  await page.goto(site.origin)
  await page.locator(".launch-nav").getByText("History", { exact: true }).click()
  await page.waitForSelector("#look")
  await page.evaluate(() => document.fonts.ready)
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width)
  const cards = page.locator(".stories .portrait")
  assert.equal(await cards.count(), 3)
  assert.deepEqual(batches, [])

  const bottom = async gap => page.evaluate(offset => {
    const list = document.querySelector("#history-list")
    scrollTo(0, list.getBoundingClientRect().bottom + scrollY - innerHeight + offset)
  }, gap)
  await bottom(-15)
  await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))))
  assert.equal(await cards.count(), 3)
  assert.deepEqual(batches, [])
  await bottom(5)
  await cards.nth(5).waitFor()
  assert.equal(await cards.count(), 6)
  assert.deepEqual(batches, ["/history/explore/stories/2"])
  const sixth = cards.nth(5)
  await sixth.click()
  await page.waitForSelector(".work")
  await page.locator("[data-return]").click()
  await sixth.waitFor()
  assert.ok(await sixth.evaluate(card => card === document.activeElement))
  assert.equal(await cards.count(), 6)

  // The selected card may have been centered, with the footer already in view.
  // Approach the end again in the direction a reader scrolls.
  await bottom(-45)
  await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))))
  const total = Number(await page.getAttribute("#history-list", "data-total"))
  for (let count = 6; count < total; count += 3) {
    await bottom(3)
    await cards.nth(Math.min(count + 3, total) - 1).waitFor()
  }
  const paths = await cards.evaluateAll(list => list.map(card => card.getAttribute("href")))
  assert.equal(paths.length, total)
  assert.equal(new Set(paths).size, total)
  assert.equal(batches.length, Math.ceil(total / 3) - 1)

  await page.fill("#look", "Connie")
  await page.press("#look", "Enter")
  await page.locator('a[href="#history/person/corps-connie"]').first().click()
  await page.waitForSelector(".work")
  assert.equal(await page.getAttribute("[data-add=fix]", "href"), "/history/contribute?kind=fix&item=see-corps-connie")
  assert.equal(await page.getAttribute("[data-add=identify]", "href"), "/history/contribute?kind=identify&item=source-corps-community-house")

  const pins = await page.locator(".picture a.pin").evaluateAll(links =>
    links.map(link => [link.textContent.trim(), link.getAttribute("aria-label")]))
  assert.ok(pins.length > 0)
  for (const [number, name] of pins) assert.ok(name.startsWith(number + ". "))

  await page.evaluate(() => {
    window.shared = []
    Object.defineProperty(navigator, "share", { configurable: true, value: async data => window.shared.push(data) })
    Object.defineProperty(navigator, "canShare", { value: () => true })
  })
  await page.click(".work [data-share]")
  assert.equal(await page.evaluate(() => window.shared[0].url), "https://wipost165.org/history/explore#see-corps-connie")
  await page.evaluate(() => Object.defineProperty(navigator, "share", { value: undefined }))
  await page.click(".work [data-share]")
  await page.waitForSelector("#sharebox[open]")
  assert.match(await page.inputValue("#link-copy"), /#see-corps-connie$/)
  await page.goBack()
  await page.waitForSelector("#sharebox[open]", { state: "hidden" })
  await page.click("[data-add=identify]")
  await page.waitForSelector("#contribution")
  await page.click("a[data-zoom]")
  await page.waitForSelector("#hc-zoom[open]")
  await page.goBack()
  await page.waitForSelector("#hc-zoom[open]", { state: "hidden" })
  await page.fill("#f-who", "Synthetic Example")
  await page.click("[data-history-return]")
  await page.click("[data-keep]")
  assert.equal(await page.inputValue("#f-who"), "Synthetic Example")
  await page.click("[data-history-return]")
  await page.click("[data-discard]")
  await page.waitForSelector(".work")
  await page.goto(reader + "#years-1954-drill")
  await page.locator(".compare button").first().click()
  await page.waitForSelector("#enlarged[open]")
  assert.ok(await page.evaluate(() => {
    const pane = document.querySelector("#enlarged .pan")
    return pane.scrollWidth > pane.clientWidth || pane.scrollHeight > pane.clientHeight
  }))
  await page.goBack()
  await page.goto(reader + "#history/find?q=nonezzzzzz")
  await page.waitForSelector(".nothing")
  assert.match(await page.innerText("main"), /No matches/)
  await page.goto(site.origin + "/about")
  const invitation = page.getByRole("link", { name: "Browse photos and stories", exact: true })
  assert.equal(await invitation.count(), 1)
  const picture = page.locator(".pa-invitation img")
  await picture.scrollIntoViewIfNeeded()
  const bounds = await picture.boundingBox()
  await page.mouse.click(bounds.x + bounds.width / 2, bounds.y + bounds.height / 2)
  await page.waitForURL(reader)
  await page.waitForSelector("#look")
  assert.deepEqual(errors, [])
  await page.close()
  console.log(width + "px — full story list, navigation, sharing, correction targets, form return and document zoom passed")
}

async function run() {
  const browser = await chromium.launch({ executablePath: process.env.CHROME_BIN })
  try {
    for (const width of [320, 390, 1366]) await check(browser, width)
  } finally {
    await browser.close()
  }
}

run().catch(error => { console.error(error); process.exitCode = 1 })
