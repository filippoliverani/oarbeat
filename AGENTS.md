# Oarbeat

Rails 8.1 app that measures a team's software delivery from GitHub pull requests and Heroku releases. `README.md` covers what it does, local setup and deployment.

## Commands

- `bin/ci`: the gate. Runs setup, RuboCop, bundler-audit, importmap audit, Brakeman, the tests and a seed replant; the step list is `config/ci.rb`. Passes when every step is green. It has no `--changed` mode: every run is the whole gate, about 10 seconds.
- `bin/rails test <path>[:line]`: one test file or one test. The suite is Minitest with fixtures, under `test/`; there is no RSpec.
- `bin/rubocop <files>`: lint; exit 0 with no offenses.
- `bin/dev`: the server plus the Tailwind watcher.

## Git

Work on `main`: commit there and create no branches, even when a general rule says to branch off the default branch first.

## Language

Write American English everywhere a human reads it: UI copy, error messages, comments, docs, test names, commit messages ("organization", "color", "normalize"). Identifiers the platform defines keep their spelling, such as `aria-labelledby`.

## Project memory

`memory/index.md` lists what is in `memory/`. Read these before the work they govern:

- `memory/glossary.md` before writing UI copy or naming a domain concept. It fixes the terms (the UI says "deploy", the table is `deployments`) and the names to avoid.
- `memory/context/design.md` before any view, CSS or chart change. The design system there outranks general design advice.
- `memory/decisions.md` before reversing a structural choice.

## How the code is laid out

- Every webhook delivery and polled record is stored as an event first, then a background job (`ProcessProviderEventJob`) turns it into deploys, pull requests, commits and reviews. A failed event stays stored for reprocessing, so ingestion code never drops a payload it cannot read.
- Each provider lives under `app/services/providers/<name>/` with a client, a normalizer and a poller that share a contract with the other providers. Change the contract in every provider at once. Qlty is push-only: a webhook controller and a normalizer, with no client and no poller.
- Jobs run on Solid Queue inside the Puma process. There is no worker dyno, so nothing may assume a separate job process.
- Pull requests are linked to deploys already stored: Heroku data is ingested before GitHub data, in backfills and in tests that set up both.
- Provider tokens and webhook secrets are encrypted with Active Record encryption. Keep them out of logs, fixtures and error messages.
