# Oarbeat

Rails 8.1 app that measures a team's software delivery from GitHub pull requests and the deploys of a deploy source (Heroku, GitHub Deployments or the deploy webhook). `README.md` covers what it does, local setup and deployment.

Maintainers may keep local instructions in `AGENTS.local.md` (gitignored); read it first when it exists.

## Commands

- `bin/ci`: the gate. Runs setup, RuboCop, bundler-audit, importmap audit, Brakeman, the tests and a seed replant; the step list is `config/ci.rb`. Passes when every step is green. It has no `--changed` mode: every run is the whole gate, about 15 seconds.
- `bin/rails test <path>[:line]`: one test file or one test. The suite is Minitest with fixtures, under `test/`; there is no RSpec.
- `bin/rubocop <files>`: lint; exit 0 with no offenses.
- `bin/dev`: the server plus the Tailwind watcher.

## Language

Write American English everywhere a human reads it: UI copy, error messages, comments, docs, test names, commit messages ("organization", "color", "normalize"). Identifiers the platform defines keep their spelling, such as `aria-labelledby`.

## How the code is laid out

- Every webhook delivery and polled record is stored as an event first, then a background job (`ProcessProviderEventJob`) turns it into deploys, pull requests, commits and reviews. A failed event stays stored for reprocessing, so ingestion code never drops a payload it has accepted. A webhook body that cannot become an event (not JSON, a required field missing, or a Qlty form whose files are not Qlty's JSON) gets `400` and is not stored.
- Each provider lives under `app/services/providers/<name>/` with a client, a normalizer and a poller that share a contract with the other providers. Change the contract in every provider at once. Qlty and the deploy webhook (`deploys`) are push-only: a webhook controller and a normalizer, with no client and no poller. Qlty also has `CliOutput`, which the controller uses to turn the Qlty CLI's files into a report before the event is stored.
- Jobs run on Solid Queue inside the Puma process. There is no worker dyno or container, so nothing may assume a separate job process.
- Pull requests are linked to deploys already stored: the Heroku backfill runs before the GitHub one, and the GitHub poller reads pull requests, then GitHub Deployments, then the commits each stored deploy shipped. Tests that set up both store the deploys first.
- Every deploy source writes through `Deployment.record!`, which also enqueues `LinkDeploymentJob`, the job that links the deploy to its commits. A new source adds no linking code.
- Provider tokens and webhook secrets are encrypted with Active Record encryption. Keep them out of logs, fixtures and error messages.
