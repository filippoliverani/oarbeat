import { defineConfig } from "cf/config";

export default defineConfig({
	worker: {
		name: "oarbeat",
		compatibilityDate: "2026-12-18",
		// The custom domain is the only address: a workers.dev copy would be a second site to search engines.
		domains: ["oarbeat.filippoliverani.com"],
		workersDev: false,
		previewUrls: false,
	},
});
