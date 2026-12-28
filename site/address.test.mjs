import { test } from "node:test";
import assert from "node:assert/strict";
import cloudflare from "./cloudflare.config.ts";

test("the Worker answers on the site's own domain only", () => {
  const { domains, workersDev, previewUrls } = cloudflare.worker;

  assert.deepEqual({ domains, workersDev, previewUrls }, {
    domains: ["oarbeat.filippoliverani.com"],
    workersDev: false,
    previewUrls: false,
  });
});
