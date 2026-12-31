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
  await page.locator(".launch-nav, .quick-nav").getByText("History", { exact: true }).click()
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
  // A slow full-size image must not collapse the numbered links into a
  // single row or move the text below the photograph when it arrives.
  const photo = /\/history\/corps-community-house-(?!small-)[^/]+\.webp$/
  let releasePhoto
  const pending = new Promise(resolve => { releasePhoto = resolve })
  await page.route(photo, async route => {
    await pending
    return route.fallback()
  })
  await page.locator('a[href="/history/explore/see-corps-connie"]').first().click()
  await page.waitForSelector(".work")
  const frame = page.locator(".picture").first()
  const reserved = await frame.evaluate(el => el.getBoundingClientRect().height)
  releasePhoto()
  await frame.locator("img").evaluate(image => image.decode())
  await page.unroute(photo)
  const loaded = await frame.evaluate(el => el.getBoundingClientRect().height)
  assert.ok(reserved > 0 && Math.abs(loaded - reserved) < 1, `Photo shifted from ${reserved} to ${loaded}`)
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
    Object.defineProperty(navigator, "clipboard", { value: { writeText: async value => { window.copied = value } } })
  })
  await page.click(".work [data-share]")
  const shared = await page.evaluate(() => window.shared[0])
  assert.equal(shared.url, "https://wipost165.org/history/explore/see-corps-connie")
  assert.equal(new URL(page.url()).pathname, new URL(shared.url).pathname)
  assert.match(shared.title, /^Connie · /)
  assert.equal(shared.text, shared.title + "\n\n" + await page.innerText(".account p"))
  assert.doesNotMatch(shared.text, /#history|\?q=|https:/)
  await page.evaluate(() => Object.defineProperty(navigator, "share", { value: undefined }))
  await page.click(".work [data-share]")
  await page.waitForSelector("#sharebox[open]")
  const mail = new URL(await page.getAttribute("#sharebox [data-mail]", "href"))
  assert.equal(mail.searchParams.get("subject"), shared.title)
  assert.equal(mail.searchParams.get("body"), await page.innerText(".account p") + "\r\n\r\n" + shared.url)
  await page.click("[data-copy-message]")
  const message = shared.text + "\n\n" + shared.url
  assert.equal(await page.evaluate(() => window.copied), message)
  await page.click("[data-copy-link]")
  assert.equal(await page.evaluate(() => window.copied), shared.url)
  await page.evaluate(() => { navigator.clipboard.writeText = () => Promise.reject(new Error("Denied")) })
  await page.click("[data-copy-message]")
  const field = page.locator("#sharebox textarea")
  await field.waitFor()
  assert.equal(await field.evaluate(el => el.value.slice(el.selectionStart, el.selectionEnd)), message)
  await page.click("[data-copy-link]")
  assert.equal(await field.inputValue(), shared.url)
  await page.goBack()
  await page.waitForSelector("#sharebox[open]", { state: "hidden" })
  await page.click("[data-add=identify]")
  // Wait for the contribution module to attach the zoom handler.
  await page.waitForSelector("#contribution[novalidate]")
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
  await page.goto("about:blank")
  await page.goto(reader + "/see-corps-connie")
  await page.waitForSelector(".work")
  assert.equal(await page.innerText("main h1"), "Connie")
  assert.equal(await page.locator(".picture a.picked").count(), 1)
  await page.getByRole("link", { name: "Back to history" }).click()
  await page.waitForSelector("#look")
  await page.click(".lead")
  await page.waitForURL(reader + "/see-walsh-field")
  await page.goBack()
  await page.waitForSelector("#look")
  await page.goto(reader + "#years-1954-drill")
  const original = page.locator(".compare button").first()
  const source = await original.getAttribute("data-zoom")
  await original.click()
  await page.waitForSelector("#enlarged[open]")
  assert.ok(await page.evaluate(() => {
    const pane = document.querySelector("#enlarged .pan")
    return pane.scrollWidth > pane.clientWidth || pane.scrollHeight > pane.clientHeight
  }))
  await page.evaluate(() => Object.defineProperty(navigator, "share", { value: undefined }))
  await page.click("#enlarged [data-share]")
  await page.waitForSelector("#sharebox[open]")
  const record = new URL(await page.getAttribute("#sharebox [data-mail]", "href"))
  assert.ok(record.searchParams.get("body").endsWith("https://wipost165.org/history/explore/source-" + source))
  await page.goBack()
  await page.waitForSelector("#sharebox[open]", { state: "hidden" })
  assert.ok(await page.isVisible("#enlarged[open]"))
  await page.goBack()
  await page.waitForSelector("#enlarged[open]", { state: "hidden" })
  assert.equal(page.url(), reader + "/years-1954-drill")
  await page.goto(reader + "#history/find?q=nonezzzzzz")
  await page.waitForSelector(".nothing")
  assert.match(await page.innerText("main"), /No matches/)
  // Initials in a newspaper caption may be printed with extra spaces.
  const search = async q => {
    await page.fill("#look", q)
    await page.press("#look", "Enter")
    await page.locator(".results h1").waitFor()
  }
  await search("C.K. Wettengal")
  const person = page.locator(".match").first()
  assert.equal(await person.getAttribute("href"), "/history/explore/see-community-house-wettengal")
  await person.press("Enter")
  await page.waitForSelector(".picture a.picked")
  assert.match(await page.getAttribute(".picture a.picked", "aria-label"), /C\. K\. Wettengal/)
  await page.goBack()
  await person.waitFor()
  assert.ok(await person.evaluate(link => link === document.activeElement))

  // Dean is in one marked position and identified several other people.
  await search("Dean Hirvela")
  await page.selectOption("#type", "person")
  assert.match(await page.locator('.match[href$="/see-corps-dean"] small').first().innerText(), /^In a photo/)
  assert.match(await page.locator('.match[href$="/see-corps-connie"] small').first().innerText(), /^Photo note/)

  // The photograph and the accompanying article are the same newspaper record.
  await search("District officers pleased")
  await page.selectOption("#type", "photo")
  assert.equal(await page.locator('.match[href$="/source-auxiliary-toys"]').count(), 1)
  await search("Roy Sheeter")
  const firemen = page.locator('.match[href$="/source-hamilton-firemen"]')
  for (const type of ["photo", "document", "person", ""]) {
    await page.selectOption("#type", type)
    assert.equal(await firemen.count(), 1)
  }
  await firemen.press("Enter")
  await page.waitForSelector(".work")
  assert.match(await page.innerText(".dateline"), /Newspaper/)
  assert.equal(await page.locator(".pin, [data-add=identify]").count(), 0)
  await page.locator("summary").filter({ hasText: "Search for people" }).press("Enter")
  const name = page.locator(".names a").filter({ hasText: "Roy Sheeter" })
  await name.press("Enter")
  await page.waitForSelector(".results")
  await page.goBack()
  await name.waitFor()
  assert.ok(await name.evaluate(link => link === document.activeElement))
  await page.goBack()
  await firemen.waitFor()
  await search("Glen Messman")
  await page.selectOption("#type", "person")
  assert.match(await page.innerText('.match[href$="/source-welcome-servers"] small'), /^Pictured/)
  // The submitter is credited in this caption. No individual in the group is named.
  await search("Dean Hirvela")
  await page.selectOption("#type", "photo")
  assert.equal(await page.locator('.match[href$="/source-car-show-guard"]').count(), 1)
  await page.selectOption("#type", "person")
  assert.equal(await page.locator('.match[href$="/source-car-show-guard"]').count(), 0)

  // Two words elsewhere in a chapter do not necessarily name one person.
  await search("Ted Taddy")
  const roster = page.locator('.match[href$="/source-guard-roster"]')
  assert.match(await roster.innerText(), /Match in the transcription/)
  assert.match(await page.locator('.match[href="/history/buddy-poppies"]').innerText(), /Words appear separately/)
  await page.selectOption("#type", "document")
  await roster.focus()
  const position = await page.evaluate(() => scrollY)
  await roster.press("Enter")
  await page.locator("[data-show-match]").press("Enter")
  const hit = page.locator(".transcript mark")
  assert.equal(await hit.innerText(), "Ted Taddy")
  assert.ok(await hit.evaluate(el => {
    const box = el.getBoundingClientRect()
    return el === document.activeElement && box.top >= 0 && box.bottom <= innerHeight
  }))
  assert.match(await page.innerText(".transcript"), /Ted Taddy, Army Reserve/)
  await page.goBack()
  await roster.waitFor()
  assert.equal(await page.inputValue("#look"), "Ted Taddy")
  assert.equal(await page.inputValue("#type"), "document")
  assert.ok(await roster.evaluate(link => link === document.activeElement))
  assert.equal(await page.evaluate(() => scrollY), position)
  await page.goto(reader + "/source-guard-roster")
  await page.waitForSelector(".work")
  assert.equal(await page.locator("[data-show-match], .transcript mark").count(), 0)
  assert.ok(!await page.isVisible(".transcript"))

  // A retired feature still has a permanent link in the complete title list.
  await page.goto(reader)
  await page.waitForSelector("#look")
  await page.locator("#all-stories").press("Enter")
  const originalLead = page.locator('.column .opener[href$="/see-wall-2019"]')
  await originalLead.press("Enter")
  await page.waitForSelector(".work")
  assert.equal(page.url(), reader + "/see-wall-2019")
  await page.goBack()
  await originalLead.waitFor()
  assert.ok(await originalLead.evaluate(link => link === document.activeElement))
  await page.goBack()
  await page.waitForSelector("#all-stories")
  assert.equal(await page.evaluate(() => document.activeElement.id), "all-stories")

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
