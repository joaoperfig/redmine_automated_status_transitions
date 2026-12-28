# frozen_string_literal: true

module RedmineAutomatedStatusTransitions
  # On the model rather than on a controller hook, so that every way of updating
  # an issue counts: the edit form, bulk edit, the API, email replies, and
  # plugins that save the issue themselves.
  module IssuePatch
    extend ActiveSupport::Concern

    included do
      # First, so that core's own before_save callbacks (closing date, done
      # ratio, closing duplicates) see the final status. The journal is only
      # written after the save, so the change is recorded in the same history
      # entry as the update that triggered it.
      before_save :apply_status_automations, prepend: true
    end

    private

    def apply_status_automations
      RuleRunner.new(self).run
    end
  end
end
