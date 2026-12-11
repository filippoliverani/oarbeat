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
| `datadog/monitor_triggered.json`, `datadog/monitor_recovered.json`, `datadog/monitor_warn.json` | The custom payload Oarbeat asks for (plan M3 Step 2), built from the template variables at https://docs.datadoghq.com/integrations/webhooks/. `$TAGS` separates tags with a comma and a space; `$DATE` is epoch milliseconds |
| `jira/issue_created.json`, `jira/issue_updated_in_progress.json`, `jira/issue_updated_done.json` | https://developer.atlassian.com/cloud/jira/platform/webhooks/ (envelope, `changelog.items`); issue fields and `fields.assignee.accountId` from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-get |
| `jira/issue_polled.json` | Poller envelope (plan M4 Step 1); issue from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issue-search/#api-rest-api-3-search-jql-get, histories from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-changelog-get |
| `qlty/report.json` | The payload Oarbeat asks for (plan 2026-12-11-rubycritic-code-analysis, Design); per-file values as Qlty CLI 0.680.0 reports them in `qlty metrics --json` and `qlty smells --json` |
