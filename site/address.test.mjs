import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import astro from "./astro.config.mjs";
import cloudflare from "./cloudflare.config.ts";

const read = (path) => readFileSync(new URL(path, import.meta.url), "utf8");

test("the Worker answers on the site's own domain only", () => {
  const { domains, workersDev, previewUrls } = cloudflare.worker;

  assert.deepEqual({ domains, workersDev, previewUrls }, {
    domains: ["oarbeat.filippoliverani.com"],
    workersDev: false,
    previewUrls: false,
  });
});

test("Astro, robots.txt and the sitemap name that domain", () => {
  assert.equal(astro.site, "https://oarbeat.filippoliverani.com");
  assert.match(read("./public/robots.txt"), /^Sitemap: https:\/\/oarbeat\.filippoliverani\.com\/sitemap\.xml$/m);
  assert.match(read("./public/sitemap.xml"), /<loc>https:\/\/oarbeat\.filippoliverani\.com\/<\/loc>/);
});
