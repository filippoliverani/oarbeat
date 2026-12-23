import { test } from "node:test";
import assert from "node:assert/strict";
import { rootCss } from "./tokens.mjs";

const lightOnly = `@theme static { --color-ink: #14212B; --text-md: 1rem; }
.btn { color: red; }`;

const app = `${lightOnly}
@media (prefers-color-scheme: dark) {
  :root { --color-ink: #E6ECEA; }
}`;

test("light and dark tokens come out as two :root rules", () => {
  assert.equal(
    rootCss(app),
    ":root{--color-ink: #14212B; --text-md: 1rem;}@media (prefers-color-scheme: dark){:root{--color-ink: #E6ECEA;}}",
  );
});

test("rules outside the two blocks are left out", () => {
  assert.doesNotMatch(rootCss(app), /\.btn/);
});

test("a stylesheet with no dark block is refused", () => {
  assert.throws(() => rootCss(lightOnly), Error);
});
