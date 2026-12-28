// Keep selected files in the current page while the Post checks the request.
// A retry reuses its original ID even if the first response was lost.
const root = document.querySelector("#history-contribution")
const form = document.querySelector("#contribution")
const byId = id => document.getElementById(id)
const kind = byId("hc-kind")
let dirty = false, sending = false

function error(key, message) {
  const field = byId("f-" + key)
  if (field) field.setAttribute("aria-invalid", "true")
  if (field?.type === "file") {
    const remove = field.closest("details").querySelector("[data-remove]")
    remove.setAttribute("aria-invalid", "true")
    remove.setAttribute("aria-describedby", "error-" + key)
  }
  const target = byId("error-" + key)
  if (target) target.textContent = message
}

function focusProblem(message) {
  const problems = byId("hc-problems")
  problems.textContent = message
  let first = form.querySelector('[aria-invalid="true"]:not([hidden]):not(:disabled)')
  if (!first && byId("error-files").textContent) first = form.querySelector("#hc-picker input")
  const focus = first || problems
  focus.focus({ preventScroll: true })
  focus.scrollIntoView({ block: "center" })
}

function clearProblems() {
  form.querySelectorAll("[aria-invalid]").forEach(el => el.removeAttribute("aria-invalid"))
  form.querySelectorAll(".hc-error").forEach(el => el.textContent = "")
}

function updateSource() {
  const field = byId("f-basis")
  const source = field.selectedOptions[0]
  byId("hint-evidence").textContent = source?.dataset.hint || "Give a firsthand memory, a family account or a record we can check."
  byId("hc-file-title").textContent = kind.value === "photos" || field.value === "scan" ?
    "Photos or documents" : "Supporting files (optional)"
}

function setupTypes() {
  const lookup = byId("hc-lookup")
  if (!lookup) return
  const target = byId("f-item")
  const options = Array.from(target.options).slice(1)
  const original = byId("hc-original")
  function showItem() {
    const option = target.selectedOptions[0]
    original.hidden = !target.value
    if (target.value) original.href = option.dataset.path
  }
  function filter() {
    const previous = target.value
    const words = lookup.value.trim().toLowerCase().split(/\s+/)
    const found = options.filter(opt =>
      (kind.value !== "identify" || opt.dataset.photo === "true") &&
        words.every(word => opt.text.toLowerCase().includes(word)))
    const prompt = found.length ? "Choose from " + found.length + " items" : "No matches. Try fewer words."
    target.replaceChildren(new Option(prompt, ""), ...found)
    if (found.some(opt => opt.value === previous)) target.value = previous
    showItem()
  }
  byId("hc-search").hidden = false
  lookup.addEventListener("input", filter)
  lookup.addEventListener("keydown", event => {
    if (event.key === "Enter" && !event.isComposing) {
      event.preventDefault()
      target.focus()
    }
  })
  target.addEventListener("change", showItem)
  const links = form.querySelectorAll("[data-kind]")
  links.forEach(link => link.addEventListener("click", event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
    event.preventDefault()
    kind.value = link.dataset.kind
    history.replaceState(history.state, "", link.href)
    for (const l of links) l === link ? l.setAttribute("aria-current", "true") : l.removeAttribute("aria-current")
    form.querySelectorAll("[data-kinds]").forEach(el => {
      el.hidden = !el.dataset.kinds.split(" ").includes(kind.value)
      if (el.tagName === "FIELDSET") el.disabled = el.hidden
    })
    clearProblems()
    filter()
    updateSource()
  }))
  filter()
}

const slots = new Map()
function setupUploads() {
  const picker = byId("hc-picker")
  const input = picker.querySelector("input")
  const cards = Array.from(form.querySelectorAll(".hc-attachment"))
  function update() {
    picker.querySelector("label span").textContent = slots.size ? "Add more files" : "Choose files"
    picker.querySelector("label").hidden = slots.size === cards.length
    byId("hc-file-count").textContent = slots.size === 1 ? "1 file selected" : slots.size + " files selected"
    byId("error-files").textContent = ""
  }
  function setCard(card, file) {
    const n = card.dataset.slot
    const old = slots.get(n)
    if (old?.url) URL.revokeObjectURL(old.url)
    card.querySelector("img")?.remove()
    card.hidden = !file
    card.querySelectorAll("input,select,textarea").forEach(el => {
      el.disabled = !file || el.type === "file"
      if (!file) el.value = ""
      if (el.type === "file") el.hidden = true
      else el.required = !!file
    })
    if (!file) {
      slots.delete(n)
      card.querySelectorAll(".hc-error").forEach(el => el.textContent = "")
      card.querySelectorAll("[aria-invalid]").forEach(el => el.removeAttribute("aria-invalid"))
      return
    }
    card.open = true
    card.querySelector("summary").hidden = true
    card.querySelector("strong").textContent = file.name
    const remove = card.querySelector("[data-remove]")
    remove.hidden = false
    remove.setAttribute("aria-label", "Remove " + file.name)
    let url
    if (file.type.startsWith("image/")) {
      url = URL.createObjectURL(file)
      const preview = new Image()
      preview.src = url
      preview.alt = "Selected file preview"
      card.querySelector(".hc-file-heading").after(preview)
    }
    slots.set(n, { file, url })
  }

  for (const card of cards) {
    setCard(card, null)
    card.querySelector("[data-remove]").addEventListener("click", () => {
      setCard(card, null)
      update()
      input.focus()
    })
  }
  picker.hidden = false
  input.addEventListener("change", () => {
    const warnings = []
    if (input.files.length) dirty = true
    let size = Array.from(slots.values()).reduce((sum, row) => sum + row.file.size, 0)
    for (const file of input.files) {
      const card = cards.find(el => el.hidden)
      if (!card) {
        warnings.push("You can include up to five files.")
        break
      }
      if (!input.accept.split(",").includes(file.type) || !file.size || file.size > 15 * 1024 * 1024) {
        warnings.push(file.name + " wasn’t added. Choose a JPEG, PNG, WebP or PDF up to 15 MB.")
        continue
      }
      if (size + file.size > 30 * 1024 * 1024) {
        warnings.push(file.name + " wasn’t added. Keep the total under 30 MB.")
        continue
      }
      size += file.size
      setCard(card, file)
    }
    input.value = ""
    update()
    byId("error-files").textContent = warnings.join(" ")
  })
}

