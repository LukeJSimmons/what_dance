import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "results", "spinner"]

  connect() {
    this.timeout = null
  }

  perform() {
    clearTimeout(this.timeout)
    const query = this.inputTarget.value.trim()

    if (query.length < 2) {
      this.resultsTarget.innerHTML = ""
      return
    }

    this.spinnerTarget.classList.remove("hidden")

    this.timeout = setTimeout(() => {
      fetch(`/songs/search?q=${encodeURIComponent(query)}`, {
        headers: { "Accept": "text/html" }
      })
        .then(response => response.text())
        .then(html => {
          this.resultsTarget.innerHTML = html
          this.spinnerTarget.classList.add("hidden")
        })
        .catch(() => {
          this.spinnerTarget.classList.add("hidden")
        })
    }, 300)
  }
}
