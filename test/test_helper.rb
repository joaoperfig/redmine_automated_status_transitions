# frozen_string_literal: true

require File.expand_path('../../../test/test_helper', __dir__)

module StatusAutomationTestHelper
  # Statuses, trackers, roles and users from Redmine's own fixtures.
  NEW = 1
  IN_PROGRESS = 2 # "Assigned" in the fixtures
  RESOLVED = 3
  FEEDBACK = 4
  CLOSED = 5

  BUG = 1
  FEATURE = 2

  MANAGER = 1
  DEVELOPER = 2

  # Only the transitions a test needs, so that nothing passes by accident of
  # what the fixtures allow. jsmith is a manager and dlopper a developer.
  def set_up_automations
    User.current = nil
    WorkflowRule.delete_all
    [BUG, FEATURE].each do |tracker_id|
      allow_transition(FEEDBACK, IN_PROGRESS, tracker_id: tracker_id)
      allow_transition(FEEDBACK, RESOLVED, tracker_id: tracker_id)
      allow_transition(NEW, FEEDBACK, tracker_id: tracker_id)
    end
    @author = User.find(2)
    @assignee = User.find(3)
    @issue = Issue.generate!(project_id: 1, tracker_id: BUG, status_id: FEEDBACK,
                             author: @author, assigned_to: @assignee)
  end

  def allow_transition(from, to, tracker_id: BUG, role_ids: [MANAGER, DEVELOPER])
    role_ids.each do |role_id|
      WorkflowTransition.create!(tracker_id: tracker_id, role_id: role_id,
                                 old_status_id: from, new_status_id: to)
    end
  end

  def create_rule(attributes = {})
    StatusAutomationRule.create!(
      { tracker_id: BUG, old_status_id: FEEDBACK, new_status_id: IN_PROGRESS }.merge(attributes)
    )
  end
end
