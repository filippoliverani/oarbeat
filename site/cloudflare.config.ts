import { defineConfig } from "cf/config";

export default defineConfig({
	worker: {
		name: "oarbeat",
		compatibilityDate: "2026-12-18",
	},
});
