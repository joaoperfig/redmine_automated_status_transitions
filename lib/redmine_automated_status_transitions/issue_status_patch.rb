# frozen_string_literal: true

module RedmineAutomatedStatusTransitions
  # Deleting a status deletes the rules that start or end with it.
  module IssueStatusPatch
    extend ActiveSupport::Concern

    included do
      has_many :status_automation_rules_from, class_name: 'StatusAutomationRule',
               foreign_key: 'old_status_id', dependent: :delete_all
      has_many :status_automation_rules_to, class_name: 'StatusAutomationRule',
               foreign_key: 'new_status_id', dependent: :delete_all
    end
  end
end
