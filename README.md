# Oarbeat

<img src="public/icon.png" alt="Oarbeat icon" width="128">

Oarbeat shows a team how its software delivery is going. It reads pull requests from GitHub and releases from Heroku, and it links each merged pull request to the deploy that shipped it. From there it measures how often the team deploys, how long a change takes to reach production, how often a deploy fails and where the time goes between the first commit and production.

You host it yourself, for one team and one repository. People sign in with GitHub, and only members of the organization or team you name can get in.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/delivery-dark.png">
  <img src="docs/screenshots/delivery-light.png" alt="The Delivery page: the beat strip of production deploys over 90 days, with failed deploys marked by a cross, then the Deploys and Lead time tiles, each with its DORA level, its weekly chart and the numbers that move it">
</picture>

## What it shows

Every number comes with the sample it was computed from and a link to the deploys, pull requests or issues behind it. Change is stated in words against the previous period of the same length ("18% faster", "Same as prior"), with no red and green and no leaderboards. A number from fewer than 5 records is greyed out and says so.

Every page filters by date range (7, 30 or 90 days, the quarter or custom dates), and the pages about pull requests also filter by attribution. The filters live in the URL, so a link opens the same view. Under the filters, a line says when each provider last synced, or its last sync error.

### Delivery

Delivery shows the four DORA metrics and the rework rate. The DORA metrics are how often the team deploys, the lead time for changes, the change failure rate and the time to restore. The beat strip on top draws one tick per production deploy, marks failed deploys and rollbacks, and shows incidents as bands under the axis. Each of the four DORA tiles carries its DORA level (Elite, High, Medium or Low), set by the thresholds DORA published in its 2023 report. The level appears once the number rests on 5 or more deploys, PRs or incidents. Under each DORA tile, "What moves this" lists the numbers that tend to move it, such as PR size, merge frequency or review time. Each one links to the tile that owns it. Until a provider is connected and its first records are stored, the page shows a setup checklist.

### Flow

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/flow-dark.png">
  <img src="docs/screenshots/flow-light.png" alt="The Flow page: cycle time split into coding, pickup, review and deploy, with a sentence naming the longest stage, a weekly chart per stage and the PRs slowest in coding">
</picture>

Flow splits cycle time into coding, pickup, review and deploy, with a weekly chart per stage and the slowest PRs in each. It also shows time to first review, review rounds, reviewer load and the PRs waiting for a first review. Merge frequency counts merged PRs per contributor per week, with bots left out. With Jira connected, it adds the share of PRs with no issue, the issues that bounced back to a status they had already left, and the median time issues spent in each status.

### Code health

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/code-health-dark.png">
  <img src="docs/screenshots/code-health-light.png" alt="The Code health page: the PR size histogram against a 400-line threshold, then smells, technical debt and complexity per 1,000 lines over time">
</picture>

Code health shows PR size against a threshold you set, 14-day churn with the PRs whose lines were reworked, and the split of merged PRs by attribution. With Qlty reports from your CI, it adds smells, technical debt and complexity per 1,000 lines on main over time, and Hotspots: the files that change a lot and are hard to follow, with each file's PRs, deploys, failed deploys and an A to F rating.

### Deploys

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/deploys-dark.png">
  <img src="docs/screenshots/deploys-light.png" alt="The Deploys page: production deploys grouped by day, each with its version, time, the PR it shipped, the PR count, lines changed and commit, and failed deploys and rollbacks marked">
</picture>

Deploys lists every production deploy by day, with what it shipped, its size and whether it failed, was a rollback or went out during an incident. A deploy's page lists the pull requests it shipped with their lead time, and the incidents linked to it.

### In progress

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/in-progress-dark.png">
  <img src="docs/screenshots/in-progress-light.png" alt="The In progress page: issues in progress with their PRs nested, each PR with its state, CI result, author and last activity, the open PRs with no issue in progress, and the five largest open PRs with the hotspots they change">
</picture>

