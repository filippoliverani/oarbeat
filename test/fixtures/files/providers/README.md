# Provider fixtures

Payloads authored from each provider's public documentation, not recorded from a live account. Each file lists the page its shape comes from. A shape that turns out wrong at the manual acceptance is fixed here and in the normalizer that reads it.

| File | Source |
| --- | --- |
| `github/ping.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#ping |
| `github/pull_request_opened.json`, `github/pull_request_merged.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#pull_request |
| `github/pull_request_review_submitted.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#pull_request_review |
| `github/pull_request_commits.json` | Poller envelope (plan M2a Step 3); commits from https://docs.github.com/en/rest/pulls/pulls#list-commits-on-a-pull-request |
| `github/deployment_commits.json` | Poller envelope (plan M2a Step 3); commits from https://docs.github.com/en/rest/commits/commits#compare-two-commits |
| `heroku/release_create.json`, `heroku/release_update_succeeded.json`, `heroku/release_promote.json`, `heroku/release_rollback.json`, `heroku/release_config_change.json` | Envelope from https://devcenter.heroku.com/articles/app-webhooks; release from https://devcenter.heroku.com/articles/platform-api-reference#release. The `Promote ` description of `release_promote.json` is unconfirmed (plan Open question 24) |
| `heroku/release_polled.json` | Poller envelope (plan M2a Step 4); release from https://devcenter.heroku.com/articles/platform-api-reference#release |
