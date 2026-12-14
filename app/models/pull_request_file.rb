# frozen_string_literal: true

class PullRequestFile < ApplicationRecord
  # PostgreSQL regexes for files that hold no application logic, by kind. Hotspots leaves every kind out.
  NON_CODE_PATHS = {
    generated: '(^|/)(vendor/|app/assets/builds/|[^/]+\.lock$|package-lock\.json$|pnpm-lock\.yaml$|' \
               '[^/]+\.min\.(js|css)$|db/(schema\.rb|schema_cache\.yml|[^/]+\.sql)$)',
    test: '(^|/)(spec|tests?|__tests__|__snapshots__|[^/]*cassettes|load_tests?)/|[._](spec|test)\.[^/]+$|\.snap$',
    configuration: '(^|/)(\.|bin/|config/(locales/|[^/]+\.ya?ml$))|' \
                   '(^|/)(Gemfile|Procfile[^/]*|Dockerfile[^/]*|docker-compose[^/]*|package\.json|app\.json|' \
                   '[^/]+\.config\.[cm]?[jt]s|[^/]+\.(toml|pem))$',
    documentation: '(^|/)docs?/|\.(md|mdx|markdown|rdoc|txt)$',
    data: '\.(csv|tsv)$',
    media: '\.(svg|png|jpe?g|gif|webp|ico|woff2?|ttf|otf|eot)$',
    one_off: '(^|/)(db/migrate|lib/tasks/temporary)/'
  }.freeze

  belongs_to :pull_request

  scope :excluding_non_code, lambda {
    NON_CODE_PATHS.values.reduce(all) { |files, pattern| files.where.not('pull_request_files.path ~ ?', pattern) }
  }
end
