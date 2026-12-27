// The server renders every chapter and the index. Enhance the same image links
// in the text, captions and search results with an accessible document viewer.
const normalize = text => text.toLowerCase().normalize("NFD")
  .replace(/\p{M}/gu, "").replace(/-\s*\n\s*/g, "").replace(/[.’'"]/g, "")
  .replace(/[^\p{L}\p{N}]+/gu, " ").trim()

// A caption often names people who do not appear in the headline.
function matchedExcerpt(item, terms) {
  const current = item.node.querySelector(".ph-hit")
  current?.remove()
  if (item.node.hidden || !terms.length) return
  const visible = normalize(item.title + " " + item.node.querySelector(".ph-record-date").textContent)
  const source = item.node.querySelector(".ph-description").textContent.replace(/-\s*\n\s*/g, "").replace(/\s+/g, " ").trim()
  const term = terms.find(word => word.length > 1 && !visible.includes(word) && source.toLowerCase().includes(word))
  if (!term) return
  const place = source.toLowerCase().indexOf(term)
  const begin = place <= 44 ? 0 : source.indexOf(" ", place - 44) + 1
  const stop = source.indexOf(" ", place + term.length + 38)
  const mark = document.createElement("mark")
  mark.textContent = source.slice(place, place + term.length)
  const excerpt = document.createElement("span")
  excerpt.className = "ph-hit"
  excerpt.append((begin ? "…" : "") + source.slice(begin, place), mark,
    source.slice(place + term.length, stop < 0 ? undefined : stop) + (stop < 0 ? "" : "…"))
  item.node.querySelector(".ph-select").append(excerpt)
}

class PostHistory extends HTMLElement {
  connectedCallback() {
    this.abort = new AbortController()
    this.dialog = this.querySelector("dialog")
    if (!this.dialog?.showModal) return

    this.items = new Map([...this.querySelectorAll("[data-record]")].map(node => {
      const { record, kind, chapter, width, height } = node.dataset
      const chapterTitle = this.querySelector("#title-" + chapter)?.textContent || ""
      const alt = node.querySelector("img").alt
      return [record, {
        id: record, node, kind, chapter, alt, width: Number(width), height: Number(height),
        index: normalize([node.textContent, kind, chapterTitle, alt].join(" ")),
        title: node.querySelector("strong").textContent,
        url: node.querySelector("[data-open-record]").href
      }]
    }))
    this.all = [...this.items.values()]
    this.filtered = this.all
    this.setupSearch()
    this.setupContents()
    this.setupViewer()
    this.setAttribute("data-ready", "")
    this.showFromAddress()
    this.listen(window, "hashchange", () => this.showFromAddress())
    this.listen(document, "turbo:before-cache", () => {
      this.dialog.close()
      this.removeAttribute("data-ready")
    })
  }

  disconnectedCallback() {
    this.abort?.abort()
    this.observer?.disconnect()
    cancelAnimationFrame(this.frame)
  }

  listen(target, type, handler, options = {}) {
    target.addEventListener(type, handler, { ...options, signal: this.abort.signal })
  }

  setupContents() {
    const picker = this.querySelector(".ph-picker")
    if (!picker) return
    const narrow = window.matchMedia("(max-width: 930px)")
    const layout = () => { picker.open = !narrow.matches }
    layout()
    this.listen(narrow, "change", layout)
    this.listen(document, "click", event => {
      if (narrow.matches && (!picker.contains(event.target) || event.target.closest("a"))) picker.open = false
    })
    this.listen(picker, "keydown", event => {
      if (event.key === "Escape" && picker.open) {
        picker.open = false
        picker.querySelector("summary").focus()
      }
    })

    const links = [...picker.querySelectorAll("[data-section]")]
    const articles = links.map(link => this.querySelector("#" + link.dataset.section))
    const highlight = () => {
      this.frame = null
      const edge = Math.max(95, Math.min(window.innerHeight * 0.25, 180))
      let current = 0
      articles.forEach((article, index) => {
        if (article.getBoundingClientRect().top <= edge) current = index
      })
      if (links[current].hasAttribute("aria-current")) return
      links.forEach(link => link.removeAttribute("aria-current"))
      links[current].setAttribute("aria-current", "location")
    }
    const schedule = () => { this.frame ||= requestAnimationFrame(highlight) }
    this.listen(window, "scroll", schedule, { passive: true })
    this.listen(window, "resize", schedule)
    highlight()
  }

  setupSearch() {
    const form = this.querySelector(".ph-filters")
    if (!form) return
    form.hidden = false
    const apply = () => {
      const fields = new FormData(form)
      const terms = normalize(fields.get("q")).split(" ").filter(Boolean)
      const type = fields.get("kind")
      const chapter = fields.get("chapter")
      this.filtered = this.all.filter(item => {
        const match = (!type || type === item.kind) && (!chapter || item.chapter === chapter)
          && terms.every(term => item.index.includes(term))
        item.node.hidden = !match
        matchedExcerpt(item, terms)
        return match
      })
      const n = this.filtered.length
      const total = this.all.length
      this.querySelector("[data-count]").textContent = n === total ? total + " items" : n + " of " + total + " items"
      this.querySelector(".ph-no-results").hidden = n > 0
    }
    this.listen(form, "input", apply)
    this.listen(form, "change", apply)
    this.listen(form, "submit", event => {
      event.preventDefault()
      apply()
      this.filtered[0]?.node.querySelector("a").focus()
    })
    this.listen(form, "reset", () => requestAnimationFrame(() => {
      apply()
      form.elements.q.focus()
    }))
    apply()
  }

  setupViewer() {
    const dialog = this.dialog
    this.pan = dialog.querySelector(".ph-pan")
    this.photo = this.pan.querySelector("img")
    this.listen(this, "click", event => {
      const anchor = event.target.closest("a[data-open-record]")
      if (!anchor || event.defaultPrevented || event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
      const item = this.items.get(anchor.dataset.openRecord)
      if (!item) return
      event.preventDefault()
      this.returnTo = anchor
      this.returnY = scrollY
      this.order = anchor.closest("[data-record]") ? this.filtered : this.all
      const story = anchor.closest("[data-story]")
      if (story) {
        const records = [...story.querySelectorAll("[data-open-record]")].map(link => link.dataset.openRecord)
        this.order = [...new Set(records)].map(id => this.items.get(id)).filter(Boolean)
      }
      this.choose(item, true)
    })
    this.listen(dialog, "cancel", event => { event.preventDefault(); this.closeReader() })
    this.listen(dialog, "click", event => {
      const action = event.target.closest("[data-act]")?.dataset.act
      if (event.target === dialog || action === "close") this.closeReader()
      if (action === "prev") this.step(-1)
      if (action === "next") this.step(1)
      if (action === "minus") this.zoom(this.factor / 1.5)
      if (action === "plus") this.zoom(this.factor * 1.5)
      if (action === "fit") this.fit()
      if (action === "width") this.fit(true)
    })
    this.listen(dialog, "keydown", event => {
      if (event.ctrlKey || event.metaKey || event.altKey) return
      if (event.key === "+" || event.key === "=") this.zoom(this.factor * 1.5)
      if (event.key === "-") this.zoom(this.factor / 1.5)
      if (event.key === "0") this.fit()
      if (event.target === this.pan && this.factor > 1) return
      if (event.key === "ArrowRight" || event.key === "ArrowLeft") {
        event.preventDefault()
        this.step(event.key === "ArrowRight" ? 1 : -1)
      }
    })

    this.observer = new ResizeObserver(() => {
      if (dialog.open && this.current) this.fit(this.widthMode)
    })
    this.observer.observe(this.pan)
    this.setupPan()
  }

  // Only the first choice creates a browser entry. Paging through the viewer
  // changes the current address, so Back always returns to the reading place.
  choose(item, first) {
    const method = first ? "pushState" : "replaceState"
    const state = { ...history.state, postHistoryViewer: first || Boolean(history.state?.postHistoryViewer) }
    history[method](state, "", "#source-" + item.id)
    this.show(item)
  }

  showFromAddress() {
    const item = location.hash.startsWith("#source-") && this.items.get(location.hash.slice(8))
    if (item) {
      if (!this.dialog.open) this.order = this.filtered.includes(item) ? this.filtered : this.all
      if (!this.dialog.open || this.current !== item) this.show(item)
    } else if (this.dialog.open) {
      this.dialog.close()
      this.returnTo?.focus({ preventScroll: true })
      if (this.returnTo && Number.isFinite(this.returnY)) {
        const y = this.returnY
        requestAnimationFrame(() => { if (!this.dialog.open) window.scrollTo({ top: y, behavior: "instant" }) })
      }
      this.returnTo = null
      this.current = null
    }
  }

  closeReader() {
    if (history.state?.postHistoryViewer) history.back()
    else {
      history.replaceState(history.state, "", location.pathname + location.search)
      this.showFromAddress()
      const home = this.querySelector("[data-explorer-index]") ? this.querySelector("post-explore") : this.querySelector(".ph-collection")
      home?.focus()
    }
  }

  step(delta) {
    const item = this.order[this.order.indexOf(this.current) + delta]
    if (item) this.choose(item, false)
  }

  show(item) {
    this.current = item
    const dialog = this.dialog
    const index = this.order.indexOf(item)
    dialog.querySelector("[data-position]").textContent = (index + 1) + " of " + this.order.length
    dialog.querySelector("[data-act=prev]").disabled = index === 0
    dialog.querySelector("[data-act=next]").disabled = index === this.order.length - 1
    dialog.querySelector("#ph-record-title").textContent = item.title
    dialog.querySelector(".ph-info-date").textContent = item.node.querySelector(".ph-record-date").textContent
    dialog.querySelector("[data-description]").replaceChildren(item.node.querySelector(".ph-description").cloneNode(true))
    dialog.querySelector(".ph-full").href = item.url
    this.photo.alt = item.alt
    this.photo.src = item.url
    if (!dialog.open) dialog.showModal()
    dialog.querySelector(".ph-info").scrollTop = 0
    this.fit()
  }

  fit(width = false) {
    this.widthMode = width
    const { width: w, height: h } = this.current
    const available = Math.max(1, this.pan.clientWidth - 24)
    this.base = Math.min(available / w, Math.max(1, this.pan.clientHeight - 24) / h, 1.5)
    this.maximum = Math.max(5, 2 / this.base, available / (w * this.base))
    this.resize(width ? available / (w * this.base) : 1)
    this.pan.scrollTo(0, 0)
  }

  resize(factor) {
    this.factor = Math.max(1, Math.min(this.maximum, factor))
    this.photo.width = Math.round(this.current.width * this.base * this.factor)
    this.photo.height = Math.round(this.current.height * this.base * this.factor)
    this.dialog.querySelector("[data-act=minus]").disabled = this.factor <= 1
    this.dialog.querySelector("[data-act=plus]").disabled = this.factor >= this.maximum
    this.pan.toggleAttribute("data-zoomed", this.factor > 1)
  }

  zoom(factor, x, y) {
    this.widthMode = false
    const bounds = this.pan.getBoundingClientRect()
    const before = this.photo.getBoundingClientRect()
    x ??= bounds.left + bounds.width / 2
    y ??= bounds.top + bounds.height / 2
    const rx = (x - before.left) / before.width
    const ry = (y - before.top) / before.height
    this.resize(factor)
    const after = this.photo.getBoundingClientRect()
    this.pan.scrollBy(after.left + rx * after.width - x, after.top + ry * after.height - y)
  }

  setupPan() {
    // Touch continues to use native scrolling and the browser's pinch zoom.
    let drag
    this.listen(this.pan, "pointerdown", event => {
      if (event.pointerType !== "mouse" || event.button !== 0 || event.target !== this.photo) return
      this.pan.setPointerCapture(event.pointerId)
      drag = { x: event.clientX, y: event.clientY, left: this.pan.scrollLeft, top: this.pan.scrollTop }
    })
    this.listen(this.pan, "pointermove", event => {
      if (!drag) return
      const x = drag.x - event.clientX
      const y = drag.y - event.clientY
      if (Math.hypot(x, y) > 4) this.pan.setAttribute("data-dragging", "")
      this.pan.scrollTo(drag.left + x, drag.top + y)
    })
    this.listen(this.pan, "pointerup", event => {
      if (drag && !this.pan.hasAttribute("data-dragging")) {
        if (this.factor > 1) this.fit()
        else this.zoom(Math.max(2, 1 / this.base), event.clientX, event.clientY)
      }
    })
    this.listen(this.pan, "lostpointercapture", () => {
      this.pan.removeAttribute("data-dragging")
      drag = null
    })
  }
}

if (!customElements.get("post-history")) customElements.define("post-history", PostHistory)

/* Explore Post 165 history */
// The same anchors work in the full reading copy, in a shared link and with Back.
// Each photograph remains in place while its individual identifications change.
class PostExplore extends HTMLElement {
  connectedCallback() {
    this.abort = new AbortController()
    this.motion = matchMedia("(prefers-reduced-motion: reduce)")
    this.entrance = this.querySelector(".px-overview")
    this.stage = this.querySelector(".px-stories")
    this.directory = this.querySelector(".px-directory")
    this.articles = [...this.querySelectorAll("[data-story]")]
    this.targets = new Map([...this.querySelectorAll("[data-stop], [data-person]")].map(node => ["#" + node.id, node]))
    this.visited = new Set()
    this.setupMap()
    this.setupIndex()
    this.querySelectorAll(".px-mount nav").forEach(nav => {
      nav.hidden = false
      nav.querySelectorAll("a").forEach(pin => {
        pin.style.setProperty("--pin-x", pin.dataset.x + "%")
        pin.style.setProperty("--pin-y", pin.dataset.y + "%")
      })
    })
    this.querySelectorAll(".px-chooser, .px-pick").forEach(node => { node.hidden = false })
    this.listen(this, "change", event => {
      if (event.target.matches(".px-chooser select")) this.go("#see-" + event.target.value, true)
    })
    this.listen(this, "click", event => {
      const link = event.target.closest("a[href^='#see-']")
      if (!link || event.defaultPrevented || event.button !== 0 || this.modified(event)) return
      event.preventDefault()
      if (link.hash === "#see-stories" || link.hash === "#see-start") this.clearQuery()
      this.go(link.hash, Boolean(link.closest(".px-chooser, .px-mount, .px-sheet")))
    })
    this.listen(this, "keydown", event => {
      if (this.modified(event) || event.target.closest("input, select, button, summary")) return
      if (!this.map.hidden && ["ArrowRight", "ArrowLeft"].includes(event.key)) {
        event.preventDefault()
        this.go(this.map.querySelector(event.key === "ArrowRight" ? "[data-place-next]" : "[data-place-prev]").hash)
        return
      }
      if (!this.page) return
      if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
        const delta = event.key === "ArrowLeft" ? -1 : 1
        const link = this.page.querySelector(delta < 0 ? "[data-person-prev]" : "[data-person-next]")
        const next = delta < 0 ? this.page.previousElementSibling : this.page.nextElementSibling
        if (!link && !next) return
        event.preventDefault()
        this.go(link ? link.hash : "#" + next.id)
      }
    })
    this.listen(window, "hashchange", () => {
      if (location.hash.startsWith("#source-")) return
      if (this.hash !== location.hash) {
        const restore = (this.page || !this.map.hidden) && ["", "#see-start", "#see-stories"].includes(location.hash)
        this.showStop(location.hash)
        if (restore && Number.isFinite(this.overviewY)) {
          cancelAnimationFrame(this.frame)
          this.frame = requestAnimationFrame(() => window.scrollTo({ top: this.overviewY, behavior: "instant" }))
        }
      }
    })
    this.setAttribute("data-ready", "")
    this.showStop(location.hash, false, true)
  }

  disconnectedCallback() {
    this.abort?.abort()
    cancelAnimationFrame(this.frame)
  }

  listen(node, type, fn) {
    node.addEventListener(type, fn, { signal: this.abort.signal })
  }

  modified(event) {
    return event.ctrlKey || event.metaKey || event.shiftKey || event.altKey
  }

  go(hash, keepControl = false) {
    if (!this.entrance.hidden && (this.targets.has(hash) || this.places.has(hash))) this.overviewY = scrollY
    if (location.hash !== hash) history.pushState({ ...history.state, postHistoryViewer: false }, "", hash)
    this.showStop(hash, keepControl)
  }

  showStop(hash, keepControl = false, initial = false) {
    cancelAnimationFrame(this.frame)
    const target = this.targets.get(hash)
    const page = target?.closest("[data-stop]")
    const story = page?.closest("[data-story]")
    const person = target?.matches("[data-person]") ? target : null
    const samePhoto = this.page === page && Boolean(page)
    const turning = this.page && story?.matches(".px-turn") && this.page.closest("[data-story]") === story &&
      [page, this.page].every(node => ["postcard", "postcard-address"].includes(node.dataset.stop))

    this.hash = hash
    this.page = page
    this.parentElement.toggleAttribute("data-exploring", hash.startsWith("#see-"))
    this.stage.hidden = !story
    this.entrance.hidden = Boolean(story)
    this.articles.forEach(article => { article.hidden = article !== story })
    const place = this.places.get(hash)
    if (place) {
      this.entrance.hidden = true
      this.showMap(place, keepControl, initial)
      return
    }
    this.map.hidden = true
    this.mapEntry.removeAttribute("aria-current")
    if (story) {
      const nearby = this.placeNames.find(node => node.querySelector('a[href="' + hash + '"]')) ||
        this.placeNames.find(node => node.querySelector('a[href="#see-' + story.dataset.story + '"]'))
      this.mapEntry.setAttribute("href", nearby ? "#" + nearby.id : "#see-map")
    } else this.mapEntry.setAttribute("href", "#see-map")
    if (!story) {
      if (!hash.startsWith("#see-")) return
      const home = hash === "#see-stories" ? this.directory : this
      home.focus({ preventScroll: true })
      this.frame = requestAnimationFrame(() => home.scrollIntoView({ block: "start" }))
      return
    }
    this.visited.add(story.dataset.story)
    story.querySelectorAll("[data-stop]").forEach(frame => { frame.hidden = frame !== page })
    story.querySelectorAll(".px-strip nav a, .px-faces a, .px-mount a").forEach(a => {
      if (a.hash === hash) a.setAttribute("aria-current", "step")
      else a.removeAttribute("aria-current")
    })
    if (page.querySelector(".px-chooser")) this.identify(page, person)
    if (!samePhoto) page.querySelector(".px-notes").open = false
    const heading = person?.querySelector("h3") || page.querySelector("h2")
    if (!keepControl || !samePhoto) heading.focus({ preventScroll: true })

    if (!initial && !this.motion.matches) {
      const content = person || page.querySelector(".px-story-content")
      content.animate([{ opacity: .15, transform: "translateY(6px)" }, { opacity: 1, transform: "none" }],
        { duration: 245, easing: "ease-out" })
      if (!samePhoto) {
        const photo = page.querySelector(".px-print img")
        const from = turning ? "perspective(900px) rotateY(-84deg)" : "scale(.99)"
        photo.animate([{ opacity: .35, transform: from }, { opacity: 1, transform: "none" }],
          { duration: turning ? 470 : 290, easing: "ease-out" })
      }
    }
    this.frame = requestAnimationFrame(() => {
      if (!samePhoto || page.getBoundingClientRect().top < -50) {
        const header = this.querySelector(".px-heading")
        const top = header.offsetHeight + story.querySelector(".px-strip").offsetHeight
        const start = window.innerHeight - top > 530 ? this : story
        start.scrollIntoView({ block: "start", behavior: "instant" })
      }
    })
  }

  identify(page, person) {
    const people = [...page.querySelectorAll("[data-person]")]
    // A selected name replaces the story h2. Without scripting the names
    // remain subsections of that story.
    people.forEach(node => {
      node.hidden = node !== person
      if (node === person) node.querySelector("h3").setAttribute("aria-level", "2")
    })
    page.querySelector(".px-story-content").hidden = Boolean(person)
    const index = people.indexOf(person)
    const chooser = page.querySelector(".px-chooser")
    chooser.querySelector("select").value = person?.dataset.person || page.dataset.stop
    chooser.querySelector("[data-person-prev]").setAttribute("href", "#" + (index < 1 ? people.at(-1) : people[index - 1]).id)
    chooser.querySelector("[data-person-next]").setAttribute("href", "#" + people[(index + 1) % people.length].id)
  }

  setupMap() {
    this.map = this.querySelector(".px-atlas")
    this.mapNav = this.map.querySelector(".px-sheet nav")
    this.placeNames = [...this.map.querySelectorAll("[data-place]")]
    this.mapNav.querySelectorAll("a").forEach(a => {
      a.style.setProperty("--map-x", 100 * Number(a.dataset.x) / 1300 + "%")
      a.style.setProperty("--map-y", 100 * Number(a.dataset.y) / 1160 + "%")
    })
    this.mapNav.hidden = false
    this.map.querySelector(".px-map-picker").hidden = false
    this.mapEntry = this.querySelector("[data-map-entry]")
    this.places = new Map(this.placeNames.map(place => ["#" + place.id, place]))
    this.places.set("#see-map", this.places.get("#see-map-park"))
  }

  showMap(place, keepControl, initial) {
    const sameMap = !this.map.hidden
    const index = this.placeNames.indexOf(place)
    const count = this.placeNames.length
    const go = offset => "#" + this.placeNames[(index + offset + count) % count].id
    this.map.hidden = false
    this.mapEntry.setAttribute("aria-current", "page")
    this.placeNames.forEach(node => { node.hidden = node !== place })
    this.mapNav.querySelectorAll("a").forEach(a => {
      if (a.dataset.mapped === place.dataset.place) a.setAttribute("aria-current", "location")
      else a.removeAttribute("aria-current")
    })
    this.map.querySelectorAll("[data-guide]").forEach(g => {
      g.toggleAttribute("data-selected", g.dataset.guide === place.dataset.place)
    })
    this.map.querySelector("select").value = "map-" + place.dataset.place
    this.map.querySelector("[data-place-prev]").setAttribute("href", go(-1))
    this.map.querySelector("[data-place-next]").setAttribute("href", go(1))
    if (!keepControl) place.querySelector("h3").focus({ preventScroll: true })
    if (!initial && !this.motion.matches) {
      place.animate([{ opacity: .25, transform: "translateY(5px)" }, { opacity: 1, transform: "none" }],
        { duration: 220, easing: "ease-out" })
    }
    if (initial || !sameMap || !keepControl) {
      this.frame = requestAnimationFrame(() => {
        const start = window.innerWidth <= 720 ? this.map : this
        start.scrollIntoView({ block: "start", behavior: "instant" })
      })
    }
  }

  // Match individual people and pages first, so a surname goes to the right face.
  setupIndex() {
    const form = this.directory.querySelector("form")
    const input = form.querySelector("input")
    const clear = form.querySelector("button")
    const status = this.directory.querySelector(".px-status")
    const draw = this.directory.querySelector("[data-draw]")
    const thumbnails = new Map([...this.parentElement.querySelectorAll("[data-record]")].map(row =>
      [row.dataset.record, row.querySelector("img").getAttribute("src")]))
    const index = [...this.directory.querySelectorAll("[data-index]")].map(link => {
      const image = link.querySelector("img")
      const story = this.targets.get(link.hash).closest("[data-story]")
      const title = link.querySelector("strong").textContent
      const caption = link.querySelector("div span")
      const stops = [...story.querySelectorAll("[data-person]"), ...story.querySelectorAll("[data-stop]")]
      return { link, image, cover: image.getAttribute("src"), caption, date: caption.textContent, title, stops: stops.map(node => {
        const content = node.querySelector(".px-story-content") || node
        const heading = content.querySelector("h2, h3").textContent
        const time = content.querySelector(".px-kicker").textContent
        const body = content.querySelector(".px-body").textContent
        const caption = node.querySelector(".px-comparison")?.textContent || ""
        const frame = node.closest("[data-stop]")
        const pictures = [...frame.querySelectorAll(".px-print figcaption [data-open-record]")]
        const names = pictures.map(pic => [normalize(pic.textContent), thumbnails.get(pic.dataset.openRecord)])
        const thumb = names[0]?.[1]
        return { hash: "#" + node.id, heading, names, thumb, name: normalize(heading), index: normalize([title, time, heading, body, caption].join(" ")) }
      }) }
    })
    const filter = () => {
      const terms = normalize(input.value).split(" ").filter(Boolean)
      const match = text => terms.every(word => text.includes(word))
      let count = 0
      index.forEach(item => {
        const hit = terms.length && (item.stops.find(stop => match(stop.name)) || item.stops.find(stop => match(stop.index)))
        const row = item.link.closest("li")
        row.hidden = terms.length > 0 && !hit
        if (!row.hidden) count++
        item.link.setAttribute("href", hit ? hit.hash : "#see-" + item.link.dataset.index)
        const subject = hit && hit.names.length > 1 && hit.names.find(([name]) => match(name))
        const preview = (subject && subject[1]) || (hit && hit.thumb) || item.cover
        if (item.image.getAttribute("src") !== preview) item.image.setAttribute("src", preview)
        item.caption.textContent = hit && item.title !== hit.heading ? hit.heading : item.date
      })
      this.directory.querySelectorAll(".px-topic").forEach(group => {
        group.hidden = !group.querySelector("li:not([hidden])")
      })
      clear.hidden = !input.value
      status.textContent = !terms.length ? "" : count ? count + (count === 1 ? " story" : " stories") :
        "No matches. Try a surname, a street or a unit. You can also search the photographs and documents below."
    }
    this.listen(input, "input", filter)
    this.clearQuery = () => {
      if (!input.value) return
      input.value = ""
      filter()
    }
    this.listen(form, "reset", event => {
      event.preventDefault()
      this.clearQuery()
      input.focus()
    })
    this.listen(form, "submit", event => {
      event.preventDefault()
      const result = this.directory.querySelector("li:not([hidden]) [data-index]")
      if (result) this.go(result.hash)
    })
    this.listen(draw, "click", () => {
      if (this.visited.size === index.length) this.visited.clear()
      const choices = index.filter(item => !this.visited.has(item.link.dataset.index))
      this.go("#see-" + choices[Math.floor(Math.random() * choices.length)].link.dataset.index)
    })
    form.hidden = false
    draw.hidden = false
    filter()
  }
}

if (!customElements.get("post-explore")) customElements.define("post-explore", PostExplore)
