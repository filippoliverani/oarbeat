# Provider fixtures

Payloads authored from each provider's public documentation, not recorded from a live account. Each file lists the page its shape comes from. A shape that turns out wrong at the manual acceptance is fixed here and in the normalizer that reads it.

| File | Source |
| --- | --- |
| `github/ping.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#ping |
| `github/pull_request_opened.json`, `github/pull_request_merged.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#pull_request |
| `github/pull_request_review_submitted.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#pull_request_review |
| `github/pull_request_commits.json` | Poller envelope; commits from https://docs.github.com/en/rest/pulls/pulls#list-commits-on-a-pull-request |
| `github/deployment_commits.json` | Poller envelope; commits from https://docs.github.com/en/rest/commits/commits#compare-two-commits |
| `github/check_run_completed.json` | Envelope from https://docs.github.com/en/webhooks/webhook-events-and-payloads#check_run; the `check_run` object's fields are assumed from the REST `CheckRun` schema at https://docs.github.com/en/rest/checks/runs#get-a-check-run, because the webhook page names the object and not its fields |
| `github/status_failure.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#status |
| `github/commit_checks_polled.json` | Poller envelope; check runs from https://docs.github.com/en/rest/checks/runs#list-check-runs-for-a-git-reference, statuses from https://docs.github.com/en/rest/commits/statuses#get-the-combined-status-for-a-specific-reference |
| `github/deployment.json` | https://docs.github.com/en/rest/deployments/deployments#list-deployments, checked against public repositories on 2026-12-22 |
| `github/deployment_statuses.json` | https://docs.github.com/en/rest/deployments/statuses#list-deployment-statuses, checked against public repositories on 2026-12-22 |
| `github/deployment_status_webhook.json` | https://docs.github.com/en/webhooks/webhook-events-and-payloads#deployment_status |
| `heroku/release_create.json`, `heroku/release_update_succeeded.json`, `heroku/release_promote.json`, `heroku/release_rollback.json`, `heroku/release_config_change.json` | Envelope from https://devcenter.heroku.com/articles/app-webhooks; release from https://devcenter.heroku.com/articles/platform-api-reference#release. The `Promote ` description of `release_promote.json` is unconfirmed |
| `heroku/release_polled.json` | Poller envelope; release from https://devcenter.heroku.com/articles/platform-api-reference#release |
| `datadog/monitor_triggered.json`, `datadog/monitor_recovered.json`, `datadog/monitor_warn.json` | The custom payload Oarbeat asks for, built from the template variables at https://docs.datadoghq.com/integrations/webhooks/. `$TAGS` separates tags with a comma and a space; `$DATE` is epoch milliseconds |
| `jira/issue_created.json`, `jira/issue_updated_in_progress.json`, `jira/issue_updated_done.json` | https://developer.atlassian.com/cloud/jira/platform/webhooks/ (envelope, `changelog.items`); issue fields and `fields.assignee.accountId` from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-get |
| `jira/issue_polled.json` | Poller envelope; issue from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issue-search/#api-rest-api-3-search-jql-get, histories from https://developer.atlassian.com/cloud/jira/platform/rest/v3/api-group-issues/#api-rest-api-3-issue-issueidorkey-changelog-get |
| `qlty/report.json` | The payload Oarbeat asks for; per-file values as Qlty CLI 0.680.0 reports them in `qlty metrics --json` and `qlty smells --json` |
| `qlty/metrics.json`, `qlty/smells.json` | Written by hand in the shape Qlty CLI 0.682.1 printed for `qlty metrics --all --json --quiet` and `qlty smells --all --json --quiet` on a scratch repository on 2026-12-23. Paths, numbers, messages and snippets are invented |
