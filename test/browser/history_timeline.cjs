// Local regression check for the timeline, including incoming bookmarks without scripts.
const assert = require("node:assert/strict")
const { chromium } = require("playwright")
const site = new URL(process.env.HISTORY_CHECK_ORIGIN || "http://127.0.0.1:3167")
assert.equal(site.hostname, "127.0.0.1")
const history = site.origin + "/history"

async function check(browser, width, scripts) {
  const page = await browser.newPage({
    viewport: { width, height: 820 }, isMobile: width < 500, hasTouch: width < 500,
    javaScriptEnabled: scripts, reducedMotion: "reduce"
  })
  page.setDefaultTimeout(8000)
  // With scripting disabled, Chromium loads the entire picture index up front.
  if (!scripts) page.setDefaultNavigationTimeout(45000)
  await page.route("**/*", route => {
    const request = route.request()
    if (new URL(request.url()).origin === site.origin && request.method() === "GET") return route.continue()
    return route.abort()
  })
  const errors = []
  page.on("pageerror", error => errors.push(error.message))
  const checkPosition = async id => {
    await page.waitForSelector("#" + id)
    const { y } = await page.locator("#" + id).boundingBox()
    assert.ok(y >= (width < 931 && scripts ? 54 : 0) && y < 180, id + " at " + y)
    const [content, available] = await page.evaluate(() =>
      [document.documentElement.scrollWidth, document.documentElement.clientWidth])
    assert.equal(content, available)
  }
  const backToLink = async id => {
    await page.goBack()
    await page.waitForSelector("#" + id + " h2")
    await page.waitForFunction(slug => {
      const link = document.querySelector("#" + slug + " .ph-direct").getBoundingClientRect()
      return link.top >= 0 && link.bottom <= innerHeight
    }, id)
  }

  // Direct bookmarks must reveal the story itself, even on a fresh load.
  await page.goto(history + "#city-manager")
  if (scripts) await page.waitForSelector("#post-history[data-ready]")
  await page.evaluate(() => document.fonts.ready)
  await checkPosition("city-manager")
  assert.match(await page.innerText("#city-manager h2"), /Robert Broucek.*Legion card/)
  assert.equal(await page.locator(".ph-extra[open]").count(), 1)
  await page.locator(".ph-extra[open] > summary").press("Enter")
  assert.equal(await page.locator(".ph-extra[open]").count(), 0)

  const openContents = async () => {
    const closed = page.locator(".ph-picker:not([open]) > summary")
    if (await closed.count()) await closed.press("Enter")
  }
  await openContents()
  // The register is an undated link. Its title must not wrap inside the four-digit year column.
  const register = page.locator('.ph-picker a[href="/history/last-bugle"]')
  await register.waitFor()
  const lines = await register.evaluate(link => {
    const text = document.createRange()
    text.selectNodeContents(link)
    return text.getClientRects().length
  })
  assert.ok(lines > 0 && lines <= 3, `Register title occupies ${lines} lines at ${width}px`)

  const follow = async id => {
    await openContents()
    await page.locator('[data-section="' + id + '"]').press("Enter")
    await page.waitForURL(history + "#" + id)
    await checkPosition(id)
    if (scripts) await page.waitForSelector('[data-section="' + id + '"][aria-current]', { state: "attached" })
  }
  await follow("wall-escort")
  await page.locator("#wall-escort .ph-direct").click()
  await page.waitForURL(history + "/wall-escort")
  assert.match(await page.innerText("main h1"), /The Wall That Heals/)
  await backToLink("wall-escort")

  await follow("more-stories")
  await page.locator(".ph-extra").filter({ has: page.locator("#gavel") }).locator("> summary").click()
  await page.waitForSelector("#gavel h2")
  if (scripts) {
    await page.locator("#gavel .ph-picture").first().click()
    await page.waitForSelector(".ph-viewer[open]")
    await page.goBack()
    await page.waitForSelector(".ph-viewer", { state: "hidden" })
    assert.ok(await page.locator("#gavel .ph-picture").first().evaluate(link => link === document.activeElement))
    await page.locator("#gavel .ph-direct").click()
    await page.waitForURL(history + "/gavel")
    await backToLink("gavel")
    await page.locator(".ph-search-link").click()
    await page.selectOption("select[name=chapter]", "wall-escort")
    assert.equal(await page.locator("#ph-results [data-record]:visible").count(), 2)
    await page.fill(".ph-query input", "noresultzzzz")
    await page.waitForSelector(".ph-no-results")
    await page.locator(".ph-filters button[type=reset]").click()
    await page.waitForSelector("#source-burns")

    // A wide clipping needs a horizontal scrollbar as soon as the reader zooms.
    // Let ResizeObserver run before checking that the enlargement survived.
    await page.goto(history + "/last-bugle")
    await page.waitForSelector("#post-history[data-ready]")
    await page.getByRole("link", { name: "Ronald A. Gordon", exact: true }).click()
    const viewer = page.locator(".ph-viewer[open]")
    const clipping = viewer.locator(".ph-pan img")
    await clipping.evaluate(image => image.decode())
    const settledWidth = () => clipping.evaluate(async image => {
      await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
      return image.width
    })
    const fitted = await settledWidth()
    await viewer.getByRole("button", { name: "Zoom in" }).click()
    const enlarged = await settledWidth()
    assert.ok(enlarged > fitted, "Expected Zoom in to increase the fitted width of " + fitted + "px, got " + enlarged + "px")
    assert.ok(await viewer.getByRole("button", { name: "Zoom out" }).isEnabled())
    await viewer.getByRole("button", { name: "Fit", exact: true }).click()
    assert.equal(await settledWidth(), fitted)
    await page.keyboard.press("Escape")
    await viewer.waitFor({ state: "hidden" })
  }
  assert.deepEqual(errors, [])
  await page.close()
  console.log(width + "px, scripts " + (scripts ? "on" : "off") + " — timeline navigation and bookmarks passed")
}

async function run() {
  // Keep real scrollbar gutters on platforms that reserve space for them.
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_BIN, ignoreDefaultArgs: ["--hide-scrollbars"]
  })
  try {
    for (const width of [320, 390, 960, 1366]) await check(browser, width, true)
    for (const width of [320, 1366]) await check(browser, width, false)
  } finally {
    await browser.close()
  }
}

run().catch(error => { console.error(error); process.exitCode = 1 })
