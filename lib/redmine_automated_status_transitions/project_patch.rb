# frozen_string_literal: true

module RedmineAutomatedStatusTransitions
  # Deleting a project deletes its rules. Rules for every project stay.
  module ProjectPatch
    extend ActiveSupport::Concern

    included do
      has_many :status_automation_rules, dependent: :delete_all
    end
  end
end
