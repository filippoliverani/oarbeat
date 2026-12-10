import { Turbo } from "@hotwired/turbo-rails"

const darkScheme = window.matchMedia("(prefers-color-scheme: dark)")
const lineAnnotation = window.Chart.defaults.elements.lineAnnotation

if (!lineAnnotation) console.warn("chartjs-plugin-annotation did not load: event markers are not drawn")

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
      plugins: { legend: { display: false, labels: { color: muted, font } }, tooltip: { titleFont: font, bodyFont: font } },
      scales: { x: axis, y: axis }
    }
  }

  if (lineAnnotation) Object.assign(lineAnnotation, { borderColor: muted, borderWidth: 1, borderDash: [4, 4] })
}

const tokenColorKeys = ["borderColor", "backgroundColor", "pointBackgroundColor", "pointHoverBackgroundColor"]

window.Chart.register({
  id: "tokenColors",
  beforeUpdate(chart) {
    chart.data.datasets.forEach((dataset) => {
      tokenColorKeys.forEach((key) => {
        if (typeof dataset[key] === "string" && dataset[key].startsWith("--")) dataset[key] = token(dataset[key])
      })
    })
  }
})

applyChartTheme()

darkScheme.addEventListener("change", () => {
  applyChartTheme()
  Turbo.visit(location.href, { action: "replace" })
})
