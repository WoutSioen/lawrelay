import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["menu", "button"]

  toggle() {
    if (this.menuTarget.classList.contains("is-open")) {
      this.close()
    } else {
      this.setExpanded(true)
      // The navigation precedes the trigger in the document. Place keyboard
      // focus inside it so its newly-visible links are reachable immediately.
      this.menuTarget.querySelector("a, button")?.focus()
    }
  }

  close(event) {
    if (!this.hasMenuTarget || !this.menuTarget.classList.contains("is-open")) return
    this.setExpanded(false)
    if (event?.key === "Escape") this.buttonTarget.focus()
  }

  setExpanded(expanded) {
    const button = this.buttonTarget
    this.menuTarget.classList.toggle("is-open", expanded)
    document.body.classList.toggle("menu-is-open", expanded)
    button.setAttribute("aria-expanded", String(expanded))
    button.setAttribute("aria-label", expanded ? button.dataset.closeLabel : button.dataset.openLabel)
  }

  closeOutside(event) {
    if (!this.element.contains(event.target)) this.close()
  }

  closeOnFocusOut(event) {
    if (event.relatedTarget && !this.element.contains(event.relatedTarget)) this.close()
  }

  reset() { this.close() }

  disconnect() { document.body.classList.remove("menu-is-open") }
}
