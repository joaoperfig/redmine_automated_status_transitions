# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class RuleRunnerTest < ActiveSupport::TestCase
  include StatusAutomationTestHelper

  def setup
    set_up_automations
  end

  # Saves an update the way every route into Redmine does, and returns the id of
  # the status the issue ends up in.
  def update_issue(user: @author, notes: 'A reply', private_notes: false, issue: @issue)
    issue = Issue.find(issue.id)
    # Found again because a user object remembers its roles from the first time.
    issue.init_journal(User.find(user.id), notes)
    issue.private_notes = private_notes
    yield issue if block_given?
    issue.save!
    issue.reload.status_id
  end

  def assert_applied(...)
    assert_equal IN_PROGRESS, update_issue(...)
  end

  def assert_not_applied(...)
    assert_equal FEEDBACK, update_issue(...)
  end

  def test_nothing_happens_without_rules
    assert_not_applied
  end

  def test_a_note_applies_the_rule_in_the_same_history_entry
    create_rule
    assert_difference 'Journal.count', 1 do
      assert_applied
    end
    journal = @issue.reload.journals.last
    assert_equal @author, journal.user
    assert_equal 'A reply', journal.notes
    assert_equal [['status_id', '4', '2']], journal.details.map { |d| [d.prop_key, d.old_value, d.value] }
  end

  def test_inactive_rule
    create_rule(active: false)
    assert_not_applied
  end

  def test_other_tracker_and_every_tracker
    rule = create_rule(tracker_id: FEATURE)
    assert_not_applied
    rule.update!(tracker_id: nil)
    assert_applied
  end

  def test_other_project_and_every_project
    rule = create_rule(project_id: 2)
    assert_not_applied
    rule.update!(project_id: 1)
    assert_applied
  end

  def test_subprojects_are_covered_only_when_included
    child = Project.generate_with_parent!(Project.find(1), tracker_ids: [BUG])
    grandchild = Project.generate_with_parent!(child, tracker_ids: [BUG])
    issues = [child, grandchild].map do |project|
      Issue.generate!(project: project, tracker_id: BUG, status_id: FEEDBACK, author: @author)
    end
    rule = create_rule(project_id: 1, override_workflow: true, override_permissions: true)
    issues.each { |issue| assert_not_applied(issue: issue) }
    rule.update!(include_subprojects: true)
    issues.each { |issue| assert_applied(issue: issue) }
    assert_applied
  end

  def test_including_subprojects_does_not_reach_parents_or_siblings
    child = Project.generate_with_parent!(Project.find(1), tracker_ids: [BUG])
    sibling = Project.generate_with_parent!(Project.find(1), tracker_ids: [BUG])
    issue = Issue.generate!(project: sibling, tracker_id: BUG, status_id: FEEDBACK, author: @author)
    create_rule(project_id: child.id, include_subprojects: true,
                override_workflow: true, override_permissions: true)
    assert_not_applied
    assert_not_applied(issue: issue)
  end

  def test_other_current_status
    create_rule(old_status_id: NEW)
    assert_not_applied
  end

  def test_new_issues_are_left_alone
    create_rule(trigger_event: 'any_update')
    issue = Issue.generate!(project_id: 1, tracker_id: BUG, status_id: FEEDBACK, author: @author)
    assert_equal FEEDBACK, issue.reload.status_id
  end

  def test_saves_without_a_journal_are_left_alone
    create_rule(trigger_event: 'any_update')
    issue = Issue.find(@issue.id)
    issue.subject = 'Changed by Redmine itself'
    issue.save!
    assert_equal FEEDBACK, issue.reload.status_id
  end

  # Triggers

  def test_note_trigger_needs_a_note
    create_rule
    assert_not_applied(notes: '') { |issue| issue.subject = 'Changed' }
  end

  def test_file_trigger
    create_rule(trigger_event: 'file_added')
    assert_not_applied
    assert_applied(notes: '') do |issue|
      issue.save_attachments([{ 'file' => mock_file }], @author)
    end
  end

  def test_assignee_trigger
    create_rule(trigger_event: 'assignee_changed')
    assert_not_applied
    assert_applied(notes: '') { |issue| issue.assigned_to = @author }
  end

  def test_any_update_trigger
    create_rule(trigger_event: 'any_update')
    assert_not_applied(notes: '')
    assert_applied(notes: '') { |issue| issue.subject = 'Changed' }
  end

  def test_any_update_trigger_with_a_note
    create_rule(trigger_event: 'any_update')
    assert_applied
  end

  def test_any_update_trigger_counts_only_custom_fields_that_changed
    field = IssueCustomField.generate!(field_format: 'string', is_for_all: true, tracker_ids: [BUG])
    update_issue(notes: '') { |issue| issue.custom_field_values = { field.id.to_s => 'before' } }
    create_rule(trigger_event: 'any_update')
    assert_not_applied(notes: '') { |issue| issue.custom_field_values = { field.id.to_s => 'before' } }
    assert_applied(notes: '') { |issue| issue.custom_field_values = { field.id.to_s => 'after' } }
  end

  def test_any_update_trigger_leaves_a_change_of_status_alone
    create_rule(trigger_event: 'any_update', override_user_status: true)
    assert_equal RESOLVED, update_issue(notes: '') { |issue| issue.status_id = RESOLVED }
  end

  # Who triggers it

  def test_actors
    group = Group.generate!
    group.users << @assignee
    grouped = Issue.generate!(project_id: 1, tracker_id: BUG, status_id: FEEDBACK, author: @author)
    grouped.update_column(:assigned_to_id, group.id)

    { 'author' => [IN_PROGRESS, FEEDBACK, FEEDBACK],
      'not_author' => [FEEDBACK, IN_PROGRESS, IN_PROGRESS],
      'assignee' => [FEEDBACK, IN_PROGRESS, IN_PROGRESS],
      'not_assignee' => [IN_PROGRESS, FEEDBACK, FEEDBACK] }.each do |actor, expected|
      StatusAutomationRule.delete_all
      create_rule(actor: actor)
      Issue.where(id: [@issue.id, grouped.id]).update_all(status_id: FEEDBACK)
      assert_equal expected[0], update_issue(user: @author), "#{actor}, author"
      Issue.where(id: @issue.id).update_all(status_id: FEEDBACK)
      assert_equal expected[1], update_issue(user: @assignee), "#{actor}, assignee"
      assert_equal expected[2], update_issue(user: @assignee, issue: grouped), "#{actor}, assignee's group"
    end
  end

  def test_assignee_is_the_one_before_the_update
    create_rule(actor: 'assignee')
    assert_applied(user: @assignee) { |issue| issue.assigned_to = @author }
  end

  def test_with_role
    create_rule(actor: 'roles', role_ids: [MANAGER])
    assert_not_applied(user: @assignee)
    assert_applied(user: @author)
  end

  def test_except_roles
    create_rule(actor: 'not_roles', role_ids: [MANAGER])
    assert_not_applied(user: @author)
    assert_applied(user: @assignee)
  end

  def test_one_of_several_roles_is_enough
    Member.find_by(user_id: @assignee.id, project_id: 1).update!(role_ids: [DEVELOPER, 3])
    rule = create_rule(actor: 'not_roles', role_ids: [MANAGER, DEVELOPER])
    assert_not_applied(user: @assignee)
    rule.update!(actor: 'roles')
    assert_applied(user: @assignee)
  end

  # User 9 is not a member of project 1, which is public. User 1 is an
  # administrator, which counts for nothing here.
  def test_roles_of_people_who_are_not_members
    rule = create_rule(actor: 'roles', role_ids: [MANAGER, DEVELOPER],
                       override_workflow: true, override_permissions: true)
    assert_not_applied(user: User.find(9))
    assert_not_applied(user: User.find(1))
    rule.update!(role_ids: [Role.non_member.id])
    assert_applied(user: User.find(9))
    Issue.where(id: @issue.id).update_all(status_id: FEEDBACK)
    assert_applied(user: User.find(1))
  end

  # Options

  def test_workflow_is_respected_unless_ignored
    WorkflowTransition.where(role_id: MANAGER).delete_all
    rule = create_rule
    assert_not_applied
    rule.update!(override_workflow: true)
    assert_applied
  end

  def test_required_fields_of_the_new_status
    WorkflowPermission.create!(tracker_id: BUG, role_id: MANAGER, old_status_id: IN_PROGRESS,
                               field_name: 'due_date', rule: 'required')
    rule = create_rule
    assert_not_applied
    assert_empty @issue.errors
    assert_applied { |issue| issue.due_date = Date.today + 30 }

    Issue.where(id: @issue.id).update_all(status_id: FEEDBACK, due_date: nil)
    rule.update!(override_workflow: true)
    assert_applied
  end

  def test_permissions_are_respected_unless_ignored
    Role.find(MANAGER).remove_permission!(:edit_issues, :edit_own_issues)
    rule = create_rule
    assert_not_applied
    rule.update!(override_permissions: true)
    assert_applied
  end

  def test_ignoring_permissions_does_not_ignore_the_workflow
    Role.find(MANAGER).remove_permission!(:edit_issues, :edit_own_issues)
    WorkflowTransition.where(role_id: MANAGER).delete_all
    rule = create_rule(override_permissions: true)
    assert_not_applied
    rule.update!(override_permissions: false, override_workflow: true)
    assert_not_applied
    rule.update!(override_permissions: true)
    assert_applied
  end

  def test_status_set_in_the_same_update_is_kept_unless_replaced
    rule = create_rule
    assert_equal RESOLVED, update_issue { |issue| issue.status_id = RESOLVED }
    Issue.where(id: @issue.id).update_all(status_id: FEEDBACK)
    rule.update!(override_user_status: true)
    assert_applied { |issue| issue.status_id = RESOLVED }
  end

  def test_private_notes_do_not_count_unless_included
    rule = create_rule
    assert_not_applied(private_notes: true)
    rule.update!(include_private_notes: true)
    assert_applied(private_notes: true)
  end

  # Redmine makes public any change saved along with a private note. The help
  # text of the option warns about it.
  def test_the_status_change_of_a_private_note_is_public
    create_rule(include_private_notes: true)
    assert_difference 'Journal.count', 2 do
      assert_applied(private_notes: true, notes: 'Between us')
    end
    note, change = @issue.reload.journals.last(2).sort_by { |journal| journal.private_notes? ? 0 : 1 }
    assert_equal [true, 'Between us', []], [note.private_notes?, note.notes, note.details.to_a]
    assert_equal [false, nil, ['status_id']], [change.private_notes?, change.notes, change.details.map(&:prop_key)]
    assert_equal @author, change.user
  end

  def test_consecutive_updates_by_the_same_user
    create_rule(skip_same_user: true)
    assert_not_applied(user: @author) # nobody has updated it since it was opened
    update_issue(user: @assignee, notes: '') { |issue| issue.subject = 'Changed' }
    assert_applied(user: @author)
  end

  # Several rules

  def test_first_rule_that_fits_wins
    create_rule(new_status_id: RESOLVED, actor: 'assignee')
    create_rule(new_status_id: IN_PROGRESS)
    create_rule(new_status_id: RESOLVED)
    assert_applied(user: @author)
  end

  def test_rules_do_not_chain
    allow_transition(IN_PROGRESS, RESOLVED)
    create_rule
    create_rule(old_status_id: IN_PROGRESS, new_status_id: RESOLVED)
    assert_applied { |issue| issue.save! } # and saved again by update_issue
  end

  # Limits no option overrides

  def test_status_outside_the_workflow_of_the_tracker
    create_rule(new_status_id: CLOSED, override_workflow: true, override_permissions: true)
    assert_not_applied
  end

  def test_closing_with_open_subtasks
    allow_transition(FEEDBACK, CLOSED)
    child = Issue.generate!(project_id: 1, tracker_id: BUG, status_id: NEW, parent_issue_id: @issue.id)
    create_rule(new_status_id: CLOSED, override_workflow: true)
    assert_not_applied
    child.reload.update_columns(status_id: CLOSED)
    assert_equal CLOSED, update_issue
    assert_not_nil @issue.reload.closed_on
  end

  def test_reopening
    allow_transition(CLOSED, IN_PROGRESS)
    Issue.where(id: @issue.id).update_all(status_id: CLOSED)
    create_rule(old_status_id: CLOSED)
    assert_applied
  end

  def test_reopening_on_a_closed_version
    version = Version.generate!(project_id: 1)
    Issue.where(id: @issue.id).update_all(status_id: CLOSED, fixed_version_id: version.id)
    version.update!(status: 'closed')
    create_rule(old_status_id: CLOSED, override_workflow: true, override_permissions: true)
    assert_equal CLOSED, update_issue
    assert_applied { |issue| issue.fixed_version = nil }
  end

  def test_reopening_under_a_closed_parent
    parent = Issue.generate!(project_id: 1, tracker_id: BUG, status_id: CLOSED)
    Issue.where(id: @issue.id).update_all(status_id: CLOSED)
    create_rule(old_status_id: CLOSED, override_workflow: true, override_permissions: true)
    # The parent set in the same update, then the one the issue already has.
    assert_equal CLOSED, update_issue { |issue| issue.parent_issue_id = parent.id }
    assert_equal parent.id, @issue.reload.parent_id
    assert_equal CLOSED, update_issue
    parent.reload.update_columns(status_id: NEW)
    assert_applied
  end
end
