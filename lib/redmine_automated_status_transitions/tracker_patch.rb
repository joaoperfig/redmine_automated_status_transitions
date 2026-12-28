# frozen_string_literal: true

module RedmineAutomatedStatusTransitions
  # Deleting a tracker deletes its rules. Rules for every tracker stay.
  module TrackerPatch
    extend ActiveSupport::Concern

    included do
      has_many :status_automation_rules, dependent: :delete_all
    end
  end
end
