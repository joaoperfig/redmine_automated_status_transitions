# frozen_string_literal: true

# One line of Administration -> Status Automations: when an issue of +tracker+
# in +old_status+ is updated as +trigger_event+ describes, by +actor+, move it
# to +new_status+. RedmineAutomatedStatusTransitions::RuleRunner applies them.
class StatusAutomationRule < ApplicationRecord
  include Redmine::SafeAttributes

  TRIGGER_EVENTS = %w[note_added file_added assignee_changed any_update].freeze
  ACTORS = %w[anyone author not_author assignee not_assignee].freeze

  # The checkboxes of the form, in the order they are shown.
  OPTIONS = %w[
    override_workflow override_permissions override_user_status
    include_private_notes skip_same_user skip_exempt_roles
  ].freeze

  belongs_to :tracker, optional: true
  belongs_to :old_status, class_name: 'IssueStatus', optional: true
  belongs_to :new_status, class_name: 'IssueStatus', optional: true

  acts_as_positioned

  attribute :trigger_event, default: 'note_added'
  attribute :actor, default: 'anyone'

  validates :old_status, :new_status, presence: true
  validates :tracker, presence: true, if: :tracker_id?
  validates :trigger_event, inclusion: { in: TRIGGER_EVENTS }
  validates :actor, inclusion: { in: ACTORS }
  validate :validate_statuses_differ

  scope :sorted, -> { order(:position, :id) }
  scope :active, -> { where(active: true) }

  safe_attributes 'tracker_id', 'old_status_id', 'new_status_id', 'trigger_event', 'actor',
                  'active', 'position', *OPTIONS

  def enabled_options
    OPTIONS.select { |option| self[option] }
  end

  # False when no tracker the rule covers uses both statuses in its workflow.
  # Such a rule never applies: see RuleRunner#transition_possible?.
  def usable?
    trackers = tracker ? [tracker] : Tracker.all
    trackers.any? { |t| ([old_status_id, new_status_id] - t.issue_status_ids).empty? }
  end

  private

  def validate_statuses_differ
    return if new_status_id.nil? || new_status_id != old_status_id

    errors.add(:new_status, l(:error_status_automation_same_status))
  end
end
