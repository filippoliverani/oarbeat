import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["status"]
  static values = { text: String }

  disconnect() {
    clearTimeout(this.timer)
  }

  async copy() {
    clearTimeout(this.timer)
    try {
      await navigator.clipboard.writeText(this.textValue)
      this.statusTarget.textContent = "Copied"
      this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 2000)
    } catch {
      this.statusTarget.textContent = "Couldn't copy. Select the URL and copy it."
    }
  }
}
