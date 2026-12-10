# frozen_string_literal: true

module Settings
  class AttributionRulesController < ApplicationController
    PREVIEW_SIZE = 200

    before_action :require_steward, only: %i[create update destroy move]
    before_action :set_rule, only: %i[update destroy move]

    def index
      @rules = AttributionRule.ordered.to_a
      @new_rule = AttributionRule.new
      @match_counts = match_counts
    end

    def create
      @new_rule = AttributionRule.new(rule_params.merge(position: AttributionRule.next_position))
      return reclassify_and_return(t('.created')) if @new_rule.save

      @rules = AttributionRule.ordered.to_a
      render_index
    end

    def update
      return reclassify_and_return(t('.updated')) if @rule.update(rule_params)

      @rules = AttributionRule.ordered.map { it == @rule ? @rule : it }
      @new_rule = AttributionRule.new
      render_index
    end

    def destroy
      @rule.destroy!
      reclassify_and_return(t('.deleted'))
    end

    def move
      @rule.move(params[:direction] == 'up' ? :up : :down)
      reclassify_and_return(t('.moved'))
    end

    private

    def set_rule
      @rule = AttributionRule.find(params.expect(:id))
    end

    def rule_params
      params.expect(attribution_rule: %i[matcher pattern attribution])
    end

    def reclassify_and_return(notice)
      ReclassifyAttributionJob.perform_later
      redirect_to settings_attribution_rules_path, notice:, status: :see_other
    end

    def render_index
      @match_counts = match_counts
      render :index, status: :unprocessable_content
    end

    def match_counts
      return {} unless contributor_metrics?

      last_merged = PullRequest.merged.includes(:commits).order(merged_at: :desc).limit(PREVIEW_SIZE).to_a
      saved_rules = AttributionRule.ordered.to_a
      classifier = AttributionClassifier.new(rules: saved_rules)
      saved_rules.to_h { [it.id, classifier.match_count(it, last_merged)] }
    end
  end
end
