# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_23_100000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "analyzed_files", force: :cascade do |t|
    t.string "repository", null: false
    t.string "path", null: false
    t.integer "complexity"
    t.integer "lines"
    t.integer "smells", default: 0, null: false
    t.integer "debt_minutes", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository", "path"], name: "index_analyzed_files_on_repository_and_path", unique: true
  end

  create_table "annotations", force: :cascade do |t|
    t.date "occurred_on", null: false
    t.string "label", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["occurred_on"], name: "index_annotations_on_occurred_on"
  end

  create_table "attribution_rules", force: :cascade do |t|
    t.string "matcher", null: false
    t.string "pattern", null: false
    t.integer "attribution", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "code_analysis_runs", force: :cascade do |t|
    t.string "repository", null: false
    t.string "commit_sha", null: false
    t.integer "files_count", default: 0, null: false
    t.integer "smells_count", default: 0, null: false
    t.integer "duplication_smells_count", default: 0, null: false
    t.integer "debt_minutes", default: 0, null: false
    t.integer "complexity", default: 0, null: false
    t.integer "lines", default: 0, null: false
    t.datetime "analyzed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["repository", "analyzed_at"], name: "index_code_analysis_runs_on_repository_and_analyzed_at"
    t.index ["repository", "commit_sha"], name: "index_code_analysis_runs_on_repository_and_commit_sha", unique: true
  end

  create_table "code_smells", force: :cascade do |t|
    t.bigint "code_analysis_run_id", null: false
    t.string "path", null: false
    t.integer "start_line", null: false
    t.integer "end_line", null: false
    t.string "rule", null: false
    t.string "category", null: false
    t.integer "debt_minutes", null: false
    t.text "message", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code_analysis_run_id"], name: "index_code_smells_on_code_analysis_run_id"
  end

  create_table "commit_checks", force: :cascade do |t|
    t.string "sha", null: false
    t.string "kind", null: false
    t.string "name", null: false
    t.string "state", null: false
    t.string "external_id"
    t.datetime "reported_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sha", "kind", "name"], name: "index_commit_checks_on_sha_and_kind_and_name", unique: true
  end

  create_table "commits", force: :cascade do |t|
    t.string "sha", null: false
    t.bigint "pull_request_id"
    t.bigint "deployment_id"
    t.string "author"
    t.text "message"
    t.datetime "authored_at"
    t.integer "attribution", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["authored_at"], name: "index_commits_on_authored_at"
    t.index ["deployment_id"], name: "index_commits_on_deployment_id"
    t.index ["pull_request_id"], name: "index_commits_on_pull_request_id"
    t.index ["sha"], name: "index_commits_on_sha", unique: true
  end

  create_table "deployments", force: :cascade do |t|
    t.string "external_id", null: false
    t.string "environment", default: "production", null: false
    t.integer "version"
    t.string "commit_sha"
    t.string "status"
    t.boolean "is_rollback", default: false, null: false
    t.string "description"
    t.datetime "deployed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source"
    t.string "service"
    t.string "repository"
    t.index ["commit_sha"], name: "index_deployments_on_commit_sha"
    t.index ["deployed_at"], name: "index_deployments_on_deployed_at"
    t.index ["external_id"], name: "index_deployments_on_external_id", unique: true
  end

  create_table "incidents", force: :cascade do |t|
    t.string "external_id", null: false
    t.string "monitor_id"
    t.string "monitor_name"
    t.string "severity"
    t.string "status"
    t.datetime "triggered_at"
    t.datetime "resolved_at"
    t.bigint "deployment_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deployment_id"], name: "index_incidents_on_deployment_id"
    t.index ["external_id"], name: "index_incidents_on_external_id", unique: true
    t.index ["monitor_id"], name: "index_incidents_on_monitor_id"
    t.index ["triggered_at"], name: "index_incidents_on_triggered_at"
  end

  create_table "issue_status_changes", force: :cascade do |t|
    t.bigint "issue_id", null: false
    t.string "external_id", null: false
    t.string "from_status"
    t.string "to_status", null: false
    t.datetime "changed_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issue_id", "changed_at"], name: "index_issue_status_changes_on_issue_id_and_changed_at"
    t.index ["issue_id", "external_id"], name: "index_issue_status_changes_on_issue_id_and_external_id", unique: true
  end

  create_table "issues", force: :cascade do |t|
    t.string "external_id", null: false
    t.string "issue_type"
    t.string "status"
    t.string "title"
    t.string "assignee"
    t.string "assignee_account_id"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignee_account_id"], name: "index_issues_on_assignee_account_id"
    t.index ["external_id"], name: "index_issues_on_external_id", unique: true
  end

  create_table "jira_identities", force: :cascade do |t|
    t.string "account_id", null: false
    t.string "display_name"
    t.string "github_login"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_jira_identities_on_account_id", unique: true
    t.index ["github_login"], name: "index_jira_identities_on_github_login"
  end

  create_table "pr_reviews", force: :cascade do |t|
    t.string "external_id", null: false
    t.bigint "pull_request_id", null: false
    t.string "reviewer"
    t.string "state"
    t.string "commit_sha"
    t.datetime "submitted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_pr_reviews_on_external_id", unique: true
    t.index ["pull_request_id"], name: "index_pr_reviews_on_pull_request_id"
    t.index ["reviewer"], name: "index_pr_reviews_on_reviewer"
    t.index ["submitted_at"], name: "index_pr_reviews_on_submitted_at"
  end

  create_table "provider_connections", force: :cascade do |t|
    t.string "provider", null: false
    t.boolean "enabled", default: false, null: false
    t.text "credentials"
    t.jsonb "settings", default: {}, null: false
    t.datetime "last_synced_at"
    t.text "last_sync_error"
    t.datetime "last_sync_error_at"
    t.datetime "backfill_started_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider"], name: "index_provider_connections_on_provider", unique: true
  end

  create_table "provider_events", force: :cascade do |t|
    t.string "provider", null: false
    t.string "event_type", null: false
    t.string "external_id", null: false
    t.jsonb "payload", null: false
    t.datetime "occurred_at", null: false
    t.datetime "processed_at"
    t.text "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_provider_events_on_created_at"
    t.index ["provider", "external_id"], name: "index_provider_events_on_provider_and_external_id", unique: true
    t.index ["provider", "processed_at"], name: "index_provider_events_on_provider_and_processed_at"
  end

  create_table "pull_request_files", force: :cascade do |t|
    t.bigint "pull_request_id", null: false
    t.string "path", null: false
    t.integer "additions", default: 0, null: false
    t.integer "deletions", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["path"], name: "index_pull_request_files_on_path"
    t.index ["pull_request_id", "path"], name: "index_pull_request_files_on_pull_request_id_and_path", unique: true
  end

  create_table "pull_requests", force: :cascade do |t|
    t.string "external_id", null: false
    t.integer "number"
    t.string "title"
    t.string "author"
    t.string "state"
    t.string "head_branch"
    t.string "merge_commit_sha"
    t.integer "additions"
    t.integer "deletions"
    t.integer "changed_files"
    t.boolean "draft", default: false, null: false
    t.integer "review_cycles", default: 0, null: false
    t.string "jira_issue_key"
    t.integer "attribution", default: 0, null: false
    t.datetime "opened_at"
    t.datetime "first_reviewed_at"
    t.datetime "first_commit_at"
    t.datetime "merged_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "labels", default: [], null: false
    t.string "head_sha"
    t.datetime "head_pushed_at"
    t.string "repository"
    t.index ["author"], name: "index_pull_requests_on_author"
    t.index ["external_id"], name: "index_pull_requests_on_external_id", unique: true
    t.index ["head_sha"], name: "index_pull_requests_on_head_sha"
    t.index ["jira_issue_key"], name: "index_pull_requests_on_jira_issue_key"
    t.index ["merge_commit_sha"], name: "index_pull_requests_on_merge_commit_sha"
    t.index ["merged_at"], name: "index_pull_requests_on_merged_at"
    t.index ["number"], name: "index_pull_requests_on_number"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.binary "payload", null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "github_uid", null: false
    t.string "github_login", null: false
    t.string "name"
    t.string "avatar_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role", default: "member", null: false
    t.boolean "steward", default: false, null: false
    t.boolean "admin", default: false, null: false
    t.index ["github_uid"], name: "index_users_on_github_uid", unique: true
    t.check_constraint "role::text = ANY (ARRAY['member'::character varying, 'steward'::character varying]::text[])", name: "users_role_check"
  end

  add_foreign_key "code_smells", "code_analysis_runs", on_delete: :cascade
  add_foreign_key "commits", "deployments"
  add_foreign_key "commits", "pull_requests"
  add_foreign_key "incidents", "deployments"
  add_foreign_key "issue_status_changes", "issues", on_delete: :cascade
  add_foreign_key "pr_reviews", "pull_requests"
  add_foreign_key "pull_request_files", "pull_requests"
  add_foreign_key "sessions", "users"
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
end