In progress lists the Jira issues in progress, with their PRs nested under them. Each PR shows how far it got (draft, waiting for a first review, changes requested, approved, merged or deployed) and its CI result from GitHub. Waiting for a first review, changes requested and CI failing are in bold, because they need someone. An issue is marked when it came back from a later status, or when it has had no PR activity for 5 days (the threshold is a setting on the Jira row). Open PRs with no issue in progress are listed apart. Largest open PRs closes the page. It lists the five open PRs with the most lines changed, with their age, state and CI result. When one of them changes files from the top 20 on Hotspots, the row says how many and links to Hotspots on Code health.

### Behind the numbers

- A pull request list and an issue list behind every number, filtered to the records it counts.
- A page for each person with their own numbers beside the team's.
- Event markers, the dates you add in Settings for a feature freeze or a launch, drawn as a line on every chart.
- Attribution rules, which mark each pull request as human, AI-assisted or agent work, from Co-authored-by commit trailers, PR labels or author logins.

## Providers

- GitHub: pull requests, reviews, commits and CI results, by webhook and by polling every 15 minutes, with a backfill from a date you choose. Required.
- Heroku: production releases, by webhook and by polling every 15 minutes, with a backfill. Required.
- Datadog: monitor alerts as incidents, by webhook, with a poll every 15 minutes that resolves incidents whose monitor is back to OK. Optional, and without it the change failure rate counts rollbacks only.
- Jira: issues and their full status history, by webhook and by polling every 15 minutes, with a backfill. Optional, and it adds the In progress page, issue metrics on Flow and an earlier start for coding time.
- Qlty: code analysis reports that your CI pushes after each main build. Optional, and it adds the code analysis tiles and the complexity ranking on Code health.

## How it works

Every webhook delivery and every polled record is stored as an event first, then turned into deploys, pull requests, commits and reviews by a background job. An event that fails stays stored, and you can reprocess it from Settings after a fix. Jobs run on Solid Queue inside the web process, so the app needs only a web dyno and a PostgreSQL database.

## Requirements

- Ruby 4.0.10
- PostgreSQL
- A GitHub OAuth app for sign-in
- A GitHub token that can read the repository, and a Heroku API key that can read the production app

## Running it locally

The repository includes `config/credentials.yml.enc`, which only its key can open. Replace it with your own before the first run. The second command prints an `active_record_encryption` block. Paste it into the editor that the third command opens:

```sh
rm config/credentials.yml.enc
bin/rails db:encryption:init
bin/rails credentials:edit
```

Create a GitHub OAuth app with the callback URL `http://localhost:3000/auth/github/callback`, then export its client ID and secret together with the organization whose members can sign in:

```sh
export GITHUB_CLIENT_ID=...
export GITHUB_CLIENT_SECRET=...
export ALLOWED_GITHUB_ORG=...
```

Install the gems, prepare the database and start the server on `http://localhost:3000`:

```sh
bin/setup
```

Run the linters, the security checks and the tests with one command:

```sh
bin/ci
```

## Connecting GitHub and Heroku

Only admins see Settings, and a new install has none. After you first sign in, make yourself an admin with your GitHub login:

```sh
bin/rails runner 'User.find_by!(github_login: "<login>").update!(admin: true)'
```

Open Settings, then set up each connection with the Set up button on its row.

1. Heroku: enter the name of the production app and an API key, then enable the connection.
2. GitHub: enter the repository as `owner/name` and a token that can read it, then enable the connection. Events from other repositories are ignored.
3. Press "Test connection" on each row.
4. Start the Heroku backfill, then the GitHub backfill. The order matters, because pull requests are linked to the deploys already stored.

To receive events as they happen, add a webhook in GitHub and in Heroku with the URL shown on each row and the webhook secret you saved. Without the webhooks, polling still covers both providers every 15 minutes.

For CI results as they happen, also tick Check runs and Statuses on the GitHub webhook. A classic personal access token needs the `repo` scope to read check runs on a private repository. A fine-grained token needs Commit statuses: read, and may not be able to read check runs at all. Oarbeat reads CI results for open pull requests only and keeps no history of earlier ones.

