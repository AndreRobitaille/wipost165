// Share the permanent address of the public item, never search terms or a
// private submission. Cancellation of the device sheet means the user is done.
export async function shareHistory(title, url) {
  const payload = { title, text: title, url }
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
  const field = dialog.querySelector("#link-copy")
  const status = dialog.querySelector("[role=status]")
  dialog.querySelector("[data-share-label]").textContent = title
  dialog.querySelector("[data-mail]").href = "mailto:?subject=" + encodeURIComponent(title) +
    "&body=" + encodeURIComponent(title + "\n\n" + url)
  dialog.querySelector("[data-close-share]").onclick = () => dialog.close()
  status.textContent = "Start an email with the link included, or copy it to paste into a message."
  field.parentElement.hidden = true
  field.value = url
  dialog.querySelector("[data-copy]").onclick = async () => {
    try {
      await navigator.clipboard.writeText(url)
      status.textContent = "Link copied. Paste it into a message or email."
    } catch {
      field.parentElement.hidden = false
      field.focus()
      field.select()
      status.textContent = "Use your device’s Copy command on the selected link."
    }
  }
  dialog.showModal()
  return dialog
}
