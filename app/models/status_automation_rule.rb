# frozen_string_literal: true

# One line of Administration -> Status Automations: when an issue of +project+
# and +tracker+ in +old_status+ is updated as +trigger_event+ describes, by
# +actor+, move it to +new_status+.
# RedmineAutomatedStatusTransitions::RuleRunner applies them.
class StatusAutomationRule < ApplicationRecord
  include Redmine::SafeAttributes

  TRIGGER_EVENTS = %w[note_added file_added assignee_changed any_update].freeze
  # The actors that need a list of roles.
  ROLE_ACTORS = %w[roles not_roles].freeze
  ACTORS = (%w[anyone author not_author assignee not_assignee] + ROLE_ACTORS).freeze

  # The checkboxes of the form, in the order they are shown.
  OPTIONS = %w[
    override_workflow override_permissions override_user_status
    include_private_notes skip_same_user
  ].freeze

  belongs_to :project, optional: true
  belongs_to :tracker, optional: true
  belongs_to :old_status, class_name: 'IssueStatus', optional: true
  belongs_to :new_status, class_name: 'IssueStatus', optional: true

  acts_as_positioned

  attribute :trigger_event, default: 'note_added'
  attribute :actor, default: 'anyone'
  # A column and not a join table, so that a refused change is not saved: Rails
  # writes to a join table on assignment, before validating.
  serialize :role_ids, type: Array, coder: JSON

  before_validation do
    self.role_ids = [] unless role_actor?
    self.include_subprojects = false unless project_id
  end

  validates :old_status, :new_status, presence: true
  validates :project, presence: true, if: :project_id?
  validates :tracker, presence: true, if: :tracker_id?
  validates :trigger_event, inclusion: { in: TRIGGER_EVENTS }
  validates :actor, inclusion: { in: ACTORS }
  validate :validate_statuses_differ, :validate_roles_present

  scope :sorted, -> { order(:position, :id) }
  scope :active, -> { where(active: true) }
  scope :covering, lambda { |project|
    where(project_id: [nil, project.id]).
      or(where(project_id: project.ancestors.ids, include_subprojects: true))
  }

  safe_attributes 'project_id', 'include_subprojects', 'tracker_id', 'old_status_id',
                  'new_status_id', 'trigger_event', 'actor', 'role_ids', 'active', 'position',
                  *OPTIONS

  def role_ids=(ids)
    super(Array(ids).map(&:to_i).reject(&:zero?).uniq)
  end

  def roles
    Role.where(id: role_ids).sorted
  end

  def role_actor?
    ROLE_ACTORS.include?(actor)
  end

  def enabled_options
    OPTIONS.select { |option| self[option] }
  end

  # Why the rule can never apply, whoever updates the issue: :tracker when no
  # project it covers uses its tracker, :statuses when no tracker it covers uses
  # both statuses in its workflow (see RuleRunner#valid_transition?).
  def problem
    trackers = project_trackers.to_a
    trackers.select! { |t| t.id == tracker_id } if tracker_id
    return :tracker if trackers.empty?

    :statuses if trackers.none? { |t| ([old_status_id, new_status_id] - t.issue_status_ids).empty? }
  end

  private

  def project_trackers
    return Tracker.all unless project
    return project.trackers unless include_subprojects?

    project.self_and_descendants.preload(:trackers).flat_map(&:trackers).uniq
  end

  def validate_statuses_differ
    return if new_status_id.nil? || new_status_id != old_status_id

    errors.add(:new_status, l(:error_status_automation_same_status))
  end

  def validate_roles_present
    return if !role_actor? || role_ids.any?

    errors.add(:base, "#{l(:label_role_plural)} #{l('activerecord.errors.messages.blank')}")
  end
end