## Connecting Datadog

Datadog is optional. Without it, the change failure rate counts rollbacks only. To count incidents, enter an API key, an application key and a webhook token on the Datadog row, and the tags that mark a production alert (for example `env:prod`). Then add a webhook in Datadog with the URL, the payload and the custom header shown on that row, and mention it in the monitors that should count. Datadog has no backfill: incidents start with the first alert the webhook receives.

## Connecting Jira

Jira is optional. Without it, coding time runs from the first commit to the PR being opened. With it, coding time starts when the issue moves to an in-progress status, if that is earlier, and the In progress page and the issue metrics on Flow light up.

Enter the site URL (for example `https://acme.atlassian.net`), the project key, the account email and an API token on the Jira row. The in-progress statuses default to `In Progress`, so list yours if they differ. Then add a webhook in Jira settings with the URL shown on that row and the webhook secret you saved, for issue created and issue updated events. The Jira backfill reads every issue of the project updated since the date you choose, with its full history.

## Connecting Qlty

Qlty is optional. With it, Hotspots ranks files by lines changed times complexity, and Code health shows the smells, technical debt and complexity of the main branch over time.

The Qlty CLI runs in your CI, and Oarbeat needs no Qlty account. After each main build, CI posts one report to the webhook URL on the Qlty row. Set up the row with a webhook token you choose, leave the branch empty for `main`, and enable it. There is nothing to poll and no backfill: the data starts with the first report.

The report is JSON, version 1:

```json
{
  "version": 1,
  "repository": "acme/shop",
  "commit_sha": "4f0c2a9d1e7b3a5c6d8e9f00112233445566778a",
  "branch": "main",
  "analyzed_at": "2026-12-11T10:25:00Z",
  "duplication_smells": 39,
  "files": [
    { "path": "app/models/user.rb", "complexity": 22, "smells": 1, "debt_minutes": 17, "lines": 180 }
  ]
}
```

- `repository` is the GitHub full name and must match the repository on the GitHub connection, in any letter case. A report for another repository or another branch is stored and ignored.
- `complexity` is the file's cognitive complexity, `lines` its lines of code, `smells` the number of Qlty smells in it and `debt_minutes` the sum of their effort minutes. A file with smells and no metrics has `complexity` and `lines` set to `null`.
- A smell counts once, in the file of its first location: a duplication across three files adds 1 to one file's `smells`, not 3.
- `duplication_smells` is the number of duplication smells across the repository. They are included in the files' `smells`, so it is never more than their sum. A report with more is stored and fails processing.

Oarbeat answers 202 when the report is stored (a report repeated for the same repository and commit is ignored), 401 for a wrong or missing token, 400 when the body is not JSON or `repository`, `commit_sha` or `analyzed_at` is missing or unreadable, and 404 when the Qlty connection is missing or turned off. A 202 means stored, not read: a report Oarbeat cannot read stays stored as a failed event.

```sh
curl -X POST "$OARBEAT_URL/webhooks/qlty" \
  -H "X-Oarbeat-Token: $OARBEAT_TOKEN" \
  -H 'Content-Type: application/json' \
  --data @report.json
```

## Deploying to Heroku

Oarbeat runs on one web dyno and one Heroku Postgres database. Solid Queue runs inside Puma on that dyno, and the release phase runs the migrations.

The web dyno must be Basic or larger. An Eco dyno sleeps, and a sleeping dyno neither polls the providers nor answers webhooks in time.

The GitHub OAuth app's callback URL is `https://<app>.herokuapp.com/auth/github/callback`.

### Config vars

- `RAILS_MASTER_KEY`: the content of `config/master.key`. The credentials themselves stay in `config/credentials.yml.enc`.
- `SOLID_QUEUE_IN_PUMA=true`: starts Solid Queue inside Puma.
- `WEB_CONCURRENCY=0`: 0 runs Puma in single mode. Solid Queue runs inside that one process and does not start with 1 or more workers.
- `GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET`: from the GitHub OAuth app.
- `ALLOWED_GITHUB_ORG` or `ALLOWED_GITHUB_TEAM`: who can sign in. The organization's login, or a team written as `<org>/<team-slug>`. With neither set, nobody can sign in.

