# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class StatusAutomationRuleTest < ActiveSupport::TestCase
  include StatusAutomationTestHelper

  def setup
    set_up_automations
  end

  def test_defaults
    rule = create_rule
    assert rule.active?
    assert_equal 'note_added', rule.trigger_event
    assert_equal 'anyone', rule.actor
    assert_empty rule.enabled_options
  end

  def test_statuses_are_required
    rule = StatusAutomationRule.new
    assert_not rule.save
    assert_includes rule.errors.full_messages, 'Current status cannot be blank'
    assert_includes rule.errors.full_messages, 'New status cannot be blank'
  end

  def test_statuses_must_differ
    rule = StatusAutomationRule.new(old_status_id: FEEDBACK, new_status_id: FEEDBACK)
    assert_not rule.save
    assert_equal ['New status must be different from the current status'], rule.errors.full_messages
  end

  def test_unknown_values_are_refused
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(tracker_id: 999) }
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(project_id: 999) }
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(trigger_event: 'nope') }
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(actor: 'nope') }
  end

  def test_role_actors_need_roles
    StatusAutomationRule::ROLE_ACTORS.each do |actor|
      rule = StatusAutomationRule.new(old_status_id: FEEDBACK, new_status_id: IN_PROGRESS, actor: actor, role_ids: [''])
      assert_not rule.save
      assert_equal ['Roles cannot be blank'], rule.errors.full_messages
      rule.role_ids = ['', '2', '1']
      assert rule.save
      assert_equal [MANAGER, DEVELOPER], rule.reload.roles.map(&:id)
    end
  end

  def test_other_actors_drop_the_roles
    rule = create_rule(actor: 'roles', role_ids: [MANAGER])
    rule.update!(actor: 'author')
    assert_empty rule.reload.role_ids
  end

  def test_problem_with_the_statuses
    assert_nil create_rule.problem
    assert_nil create_rule(tracker_id: nil).problem
    assert_equal :statuses, create_rule(new_status_id: CLOSED).problem
    assert_equal :statuses, create_rule(tracker_id: 3).problem
  end

  def test_problem_with_the_project
    project = Project.generate!(tracker_ids: [BUG])
    assert_nil create_rule(project_id: project.id).problem
    assert_nil create_rule(project_id: project.id, tracker_id: nil).problem
    assert_equal :tracker, create_rule(project_id: project.id, tracker_id: FEATURE).problem
    project.update!(tracker_ids: [3])
    assert_equal :statuses, create_rule(project_id: project.id, tracker_id: nil).problem
  end

  def test_problem_counts_the_subprojects_that_are_included
    project = Project.generate!(tracker_ids: [3])
    Project.generate_with_parent!(project, tracker_ids: [BUG])
    rule = create_rule(project_id: project.reload.id)
    assert_equal :tracker, rule.problem
    rule.update!(include_subprojects: true)
    assert_nil rule.problem
  end

  def test_every_project_drops_the_subprojects_option
    rule = create_rule(project_id: 1, include_subprojects: true)
    assert rule.include_subprojects?
    rule.update!(project_id: nil)
    assert_not rule.reload.include_subprojects?
  end

  def test_deleting_a_tracker_deletes_its_rules_only
    tracker = Tracker.generate!
    create_rule(tracker_id: tracker.id)
    kept = [create_rule, create_rule(tracker_id: nil)]
    tracker.destroy
    assert_equal kept, StatusAutomationRule.sorted.to_a
  end

  def test_deleting_a_project_deletes_its_rules_only
    project = Project.generate!
    create_rule(project_id: project.id)
    kept = [create_rule(project_id: 1), create_rule]
    project.destroy
    assert_equal kept, StatusAutomationRule.sorted.to_a
  end

  def test_deleting_a_status_deletes_the_rules_that_use_it
    status = IssueStatus.generate!
    create_rule(old_status_id: status.id)
    create_rule(new_status_id: status.id)
    kept = create_rule
    status.destroy
    assert_equal [kept], StatusAutomationRule.all.to_a
  end

  def test_all_locales_have_the_same_keys
    keys = Dir[File.expand_path('../../config/locales/*.yml', __dir__)].to_h do |file|
      [File.basename(file), YAML.load_file(file).values.first.keys.sort]
    end
    keys.each { |file, names| assert_equal keys['en.yml'], names, file }
  end
end
