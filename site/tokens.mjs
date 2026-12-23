// The site's colors, type sizes and radii are the app's: its @theme block and its dark :root block,
// read from the app's stylesheet at build time. A block that cannot be found stops the build.
const LIGHT = /@theme[^{]*\{([^}]*)\}/;
const DARK = /@media \(prefers-color-scheme: dark\)\s*\{\s*:root\s*\{([^}]*)\}/;

function tokens(appCss, block, name) {
  const found = appCss.match(block)?.[1].trim();
  if (!found?.includes("--color-")) throw new Error(`tokens: no ${name} color tokens in the app's stylesheet`);
  return found;
}

export function rootCss(appCss) {
  const light = tokens(appCss, LIGHT, "light");
  const dark = tokens(appCss, DARK, "dark");
  return `:root{${light}}@media (prefers-color-scheme: dark){:root{${dark}}}`;
}
