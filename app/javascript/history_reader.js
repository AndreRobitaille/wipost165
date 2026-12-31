// Keep opening History cheap. The first three stories are already on the page.
// Request another three only when the bottom of the last card is visible.
const root = document.querySelector("#history-reader")
const home = (root.querySelector("template")?.content || root).querySelector("#history-home")
const list = home.querySelector("#history-list")
const search = home.querySelector("form")
const skip = home.querySelector(".skip-list")
const fallback = home.querySelector("#all-stories")
const status = root.querySelector("#status")
const firstVisit = new AbortController()
const options = { signal: firstVisit.signal }
const total = Number(list.dataset.total)
let nextPage = 2
let lastY = scrollY
let paused = false
let loading = false
let opening = false

function enhance(container) {
  for (const link of container.querySelectorAll("a[data-path]")) {
    link.href = link.dataset.path.startsWith("story/")
      ? root.dataset.explore + "/" + link.dataset.path.replace(/^story\//, "see-")
      : "#history/" + link.dataset.path
  }
}

async function loadBatch() {
  if (loading || list.childElementCount >= total) return false
  loading = true
  list.setAttribute("aria-busy", "true")
  try {
    const url = list.dataset.next.replace(/\/\d+$/, "/" + nextPage)
    const response = await fetch(url, { redirect: "error" })
    if (!response.ok) throw new Error()
    const template = document.createElement("template")
    template.innerHTML = await response.text()
    const cards = Array.from(template.content.children)
    if (!cards.length || cards.some(card => !card.matches("a.portrait[data-path]"))) throw new Error()
    enhance(template.content)
    list.append(template.content)
    nextPage++
    skip.hidden = list.childElementCount >= total
    if (home.isConnected) status.textContent = "Showing " + list.childElementCount + " of " + total + " stories."
    return true
  } catch {
    fallback.removeAttribute("data-path")
    fallback.href = root.dataset.index + "#see-stories"
    if (home.isConnected) status.textContent = "More stories couldn’t load. You can still browse the full index."
    return false
  } finally {
    loading = false
    list.removeAttribute("aria-busy")
  }
}

async function checkEnd() {
  if (!home.isConnected || loading || skip.hidden || opening) return
  if (scrollY < lastY) paused = false
  const down = scrollY > lastY
  lastY = scrollY
  const fits = document.documentElement.scrollHeight <= innerHeight
  if (paused || (!fits && !down) || list.getBoundingClientRect().bottom > innerHeight + 1) return
  if (await loadBatch() && fits) requestAnimationFrame(checkEnd)
}

function skipToFooter() {
  const footer = document.querySelector(".launch-footer, .footer")
  footer.tabIndex = -1
  footer.focus()
  footer.scrollIntoView()
}

skip.addEventListener("click", () => {
  paused = true
  skipToFooter()
})
window.addEventListener("scroll", checkEnd, { passive: true })
window.addEventListener("resize", checkEnd)

function saveHome() {
  if (!home.isConnected) return
  const focus = Array.from(home.querySelectorAll("a,button,input")).indexOf(document.activeElement)
  history.replaceState({ ...history.state, homeFocus: focus, y: scrollY, shown: list.childElementCount }, "")
}

async function showHome(state, initial) {
  const main = root.querySelector("#main")
  main.replaceChildren(home)
  // A hard return from a contribution can rebuild the page at an item first.
  // Fetch any missing batches before restoring the original card and position.
  while (home.isConnected && list.childElementCount < state?.shown) {
    if (!await loadBatch()) break
  }
  if (!home.isConnected) return
  const point = state && home.querySelectorAll("a,button,input")[state.homeFocus]
  if (!initial || point) (point || main).focus({ preventScroll: true })
  scrollTo(0, state?.y || 0)
  lastY = scrollY
  paused = false
  requestAnimationFrame(checkEnd)
}

// Load the searchable text and item viewer on the first visit to an item or
// search. Keep the existing cards when returning, even from a long list.
async function openCollection(target) {
  if (opening) return
  opening = true
  root.setAttribute("aria-busy", "true")
  const loadingNote = root.querySelector("#reader-note")
  loadingNote.firstElementChild.textContent = "Opening history…"
  loadingNote.querySelector("a").hidden = true
  const notice = setTimeout(() => { loadingNote.hidden = false }, 350)
  try {
    const [module, response] = await Promise.all([
      import("history_collection"),
      fetch(root.dataset.catalog, { redirect: "error" })
    ])
    if (!response.ok) throw new Error()
    const catalog = await response.json()
    if (target) {
      saveHome()
      history.pushState({ parent: "#history" }, "", target)
    }
    module.mount(catalog, { root, showHome, saveHome, skipToFooter, initial: !target })
    firstVisit.abort()
    loadingNote.hidden = true
  } catch {
    loadingNote.hidden = false
    loadingNote.firstElementChild.textContent = "We couldn’t open the reader. Try again or use the full index."
    const link = loadingNote.querySelector("a")
    const bookmark = target?.startsWith(root.dataset.explore + "/") ? "#" + target.split("/").pop() :
      target || location.hash || "#" + root.dataset.item
    link.href = root.dataset.index + (bookmark === "#history/stories" ? "#see-stories" :
      /^#(see-|years|source-)/.test(bookmark) ? bookmark : "")
    link.hidden = false
    loadingNote.focus()
  } finally {
    clearTimeout(notice)
    root.removeAttribute("aria-busy")
    opening = false
  }
}

home.addEventListener("click", (event) => {
  const link = event.target.closest("a[data-path]")
  if (!link || event.ctrlKey || event.metaKey || event.altKey || event.shiftKey || event.button) return
  event.preventDefault()
  openCollection(link.getAttribute("href"))
}, options)
search.addEventListener("submit", (event) => {
  event.preventDefault()
  const field = search.querySelector("input")
  const q = field.value.trim()
  if (!q) {
    field.setCustomValidity("Enter a name, place, event or year.")
    return field.reportValidity()
  }
  openCollection("#history/find?" + new URLSearchParams({ q }))
}, options)
search.addEventListener("input", event => event.target.setCustomValidity(""), options)
window.addEventListener("pagehide", saveHome, options)
window.addEventListener("popstate", () => {
  if (hasItem()) openCollection()
}, options)

function hasItem() {
  return root.dataset.item || (location.hash && !["#history", "#main-content", "#table-content", "#see-start"].includes(location.hash))
}

// Skip past the site navigation without discarding the current item's fragment.
document.querySelector("a.skip")?.addEventListener("click", event => {
  event.preventDefault()
  const main = document.querySelector("#main-content, #table-content")
  main.focus()
  main.scrollIntoView()
})

function start() {
  enhance(home)
  search.hidden = false
  skip.hidden = list.childElementCount >= total
  history.scrollRestoration = "manual"
  if (hasItem()) return openCollection()
  showHome(history.state, true)
}

start()