### Commands

Create the app and its database, set the config vars, push, then move the web dyno to Basic:

```sh
heroku create <app>
heroku addons:create heroku-postgresql:essential-0 -a <app>
heroku config:set RAILS_MASTER_KEY="$(cat config/master.key)" SOLID_QUEUE_IN_PUMA=true WEB_CONCURRENCY=0 GITHUB_CLIENT_ID=... GITHUB_CLIENT_SECRET=... ALLOWED_GITHUB_ORG=... -a <app>
git push heroku main
heroku ps:type web=basic -a <app>
```

The release phase output shows the migrations running.

Sign in once, then make yourself an admin so you can open Settings:

```sh
heroku run -a <app> "bin/rails runner 'User.find_by!(github_login: \"<login>\").update!(admin: true)'"
```

Sign in on `https://<app>.herokuapp.com`, save a GitHub token and webhook secret in Settings, and enable the connection. Then send a signed test delivery, with `SECRET` set to that webhook secret. It returns `202`, and the GitHub row's "events in the last 24 hours" grows by one:

```sh
BODY='{"zen":"test"}'
SIG=$(printf '%s' "$BODY" | openssl dgst -sha256 -hmac "$SECRET" | awk '{print $NF}')
curl -i -X POST https://<app>.herokuapp.com/webhooks/github \
  -H "X-GitHub-Event: ping" -H "X-GitHub-Delivery: $(uuidgen)" \
  -H "X-Hub-Signature-256: sha256=$SIG" -H "Content-Type: application/json" -d "$BODY"
```

Check that jobs run inside the web dyno. The first command prints `0`, and the second lists `Supervisor(async)`:

```sh
heroku config:get WEB_CONCURRENCY -a <app>
heroku run -a <app> "bin/rails runner 'puts SolidQueue::Process.pluck(:kind).sort'"
```

If `Supervisor(async)` is missing, the logs show why:

```sh
heroku logs -a <app> | grep -iE 'solid_queue|NameError'
```

Check that HTTP redirects to HTTPS. The first command shows a `301` and a `location: https://` line, and the second prints the `strict-transport-security` header:

```sh
curl -sI http://<app>.herokuapp.com/ | grep -iE '^(HTTP|location)'
curl -sI https://<app>.herokuapp.com/ | grep -i strict-transport-security
```

## Upgrading an existing install

Some data only exists from the version that started collecting it. After upgrading from an earlier version:

- Admins: an install from before admins existed has none, so Settings answers 404 to everyone until you run the admin command above (on Heroku, the one in "Deploying to Heroku"). Syncs and webhooks keep working in the meantime.
- CI results: open pull requests stored before CI results existed show none until GitHub reports a change to them. Press "Reprocess all events" on the GitHub row to store their head commit, and the next poll fetches their CI results.
- Jira issue keys: pull requests stored before the Jira project key was set keep the issue key guessed from their branch name. Press "Reprocess all events" on the GitHub row to link them to the project's issues.
- Jira status history: issues stored before status history existed have none. Press "Reprocess all events" on the Jira row to fill it from the stored history, without any request to Jira.
- Hotspots on open pull requests: open pull requests stored before their files were fetched show "No file data yet" on In progress until their next push. Run the GitHub backfill again to fetch them now.
- 14-day churn and PR labels: pull requests stored before these existed have neither. Run the GitHub backfill again to fetch their file stats, and press "Reprocess all events" on the GitHub row to fill their labels and classify them with your attribution rules.

## Contributing

Run `bin/ci` before you open a pull request. It runs RuboCop, the security scans and the tests, and it passes only when every step does. `AGENTS.md` describes how the code is laid out and the rules it follows, such as storing every provider payload as an event before reading it.

## License

Oarbeat is released under the [MIT License](LICENSE).
