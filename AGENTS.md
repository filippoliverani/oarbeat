# Oarbeat

Rails 8.1 app that measures a team's software delivery from GitHub pull requests and the deploys of a deploy source (Heroku, GitHub Deployments or the deploy webhook). `README.md` covers what it does, local setup and deployment. `site/` is the promo site, an Astro page that Cloudflare's Git integration deploys to Cloudflare Workers on every push to `main`; its build and deploy commands are set in the Cloudflare dashboard.

Maintainers may keep local instructions in `AGENTS.local.md` (gitignored); read it first when it exists.

## Commands

- `bin/ci`: the gate. Runs setup, umarell, an advisory umarell run, the importmap audit, the tests and a seed replant; the step list is `config/ci.rb`. Passes when every step is green. It has no `--changed` mode: every run is the whole gate, about 15 seconds.
  - umarell runs RuboCop, erb_lint, reek, the gem audit, Brakeman and, when they are installed, trufflehog, shellcheck, hadolint, actionlint, zizmor, biome, herb-lint and Qlty. Qlty's limits live in `.umarell.yml`, and a change that raises one shows as a warning on the pull request. Reek's size detectors are off in `.reek.yml`: RuboCop's Metrics cops are the size limits.
  - The advisory run lists the smells, suppressions, source files without a test and duplicated markup added since `origin/main`. Its findings do not fail the gate.
  - Before finishing a change, run `bundle exec umarell -m --format json`. Exit status 0 means no analyzer failed; otherwise fix each entry of `offenses`. Do not clear an offense by adding a suppression, because `escapes` lists it. After the tests ran, run `bundle exec umarell coverage --format json` and cover the lines it lists.
- `bin/rails test <path>[:line]`: one test file or one test. The suite is Minitest with fixtures, under `test/`; there is no RSpec.
- `bin/rubocop <files>`: lint; exit 0 with no offenses.
- `bin/dev`: the server plus the Tailwind watcher.
- `cd site && npm ci && npm run build && node --test *.test.mjs`: the promo site's gate, separate from `bin/ci`. Passes on exit 0.

## Language

Write American English everywhere a human reads it: UI copy, error messages, comments, docs, test names, commit messages ("organization", "color", "normalize"). Identifiers the platform defines keep their spelling, such as `aria-labelledby`.

## How the code is laid out

- Every webhook delivery and polled record is stored as an event first, then a background job (`ProcessProviderEventJob`) turns it into deploys, pull requests, commits and reviews. A failed event stays stored for reprocessing, so ingestion code never drops a payload it has accepted. A webhook body that cannot become an event (not JSON, a required field missing, or a Qlty form whose files are not Qlty's JSON) gets `400` and is not stored.
- Each provider lives under `app/services/providers/<name>/` with a client, a normalizer and a poller that share a contract with the other providers. Change the contract in every provider at once. Qlty and the deploy webhook (`deploys`) are push-only: a webhook controller and a normalizer, with no client and no poller. Qlty also has `CliOutput`, which the controller uses to turn the Qlty CLI's files into a report before the event is stored.
- Jobs run on Solid Queue inside the Puma process. There is no worker dyno or container, so nothing may assume a separate job process.
- Pull requests are linked to deploys already stored: the Heroku backfill runs before the GitHub one, and the GitHub poller reads pull requests, then GitHub Deployments, then the commits each stored deploy shipped. Tests that set up both store the deploys first.
- Every deploy source writes through `Deployment.record!`, which also enqueues `LinkDeploymentJob`, the job that links the deploy to its commits. A new source adds no linking code.
- Provider tokens and webhook secrets are encrypted with Active Record encryption. Keep them out of logs, fixtures and error messages.

## Promo site

- A string the page quotes from the README lives in `site/facts.mjs`, worded as the README words it. The site build fails naming every string the README lacks, so change both together.
- The site reads the app's files instead of copying them: its tokens from `app/assets/tailwind/application.css` at build time (`site/tokens.mjs`), its fonts and logo from `app/assets/` and `public/`, and four screenshots per page from `docs/screenshots/` by name (`<page>-light.png`, `<page>-dark.png`, `<page>-phone-light.png`, `<page>-phone-dark.png`). Moving or renaming one breaks the site build. Retaking only some screenshots leaves the two widths showing different figures, so retake all of them together and update the figures `site/src/pages/index.astro` quotes.
- `site/src/components/BeatStrip.astro` repeats the marks of `app/views/home/_sample_beat_strip.html.erb` and the values of `HomeHelper::SAMPLE_DEPLOYS` and `HomeHelper::SAMPLE_INCIDENT`. No check compares them, so repeat a change to the shapes or to either constant there.
