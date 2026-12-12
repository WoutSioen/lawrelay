import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["field", "toggle"]

  connect() {
    this.hide()
    this.toggleTarget.hidden = false
  }

  toggle() {
    this.setVisible(this.fieldTarget.type === "password")
  }

  hide() {
    this.setVisible(false)
  }

  setVisible(visible) {
    const button = this.toggleTarget
    this.fieldTarget.type = visible ? "text" : "password"
    button.setAttribute("aria-label", visible ? button.dataset.hideLabel : button.dataset.showLabel)
  }
}
