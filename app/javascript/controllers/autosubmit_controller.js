import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  submit() {
    this.#restoreFocusAfterFrameLoad()
    this.element.requestSubmit()
  }

  // The frame swap replaces this form, so the listener sits on the frame, which stays.
  #restoreFocusAfterFrameLoad() {
    const focusedId = document.activeElement?.id
    const frame = this.element.closest("turbo-frame")
    if (!focusedId || !frame) return

    frame.addEventListener("turbo:frame-load", () => document.getElementById(focusedId)?.focus(), { once: true })
  }
}
