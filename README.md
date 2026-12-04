# README

<img src="public/icon.png" alt="Oarbeat icon" width="128">

## Deploying to Heroku

Oarbeat runs on one web dyno and one Heroku Postgres database. Solid Queue runs inside Puma on that dyno, and the release phase runs the migrations.

The web dyno must be Basic or larger. An Eco dyno sleeps, and a sleeping dyno neither polls the providers nor answers webhooks in time.

The GitHub OAuth app's callback URL is `https://<app>.herokuapp.com/auth/github/callback`.

### Config vars

- `RAILS_MASTER_KEY`: the content of `config/master.key`. The credentials themselves stay in `config/credentials.yml.enc`.
- `SOLID_QUEUE_IN_PUMA=true`: starts Solid Queue inside Puma.
- `WEB_CONCURRENCY=0`: 0 runs Puma in single mode. Solid Queue runs inside that one process and does not start with 1 or more workers.
- `GITHUB_CLIENT_ID` and `GITHUB_CLIENT_SECRET`: from the GitHub OAuth app.
- `ALLOWED_GITHUB_ORG` or `ALLOWED_GITHUB_TEAM`: who can sign in. The organisation's login, or a team written as `<org>/<team-slug>`. With neither set, nobody can sign in.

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
