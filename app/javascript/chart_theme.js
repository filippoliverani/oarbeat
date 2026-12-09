import { Turbo } from "@hotwired/turbo-rails"

const darkScheme = window.matchMedia("(prefers-color-scheme: dark)")

function token(name) {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim()
}

function applyChartTheme() {
  const series = token("--color-series-1")
  const muted = token("--color-ink-muted")
  const hairline = token("--color-hairline")
  const font = { family: token("--font-sans") }
  const ticks = { color: muted, font, maxRotation: 0, autoSkipPadding: 12 }
  const axis = { ticks, grid: { color: hairline }, border: { color: hairline } }

  window.Chartkick.options = {
    colors: [series, series],
    dataset: { borderWidth: 2 },
    library: {
      plugins: { legend: { display: false }, tooltip: { titleFont: font, bodyFont: font } },
      scales: { x: axis, y: axis }
    }
  }
}

applyChartTheme()

darkScheme.addEventListener("change", () => {
  applyChartTheme()
  Turbo.visit(location.href, { action: "replace" })
})