function showReceipt(reference) {
  dirty = false
  for (const { url } of slots.values()) if (url) URL.revokeObjectURL(url)
  slots.clear()
  form.reset()
  const receipt = byId("hc-confirmation").content.cloneNode(true)
  receipt.querySelector("[data-reference]").textContent = reference
  root.replaceChildren(receipt)
  document.title = "Contribution received – Post 165"
  root.querySelector(".hc-receipt").focus()
  window.scrollTo(0, 0)
}

async function submit(event) {
  event.preventDefault()
  if (sending) return
  clearProblems()
  for (const el of form.elements) {
    if (!el.willValidate || !el.id.startsWith("f-")) continue
    const key = el.id.slice(2)
    if (!el.validity.valid || (el.required && !el.value.trim())) {
      error(key, el.type === "checkbox" ? "Please confirm this before sending." :
        el.type === "email" ? "Please enter your email address." : "Please answer this question.")
    }
  }
  if (!slots.size && (kind.value === "photos" || byId("f-basis").value === "scan"))
    error("files", "Choose at least one photo or document.")
  if (form.querySelector('[aria-invalid="true"]') || byId("error-files").textContent)
    return focusProblem("Please check the marked answers.")

  const payload = new FormData(form)
  for (const [n, { file }] of slots) payload.set("contribution[attachments][" + n + "][file]", file)
  sending = true
  form.inert = true
  const status = byId("hc-status")
  status.textContent = "Sending to Post 165…"
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), 90000)
  try {
    const response = await fetch(form.action, {
      method: "POST", body: payload, headers: { Accept: "application/json" },
      redirect: "error", credentials: "same-origin", signal: controller.signal
    })
    form.inert = false
    if (response.status === 413) return focusProblem("Choose files totaling 30 MB or less.")
    const result = await response.json()
    if (response.ok && /^H-[0-9A-F]{12}$/.test(result.reference)) {
      showReceipt(result.reference)
    } else {
      for (const [key, messages] of Object.entries(result.errors || {})) error(key, messages[0])
      focusProblem(result.message || "Check your answers and try again.")
    }
  } catch {
    form.inert = false
    focusProblem("We couldn’t confirm delivery. Check for a receipt or try again here with the same answers and files.")
  } finally {
    clearTimeout(timeout)
    sending = false
    form.inert = false
    status.textContent = ""
  }
}

function setupNavigation() {
  function leave(link) {
    dirty = false
    if (link.hasAttribute("data-history-return") && document.referrer && history.length > 1) {
      const from = new URL(document.referrer)
      if (from.origin === location.origin && /^\/history(?:\/|$)/.test(from.pathname)) return history.back()
    }
    location.assign(link.href)
  }
  const dialog = byId("hc-discard")
  document.addEventListener("click", event => {
    const link = event.target.closest("a[href]")
    if (!link || link.target === "_blank" || link.hash.startsWith("#") && link.pathname === location.pathname ||
        event.defaultPrevented || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
    if (!dirty && !link.hasAttribute("data-history-return")) return
    event.preventDefault()
    if (!dirty) return leave(link)
    dialog.querySelector("[data-keep]").onclick = () => dialog.close()
    dialog.querySelector("[data-discard]").onclick = () => leave(link)
    dialog.showModal()
  })
  window.addEventListener("beforeunload", event => {
    if (!dirty) return
    event.preventDefault()
    event.returnValue = true
  })
  const zoom = byId("hc-zoom")
  form.querySelector("[data-zoom]")?.addEventListener("click", event => {
    if (!zoom.showModal || event.metaKey || event.ctrlKey) return
    event.preventDefault()
    const picture = new Image()
    picture.src = event.currentTarget.href
    picture.alt = event.currentTarget.querySelector("img").alt
    zoom.querySelector("div").replaceChildren(picture)
    zoom.querySelector("button").onclick = () => zoom.close()
    zoom.showModal()
    // Browser Back should close the photo without losing an unfinished form.
    history.pushState({ photo: true }, "")
    const closePhoto = () => {
      window.removeEventListener("popstate", back)
      if (history.state?.photo) history.back()
    }
    const back = () => {
      zoom.removeEventListener("close", closePhoto)
      zoom.close()
    }
    zoom.addEventListener("close", closePhoto, { once: true })
    window.addEventListener("popstate", back, { once: true })
  })
}

if (form) {
  setupTypes()
  setupUploads()
  setupNavigation()
  updateSource()
  byId("f-basis").addEventListener("change", updateSource)
  form.addEventListener("input", event => {
    dirty = true
    const el = event.target
    if (el.hasAttribute("aria-invalid")) {
      el.removeAttribute("aria-invalid")
      byId("error-" + el.id.slice(2)).textContent = ""
    }
  })
  form.noValidate = true
  form.addEventListener("submit", submit)
}
