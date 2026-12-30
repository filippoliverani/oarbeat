# Oarbeat

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/assets/images/logo-dark.svg">
  <img src="app/assets/images/logo.svg" alt="Oarbeat icon" width="128">
</picture>

[oarbeat.filippoliverani.com](https://oarbeat.filippoliverani.com)

Oarbeat shows a team how its software delivery is going. It reads pull requests from GitHub and deploys from Heroku, GitHub Deployments or a webhook that any CI can call, and it links each merged pull request to the deploy that shipped it. From there it measures how often the team deploys, how long a change takes to reach production, how often a deploy fails and where the time goes between the first commit and production.

You host it yourself, for one team and one or more repositories. People sign in with GitHub, and only members of the organization or team you name can get in.

To try it, start with [Running it locally](#running-it-locally), then [connect GitHub and a deploy source](#connecting-github-and-a-deploy-source). To put it on a server, read [Hosting](#hosting). If you already run Oarbeat, read [Upgrading an existing install](#upgrading-an-existing-install) before you update it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/delivery-dark.png">
  <img src="docs/screenshots/delivery-light.png" alt="The Delivery page: the beat strip of production deploys over 90 days, with failed deploys marked by a cross, then the Deploys and Lead time tiles, each with its DORA level, its weekly chart and the numbers that move it">
</picture>

## What it shows

Every number comes with the sample it was computed from, and most of them link to the deploys, pull requests or issues behind them. Change is stated in words against the previous period of the same length ("18% faster", "Same as prior"), with no red and green. A number from fewer than 5 records is grayed out and says so.

The home page says what Oarbeat is to a signed-out visitor. Once you sign in, it shows the beat strip, the four DORA metrics and a link to every page.

Every page but Settings, the home page, In progress, the smells page and a single deploy's page filters by date range, and the pages about pull requests also filter by attribution. With more than one repository, they filter by repository too. The range is 7, 30 or 90 days, the quarter or custom dates of up to two years, and it starts at 30 days. The filters live in the URL, so a link opens the same view. Under the filters, a line says when each provider last synced, or its last sync error.

### Delivery

Delivery shows the four DORA metrics and the rework rate. The DORA metrics are how often the team deploys, the lead time for changes, the change failure rate and the time to restore. The rework rate is the share of deploys made while an incident was open. Time to restore and the rework rate need Datadog, and show how to connect it until then.

The beat strip on top draws one tick per production deploy, marks failed deploys and rollbacks, and shows incidents as bands under the axis. With more than 150 deploys in the range, it draws one column per day instead.

Each of the four DORA tiles carries its DORA level (Elite, High, Medium or Low), set by the thresholds DORA published in its 2023 report. The level appears once the number rests on 5 or more deploys, PRs or incidents. Under each DORA tile, "What moves this" lists the numbers that tend to move it, such as PR size, merge frequency or review time. Each one links to the tile that owns it.

Until a provider is connected and its first records are stored, the page shows a setup checklist.

### Flow

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/flow-dark.png">
  <img src="docs/screenshots/flow-light.png" alt="The Flow page: cycle time split into coding, pickup, review and deploy, with a sentence naming the longest stage, a weekly chart per stage and the PRs slowest in coding">
</picture>

Flow splits cycle time into coding, pickup, review and deploy, with a chart per stage and the slowest PRs of the longest stage. The charts are per day for a range of up to 31 days and per week for a longer one. It also shows time to first review, review rounds, reviewer load and the PRs waiting for a first review. Merge frequency counts merged PRs per contributor per week, with bots and the logins you exclude left out. With Jira connected, it adds the share of PRs with no issue, the issues that bounced back to a status they had already left, and the median time issues spent in each status.

### Code health

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/code-health-dark.png">
  <img src="docs/screenshots/code-health-light.png" alt="The Code health page: the PR size histogram against a 400-line threshold, then smells, technical debt and complexity per 1,000 lines over time">
</picture>

Code health shows PR size against a threshold you set, 14-day churn with the PRs whose lines were reworked, and the split of merged PRs by attribution. The threshold is 400 lines changed until you set another on the GitHub row in Settings. Churn is the share of the lines merged PRs added that later PRs deleted from the same files within 14 days. It counts only pull requests merged at least 14 days ago, so the 7-day range has none.

Hotspots lists the files that changed most, with each file's PRs, deploys and failed deploys. It leaves out files that are not code, such as generated files, tests, configuration, docs and migrations. With Qlty reports from your CI, Code health adds smells, technical debt and complexity per 1,000 lines on main over time. Hotspots then ranks the files that change a lot and are hard to follow, and rates each one A, B, C, D or F.

### Deploys

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/deploys-dark.png">
  <img src="docs/screenshots/deploys-light.png" alt="The Deploys page: production deploys grouped by day, each with its version, time, the PR it shipped, the PR count, lines changed and commit, and failed deploys and rollbacks marked">
</picture>

Deploys lists every production deploy by day, with what it shipped, its size and whether it failed, was a rollback or went out during an incident. A deploy's page lists the pull requests it shipped with their lead time, and the incidents linked to it. A failed deploy is one that reached production and was then rolled back or linked to an incident. A deploy that its source reports as failed never reached production, so it is stored but not listed or counted.

### In progress

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/in-progress-dark.png">
  <img src="docs/screenshots/in-progress-light.png" alt="The In progress page: issues in progress with their PRs nested, each PR with its state, CI result, author and last activity, the open PRs with no issue in progress, and the five largest open PRs with the hotspots they change">
</picture>

In progress lists the Jira issues in progress, with their PRs nested under them. Each PR shows how far it got (draft, waiting for a first review, in review, changes requested, approved, merged or deployed) and its CI result from GitHub. Waiting for a first review, changes requested and CI failing are in bold, because they need someone.

An issue is marked when it came back to a status it had already left. It is also marked when it has had no PR activity and no status change for 5 days, a threshold you can change on the Jira row in Settings. Open PRs with no issue in progress are listed apart.

Largest open PRs closes the page. It lists the five open PRs with the most lines changed, with their age, state and CI result. When one of them changes files from the top 20 on Hotspots, the row says how many and links to Hotspots on Code health.

### Behind the numbers

- A pull request list and an issue list, filtered to the records a number counts.
- A page for each person with their own numbers beside the team's.
- Event markers, the dates you add in Settings for a feature freeze or a launch, drawn as a line on the beat strip and on every chart over time.
- Attribution rules, which mark each pull request as human, AI-assisted or agent work, from Co-authored-by commit trailers, PR labels or author logins. You write them in Settings as regular expressions, which ignore case. The first rule that matches a pull request decides, and a pull request that no rule matches is Unknown.
- With Qlty, the list of analysis reports and the list of smells in the latest one.

## Providers

- GitHub: pull requests, reviews, commits and CI results, by webhook and by polling every 15 minutes, with a backfill from a date you choose. Required.
- A deploy source. One is required, and you can use several as long as each service has only one:
  - Heroku: production releases of one or more apps, by webhook and by polling every 15 minutes, with a backfill.
  - GitHub Deployments: the deployments your GitHub Actions or platform record on GitHub, through the GitHub connection, with the same webhook, polling and backfill.
  - Deploy webhook: signed deploys posted by any CI or platform. It has no polling and no backfill.
- Datadog: monitor alerts as incidents, by webhook, with a poll every 15 minutes that resolves incidents whose monitor is back to OK. Optional. Without it, the change failure rate counts rollbacks only, and time to restore and the rework rate show no number.
- Jira: issues and their full status history, by webhook and by polling every 15 minutes, with a backfill. Optional, and it adds the issues on In progress, issue metrics on Flow and an earlier start for coding time.
- Qlty: code analysis reports that your CI pushes after each main build. Optional, and it adds the code analysis tiles and the complexity ranking on Code health.

## How it works

Oarbeat stores every webhook delivery it accepts and every record it polls as an event first. A background job then turns the event into deploys, pull requests, commits, reviews, issues or incidents. An event that fails stays stored, and you can reprocess it from Settings after a fix. Processed events are deleted 90 days after they were stored, so "Reprocess all events" covers the last 90 days. Jobs run on Solid Queue inside the web process, so the app needs only one web process and a PostgreSQL database.

## Requirements

- Ruby 4.1.0
- PostgreSQL (CI tests against version 18)
- A GitHub OAuth app for sign-in
- A GitHub token that can read the repositories
- A Heroku API key that can read the production apps, if your deploys come from Heroku
- A browser no older than Chrome 120, Safari 17.2, Firefox 121 or Opera 106. Oarbeat turns older versions away.

## Running it locally

Clone the repository:

```sh
git clone https://github.com/filippoliverani/oarbeat.git
cd oarbeat
```

Create a GitHub OAuth app with the callback URL `http://localhost:3000/auth/github/callback`. Then export four values: its client ID, its secret, the organization whose members can sign in, and your own GitHub login, which makes you the first admin.

```sh
export GITHUB_CLIENT_ID=...
export GITHUB_CLIENT_SECRET=...
export ALLOWED_GITHUB_ORG=...
export ADMIN_GITHUB_LOGIN=...
```

With PostgreSQL running on your machine, install the gems, prepare the database and start the server on `http://localhost:3000`:

```sh
bin/setup
```

Sign in with GitHub, then connect the providers as the [next section](#connecting-github-and-a-deploy-source) describes. The next time, `bin/dev` starts the server.

A local server does not poll the providers. To fetch records, press "Sync now" on a connection's row in Settings, or start a backfill.

Run the linters, the security checks and the tests with one command:

```sh
bin/ci
```

## Connecting GitHub and a deploy source

Only admins see Settings, and a new install has none. Set `ADMIN_GITHUB_LOGIN` to your GitHub login before you first sign in. Signing in with that login makes you an admin, as long as no admin exists yet. Unset it afterwards. If the only admin has left, give the role to someone else with `bin/rails runner 'User.find_by!(github_login: "<login>").update!(admin: true)'`.

Open Settings, then set up each connection with the Set up button on its row. Tick Enabled when you save it. Until you do, Oarbeat does not sync that provider and its webhook answers `404`. A webhook secret or token you choose needs at least 16 characters.

1. Deploy source: set up [Heroku](#heroku), [GitHub Deployments](#github-deployments) or the [deploy webhook](#sending-deploys-from-ci).
2. GitHub: enter the repositories as a comma-separated list of `owner/name`, and a token that can read them, then enable the connection. Events from other repositories are ignored.
3. Press "Test connection" on the GitHub and Heroku rows.
4. Start the Heroku backfill. When its row no longer says "Backfill running", start the GitHub backfill. The order matters, because pull requests are linked to the deploys already stored. If your deploys come from GitHub Deployments, the GitHub backfill fetches both. The first poll reads only the last day, so older records come from the backfill.

Use one deploy source per service. A service is the Heroku app, the GitHub environment or the `service` name a deploy went to. If two sources report the same service, each of its deploys is counted twice.

### GitHub webhook

To receive GitHub events as they happen, add a webhook in GitHub with the URL shown on the GitHub row, the content type `application/json` and the webhook secret you saved. Tick Pull requests and Pull request reviews. Without it, polling still covers GitHub every 15 minutes.

For CI results as they happen, also tick Check runs and Statuses on the GitHub webhook. A classic personal access token needs the `repo` scope to read check runs on a private repository. A fine-grained token needs Commit statuses: read, and may not be able to read check runs at all. Oarbeat shows the CI result of an open pull request's latest commit only.

### Excluded logins

Under "Excluded logins" on the GitHub row, list the GitHub logins to leave out. Their reviews do not count toward review time, review rounds or reviewer load. Their pull requests do not count toward merge frequency or the share of PRs with no issue, and In progress leaves them out of Largest open PRs and of the open PRs with no issue in progress. They have no page of their own, and the team's numbers on each person's page leave them out. Bots are always left out of the same counts.

The lead time, cycle time, PR size, 14-day churn and split by attribution on Delivery, Flow and Code health still include pull requests by bots and excluded logins.

### Several repositories

With more than one repository, the filter bar gains a Repository select. It narrows pull requests, deploys and code health to one repository. An incident counts for the repository of the deploy it is linked to, and an issue counts when one of its pull requests is in the repository. In progress has no Repository select and always covers every repository.

If you add a repository or a Heroku app later, run the backfills again, in the same order. Polling reads only what changed since the last sync.

### Heroku

On the Heroku row, enter the production apps as a comma-separated list and an API key that can read them. With one repository, app names are enough. With several, say which repository each app runs:

```
acme-shop-production=acme/shop, acme-api-production=acme/api
```

A release that deploys, promotes or rolls back code is a deploy. Oarbeat ignores the others, such as a config change.

To receive releases as they happen, add a webhook on each app for the `api:release` entity, with the URL shown on the Heroku row. Give every app the same secret, the one you saved on the row. Without the webhooks, polling covers Heroku every 15 minutes.

### GitHub Deployments

Use this source if GitHub Actions deploys through an `environment`, or if your platform records its deployments on GitHub. On the GitHub row, list the environments that are production under "Deploy environments", for example `production` or `api-production, web-production`. Each environment is one service. Oarbeat stores a deploy when a deployment to one of them succeeds or fails, and lists and counts the ones that succeed.

To receive deploys as they happen, tick Deployment statuses on the GitHub webhook. A fine-grained token needs Deployments: read. The poll looks back one day for deployments that had not finished, so a deployment that waits longer than a day for approval is stored only if the webhook is set up.

GitHub does not say when a deployment is a rollback. To mark one, create the deployment with `{"rollback": true}` as its `payload`. Without the mark, a rollback counts as another deploy.

### Sending deploys from CI

Any CI or platform can send its deploys to the deploy webhook. On the Deploy webhook row, save a secret you choose and enable the connection. Then post one JSON body per production deploy, after it finishes:

```json
{
  "version": 1,
  "id": "run-4217",
  "repository": "acme/shop",
  "service": "web",
  "environment": "production",
  "commit_sha": "4f0c2a9d1e7b3a5c6d8e9f00112233445566778a",
  "status": "succeeded",
  "deployed_at": "2026-12-11T10:25:00Z",
  "rollback": false,
  "description": "Express checkout"
}
```

- `id`, `commit_sha`, `status` and `deployed_at` are required. `id` identifies the deploy within its repository and service, so a CI run number works.
- `commit_sha` is the full 40-character SHA, and `status` is `succeeded` or `failed`. A `failed` deploy is stored but not listed or counted.
- `repository` can be left out when Oarbeat tracks one repository. With several it is required.
- `service` is needed when one repository deploys more than one thing. Each service has its own history, so a rollback of `web` never marks a deploy of `api` as failed.
- `environment` can be left out. A deploy to any environment other than the one named on the row (`production` by default) is stored and ignored.
- `rollback` set to `true` marks the deploy as a rollback, which marks the deploy before it as failed.
- `description` can be left out. Oarbeat shows it on the page of a rollback.
- `version` is the version of this format, always `1`. It can be left out.

Sign the exact bytes of the body with HMAC-SHA256 and your secret, and send the result in the `X-Oarbeat-Signature` header as `sha256=<hex>`. In GitHub Actions, add this step after the deploy, with the address of your Oarbeat and the secret saved as repository secrets:

```yaml
- name: Tell Oarbeat about the deploy
  env:
    OARBEAT_URL: ${{ secrets.OARBEAT_URL }}
    OARBEAT_SECRET: ${{ secrets.OARBEAT_SECRET }}
    DEPLOY_ID: ${{ github.run_id }}-${{ github.run_attempt }}
  run: |
    BODY=$(printf '{"version":1,"id":"%s","repository":"%s","service":"web","commit_sha":"%s","status":"succeeded","deployed_at":"%s"}' \
      "$DEPLOY_ID" "$GITHUB_REPOSITORY" "$GITHUB_SHA" "$(date -u +%Y-%m-%dT%H:%M:%SZ)")
    SIG=$(printf '%s' "$BODY" | openssl dgst -sha256 -hmac "$OARBEAT_SECRET" | awk '{print $NF}')
    curl --fail-with-body -X POST "$OARBEAT_URL/webhooks/deploys" \
      -H "X-Oarbeat-Signature: sha256=$SIG" -H 'Content-Type: application/json' -d "$BODY"
```

Outside GitHub Actions, run the same lines after the command that deploys. With Fly, for example, save them as `tell-oarbeat.sh`, set the variables they read, and chain the two:

```sh
export DEPLOY_ID=$(date +%s) GITHUB_REPOSITORY=acme/shop GITHUB_SHA=$(git rev-parse HEAD)
fly deploy && sh tell-oarbeat.sh
```

Oarbeat answers with one of four status codes:

- `202`: the deploy is stored. A repeat of the same deploy and status is ignored.
- `401`: the signature is wrong or missing.
- `400`: the body is not JSON, a required field is missing or `deployed_at` is unreadable.
- `404`: the connection is missing or turned off.

A 202 means stored, not read. A deploy with a short commit SHA, a `status` or `version` other than those above, or a repository Oarbeat does not track stays stored as a failed event on the row. So does a deploy that names no repository when Oarbeat tracks several.

### When a deploy shows its pull requests

Oarbeat links a deploy to its commits seconds after it stores the deploy, whatever the source. The pull requests themselves arrive by the GitHub webhook or by the 15-minute poll. Without the GitHub webhook, a pull request merged just before a deploy can be missing from it for up to 15 minutes, and the deploy can show "No PRs linked" until then.

A pull request belongs to the first deploy that shipped it. When one repository deploys `api` and then `web` at the same commit, the pull requests show on the `api` deploy, and the `web` deploy shows "No PRs linked".

## Connecting Datadog

Datadog is optional, and incidents come only from it. On the Datadog row, enter an API key, an application key and a webhook token you choose. Then list the tags that mark a production alert, for example `env:prod`. An alert counts only when it carries all of them, and with no tags listed every alert counts. The site is `datadoghq.com` unless you enter another one Datadog lists, and changing it clears the saved keys unless you enter new ones with it.

Next, add a webhook in Datadog with the URL, the payload and the custom header shown on that row, and mention it in the monitors that should count. Datadog has no backfill: incidents start with the first alert the webhook receives.

Oarbeat links an incident to the latest deploy before it, whatever the service, within the correlation window set on the row (120 minutes by default). With several services, an incident in one can mark a deploy of another as failed.

## Connecting Jira

Jira is optional. Without it, coding time runs from the first commit to the PR being opened. With it, coding time starts when the issue moves to an in-progress status, if that is earlier. In progress lists the issues, and Flow shows the issue metrics.

Oarbeat links a pull request to an issue by the issue key in its branch name or title, for example `SHOP-904`. A pull request with no key of your project counts as one with no issue.

Enter the site URL (for example `https://acme.atlassian.net`), the project key, the account email and an API token on the Jira row. The site must be an `atlassian.net` address, and changing it clears the saved email and token unless you enter new ones with it. The in-progress statuses default to `In Progress`, so list yours if they differ. Then add a webhook in Jira settings with the URL shown on that row and the webhook secret you saved, for issue created and issue updated events. The Jira backfill reads every issue of the project updated since the date you choose, with its full history.

## Connecting Qlty

Qlty is optional. With it, Hotspots ranks files by lines changed times complexity, and Code health shows the smells, technical debt and complexity of the main branch over time. Oarbeat also lists the smells of the latest report, each with Qlty's message and a link to its lines on GitHub.

The Qlty CLI runs in your CI, and Oarbeat needs no Qlty account. After each main build, CI posts Qlty's output to the webhook URL on the Qlty row. Set up the row with a webhook token you choose, leave the branch empty for `main`, and enable it. There is nothing to poll and no backfill: the data starts with the first report.

### Sending the analysis from CI

The repository needs the Qlty CLI, which you install as the [Qlty docs](https://qlty.sh/docs) describe, and a `.qlty/qlty.toml`, which `qlty init` writes. In GitHub Actions, add this step to the main build, with the address of your Oarbeat and the webhook token saved as repository secrets:

```yaml
- name: Send the Qlty analysis to Oarbeat
  if: github.ref == 'refs/heads/main'
  continue-on-error: true
  env:
    OARBEAT_URL: ${{ secrets.OARBEAT_URL }}
    OARBEAT_TOKEN: ${{ secrets.OARBEAT_TOKEN }}
  run: |
    qlty metrics --all --json --quiet > metrics.json
    qlty smells --all --json --quiet > smells.json
    curl --fail-with-body "$OARBEAT_URL/webhooks/qlty" \
      -H "X-Oarbeat-Token: $OARBEAT_TOKEN" \
      --form-string "repository=$GITHUB_REPOSITORY" \
      --form-string "commit_sha=$GITHUB_SHA" \
      --form-string "branch=$GITHUB_REF_NAME" \
      --form-string "analyzed_at=$(git show -s --format=%cI HEAD)" \
      -F "metrics=@metrics.json" \
      -F "smells=@smells.json"
```

- Another CI runs the same three commands and fills `repository`, `commit_sha` and `branch` from its own variables. All four fields and both files are required.
- `repository` is the GitHub full name and must match one of the repositories on the GitHub connection, in any letter case. A report for another repository or another branch is stored and ignored.
- `analyzed_at` is the commit's date, so reports that arrive out of order still leave the newest commit's files and smells in place.
- `continue-on-error` keeps a failed post from failing the build.
- Oarbeat reads each file's cognitive complexity and lines of code from the metrics file. From the smells file it keeps, for each smell, the rule, the kind, the file, the line numbers, the effort minutes and Qlty's message.
- A message can name a function or a class from your code, as in "Function with high complexity (count = 42): call". Everyone who can sign in to your Oarbeat sees the messages on the smells page.
- The smells file also carries snippets of the code around each smell. Oarbeat discards them and stores no snippet.
- The smells page links each smell to its lines on GitHub at the report's commit, so a reader sees the code itself only with access to the repository there. The page lists only the latest report of each repository. The lists of older reports stay in the stored events, which are deleted after 90 days once processed. An event that fails stays stored.

Oarbeat answers with one of four status codes:

- `202`: the report is stored. A report repeated for the same repository and commit is ignored.
- `401`: the token is wrong or missing.
- `400`: the body is neither JSON nor a form with both files, a file is not Qlty's JSON, a form has no `branch`, or `repository`, `commit_sha` or `analyzed_at` is missing or unreadable.
- `404`: the Qlty connection is missing or turned off.

### Building the report yourself

A CI that already processes Qlty's output can post the report as JSON, version 1. This report carries counts only, so Oarbeat shows the tiles and Hotspots for it and lists no smells.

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

- `complexity` is the file's cognitive complexity, `lines` its lines of code, `smells` the number of Qlty smells in it and `debt_minutes` the sum of their effort minutes. A file with smells and no metrics has `complexity` and `lines` set to `null`.
- Each smell counts once, in the file of its `location.path`. Qlty reports a duplication once for each place it appears.
- `duplication_smells` is the number of duplication smells across the repository. They are included in the files' `smells`, so it is never more than their sum. A report with more is stored and fails processing.

A 202 means stored, not read: a report Oarbeat cannot read stays stored as a failed event.

```sh
curl -X POST "$OARBEAT_URL/webhooks/qlty" \
  -H "X-Oarbeat-Token: $OARBEAT_TOKEN" \
  -H 'Content-Type: application/json' \
  --data @report.json
```

## Hosting

Oarbeat runs on any host that gives it:

- One web process that is always on. It also polls the providers and runs the jobs, so it must not sleep when idle, and there must be only one.
- A PostgreSQL database, with its address in `DATABASE_URL`.
- `bin/rails db:migrate` on each release. The container runs its migrations when it starts.
- HTTPS that ends at the host's proxy, which passes `X-Forwarded-Proto` on. Oarbeat redirects HTTP to HTTPS on every path but `/up`.
- A health check on `/up`, which answers `200` when the app is running.

The GitHub OAuth app's callback URL is `https://<your host>/auth/github/callback`.

### Config vars

The app needs these to start and to run its jobs:

- `SECRET_KEY_BASE`: signs sessions and cookies.
- `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY` and `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT`: encrypt the provider tokens saved in Settings.
- `DATABASE_URL`: the PostgreSQL address. Heroku sets it for you.
- `SOLID_QUEUE_IN_PUMA=true`: starts Solid Queue inside Puma. The container sets it for you.
- `WEB_CONCURRENCY=0`: runs Puma in single mode, as one process that also runs the jobs. With `1`, Puma stops at boot with `uninitialized constant SolidQueue`. The container sets it for you.

These decide who can sign in:

- `GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET`: from the GitHub OAuth app.
- `ALLOWED_GITHUB_ORG` or `ALLOWED_GITHUB_TEAM`: who can sign in. The organization's login, or a team written as `<org>/<team-slug>`. With both set, the team is used. With neither set, nobody can sign in. Membership is checked at sign-in, which lasts a week. When someone leaves, remove them on GitHub, then sign them out in Settings, under Signed-in users.
- `ADMIN_GITHUB_LOGIN`: the GitHub login that becomes the first admin at sign-in. It does nothing once an admin exists, and you can unset it then.

These are optional:

- `TIME_ZONE`: the time zone that days and times are shown and counted in, for example `Europe/Rome`. The default is `UTC`. The app does not start with a name it does not know.
- `RAILS_LOG_LEVEL`: the lowest level of message the app logs, `info` by default.
- `RAILS_MAX_THREADS`: how many requests Puma serves at once, 3 by default. Requests and jobs share a pool of 12 database connections.
- `PORT`: the port Puma listens on, 3000 by default. The container uses `HTTP_PORT` instead.

The app does not start in production while `SECRET_KEY_BASE` or one of the three encryption values is unset, and the error names the missing one. Generate each of the four once with `openssl rand -hex 32` and keep it. If the encryption values change, the stored tokens become unreadable. In a checkout, `bin/rails secret` and `bin/rails db:encryption:init` print values too. Development and tests have built-in throwaway keys and need none of the four.

### Heroku

Oarbeat runs on one web dyno and one Heroku Postgres database. The release phase runs the migrations. The web dyno must be Basic or larger. An Eco dyno sleeps, and a sleeping dyno neither polls the providers nor answers webhooks in time.

Create the app and its database, set the config vars, push, then move the web dyno to Basic:

```sh
heroku create <app>
heroku addons:create heroku-postgresql:essential-0 -a <app>
heroku config:set SECRET_KEY_BASE="$(openssl rand -hex 32)" ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY="$(openssl rand -hex 32)" ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY="$(openssl rand -hex 32)" ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT="$(openssl rand -hex 32)" -a <app>
heroku config:set SOLID_QUEUE_IN_PUMA=true WEB_CONCURRENCY=0 GITHUB_CLIENT_ID=... GITHUB_CLIENT_SECRET=... ALLOWED_GITHUB_ORG=... ADMIN_GITHUB_LOGIN=... -a <app>
git push heroku main
heroku ps:type web=basic -a <app>
```

The release phase output shows the migrations running. Sign in once, then unset the admin login:

```sh
heroku config:unset ADMIN_GITHUB_LOGIN -a <app>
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

### Docker Compose

On a server of your own, [compose.yml](compose.yml) runs Oarbeat and PostgreSQL, and gets the HTTPS certificate from Let's Encrypt. The server needs Docker, a domain that points to it, and ports 80 and 443 open to the internet. If a proxy on the server already handles HTTPS, use [the image alone](#docker-fly-render-kubernetes-kamal).

Download the file and write the config vars to `.env` beside it, with your own values in the first five lines:

```sh
mkdir oarbeat && cd oarbeat
curl -fsSLO https://raw.githubusercontent.com/filippoliverani/oarbeat/main/compose.yml
(umask 077 && cat > .env) <<EOF
TLS_DOMAIN=oarbeat.example.com
GITHUB_CLIENT_ID=...
GITHUB_CLIENT_SECRET=...
ALLOWED_GITHUB_ORG=...
ADMIN_GITHUB_LOGIN=...
POSTGRES_PASSWORD=$(openssl rand -hex 32)
SECRET_KEY_BASE=$(openssl rand -hex 32)
ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=$(openssl rand -hex 32)
ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=$(openssl rand -hex 32)
ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=$(openssl rand -hex 32)
EOF
docker compose up -d
```

Keep a copy of `.env`. Without its encryption values, the provider tokens stored in the database are unreadable. Any other [config var](#config-vars) goes in the same file.

Open `https://<your domain>`. The first request takes a few seconds, while the certificate is issued. If the page does not load, `docker compose logs oarbeat` shows why.

To update to the latest release, read [Upgrading an existing install](#upgrading-an-existing-install), then run:

```sh
docker compose pull
docker compose up -d
```

### Docker (Fly, Render, Kubernetes, Kamal)

Each release is published as `ghcr.io/filippoliverani/oarbeat`, for amd64 and arm64. `latest` is the newest release, and a version such as `1.0.0` stays on that one. Run the image with the config vars above:

```sh
docker run -d --name oarbeat -p 3000:80 \
  -e DATABASE_URL=... -e SECRET_KEY_BASE=... \
  -e ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=... \
  -e ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=... \
  -e ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=... \
  -e GITHUB_CLIENT_ID=... -e GITHUB_CLIENT_SECRET=... \
  -e ALLOWED_GITHUB_ORG=... -e ADMIN_GITHUB_LOGIN=... \
  ghcr.io/filippoliverani/oarbeat:latest
```

Generate `SECRET_KEY_BASE` and the three encryption values once, as [Config vars](#config-vars) describes, and pass the same ones every time you start a container.

The container prepares the database when it starts. It listens on port 80 through Thruster, a small proxy that compresses and caches the assets in front of Puma. If your host expects another port, set `HTTP_PORT`. `PORT` has no effect in the container. Run one container only, because the jobs run inside it.

Check that it is up and that jobs run. The first command prints `200`, and the second lists `Supervisor(async)`:

```sh
curl -s -o /dev/null -w '%{http_code}\n' localhost:3000/up
docker exec oarbeat bin/rails runner 'puts SolidQueue::Process.pluck(:kind).sort'
```

Every other path redirects to HTTPS, so open the app through your host's HTTPS address.

### Checking an install

Save a GitHub token and webhook secret in Settings and enable the connection. Then send a signed test delivery, with `SECRET` set to that webhook secret. It returns `202`, and the GitHub row's "events in the last 24 hours" grows by one:

```sh
BODY='{"zen":"test"}'
SIG=$(printf '%s' "$BODY" | openssl dgst -sha256 -hmac "$SECRET" | awk '{print $NF}')
curl -i -X POST https://<your host>/webhooks/github \
  -H "X-GitHub-Event: ping" -H "X-GitHub-Delivery: $(uuidgen)" \
  -H "X-Hub-Signature-256: sha256=$SIG" -H "Content-Type: application/json" -d "$BODY"
```

Check that HTTP redirects to HTTPS. The first command shows a `301` and a `location: https://` line, and the second prints the `strict-transport-security` header:

```sh
curl -sI http://<your host>/ | grep -iE '^(HTTP|location)'
curl -sI https://<your host>/ | grep -i strict-transport-security
```

## Upgrading an existing install

Some data only exists from the version that started collecting it. "Reprocess all events" covers only the events stored in the last 90 days. For older records, run the provider's backfill from a date that covers them. After upgrading from an earlier version:

- Secrets as config vars: the app no longer reads `config/credentials.yml.enc`. Before you deploy this version, while the earlier one is still checked out, run `bin/rails credentials:show` with your `config/master.key` in place and set four config vars from its output. `secret_key_base` goes to `SECRET_KEY_BASE`. If your host already sets that var, keep its value. Under `active_record_encryption`, `primary_key` goes to `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `deterministic_key` to `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY` and `key_derivation_salt` to `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT`. With the same values, the stored provider tokens stay readable.
- Admins: an install from before admins existed has none, so Settings answers 404 to everyone. Set `ADMIN_GITHUB_LOGIN` to your GitHub login, sign out and sign in again. Syncs and webhooks keep working in the meantime.
- Jira and Datadog sites: the Jira site must be an `atlassian.net` address, and the Datadog site must be one Datadog lists. A saved connection with any other site stops syncing, and "Test connection" shows the reason. Correct the site in Settings and enter the credentials again, because changing the site clears them.
- Heroku environment: the Environment setting on the Heroku row is gone, and every release of the listed apps that ships code or rolls back is a production deploy. If you had set it to anything but `production`, press "Reprocess all events" on the Heroku row to store those deploys as production.
- Deploys stored while the upgrade was running can be missing their app and repository. "Reprocess all events" on the Heroku row fills them in.
- CI results: open pull requests stored before CI results existed show none until GitHub reports a change to them. Press "Reprocess all events" on the GitHub row to store their head commit, and the next poll fetches their CI results.
- Jira issue keys: pull requests stored before the Jira project key was set keep the issue key guessed from their branch name or title. Press "Reprocess all events" on the GitHub row to link them to the project's issues.
- Jira status history: issues stored before status history existed have none. Press "Reprocess all events" on the Jira row to fill it from the stored history, without any request to Jira.
- Hotspots on open pull requests: open pull requests stored before their files were fetched show "No file data yet" on In progress until their next push. Run the GitHub backfill again to fetch them now.
- 14-day churn and PR labels: pull requests stored before these existed have neither. Run the GitHub backfill again to fetch their file stats, and press "Reprocess all events" on the GitHub row to fill their labels and classify them with your attribution rules.
- Smells list: a CI that posts the report as JSON sends counts only, so Oarbeat lists no smells for it. Send Qlty's own files instead, with the step in [Sending the analysis from CI](#sending-the-analysis-from-ci).

## Contributing

Run `bin/ci` before you open a pull request. It runs the linters, the security scans and the tests, and it passes only when every step does. Nine of the tools are separate programs, which the gate skips when they are missing and GitHub's CI always runs. Install them with `brew install trufflehog shellcheck hadolint actionlint zizmor biome qltysh/tap/qlty` and `npm install -g @herb-tools/linter jscpd`. [AGENTS.md](AGENTS.md) describes how the code is laid out and the rules it follows, such as storing every provider payload as an event before reading it.

The promo site in `site/` quotes lines of this README, and its build fails when one of them changes. After you edit the README or the site, build the site and run its tests. CI does this with Node 26:

```sh
cd site
npm ci
npm run build
node --test *.test.mjs
```

If the build names a line that the README lacks, update `site/facts.mjs`. To see the page while you work on it, run `npm run dev`.

To publish a release, push a version tag such as `v1.0.0`. The Release workflow builds the image and pushes it to the GitHub container registry.

To report a vulnerability, follow [SECURITY.md](SECURITY.md) and do not open a public issue.

## License

Oarbeat is released under the [MIT License](LICENSE).
