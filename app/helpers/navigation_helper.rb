# frozen_string_literal: true

module NavigationHelper
  Link = Data.define(:key, :label, :description, :path, :current)
  Page = Data.define(:key, :label, :controllers, :steward_only, :description) do
    def link(path:, controller:)
      Link.new(key:, label:, description:, path:, current: controllers.include?(controller))
    end
  end

  NAV_LINK_CLASS = 'inline-flex min-h-11 items-center text-sm font-medium hover:text-accent lg:min-h-0 ' \
                   'aria-[current=page]:text-accent aria-[current=page]:underline ' \
                   'aria-[current=page]:decoration-2 aria-[current=page]:underline-offset-8'

  PAGES = [
    Page.new(key: :delivery, label: 'Delivery', controllers: %w[dashboard], steward_only: false,
             description: 'How often the team deploys, lead time for changes, change failure rate, ' \
                          'time to restore and rework rate.'),
    Page.new(key: :flow, label: 'Flow', controllers: %w[flow], steward_only: false,
             description: 'Cycle time split into coding, pickup, review and deploy, ' \
                          'with the slowest pull requests in each stage, and merge frequency.'),
    Page.new(key: :code_health, label: 'Code health', controllers: %w[code_health hotspots], steward_only: false,
             description: 'Pull request size, 14-day churn and the split of merged pull requests by attribution: ' \
                          'human, AI-assisted or agent.'),
    Page.new(key: :deployments, label: 'Deploys', controllers: %w[deployments], steward_only: false,
             description: 'Every production deploy by day, with what it shipped and whether it failed.'),
    Page.new(key: :in_progress, label: 'In progress', controllers: %w[in_progress], steward_only: false,
             description: 'The issues in progress with their pull requests, each with its state and CI result, ' \
                          'and the largest open pull requests.'),
    Page.new(key: :people, label: 'People', controllers: %w[people], steward_only: true,
             description: 'Everyone side by side: pull requests, reviews, cycle time, size, churn and attribution.')
  ].freeze

  def app_pages(query = {})
    PAGES.reject { it.steward_only && !contributor_metrics? }.map do |page|
      page.link(path: public_send(:"#{page.key}_path", query), controller: controller_path)
    end
  end
end
