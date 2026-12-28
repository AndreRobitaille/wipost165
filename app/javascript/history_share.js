// Share the permanent address of the public item, never search terms or a
// private submission. Cancellation of the device sheet means the user is done.
export async function shareHistory({ title, text, url }) {
  const message = [title, text].filter(Boolean).join("\n\n")
  const payload = { title, text: message, url }
  if (navigator.share) {
    try {
      if (!navigator.canShare || navigator.canShare(payload)) {
        await navigator.share(payload)
        return
      }
    } catch (error) {
      if (error.name === "AbortError") return
    }
  }
  const dialog = document.querySelector("#sharebox")
  const field = dialog.querySelector("textarea")
  const status = dialog.querySelector("[role=status]")
  dialog.querySelector("[data-share-label]").textContent = title
  dialog.querySelector("[data-share-snippet]").textContent = text
  dialog.querySelector("[data-mail]").href = "mailto:?subject=" + encodeURIComponent(title) +
    "&body=" + encodeURIComponent([text, url].filter(Boolean).join("\r\n\r\n"))
  dialog.querySelector("[data-close-share]").onclick = () => dialog.close()
  status.textContent = "The message includes the heading, description and link."
  field.parentElement.hidden = true
  async function copy(value, label) {
    field.parentElement.hidden = true
    try {
      await navigator.clipboard.writeText(value)
      status.textContent = label + " copied."
    } catch {
      field.value = value
      field.parentElement.hidden = false
      field.focus()
      field.select()
      status.textContent = "Use your device’s Copy command on the selected text."
    }
  }
  dialog.querySelector("[data-copy-message]").onclick = () => copy(message + "\n\n" + url, "Message")
  dialog.querySelector("[data-copy-link]").onclick = () => copy(url, "Link")
  dialog.showModal()
  return dialog
}
