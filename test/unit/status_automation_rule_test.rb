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
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(trigger_event: 'nope') }
    assert_raises(ActiveRecord::RecordInvalid) { create_rule(actor: 'nope') }
  end

  def test_usable_needs_both_statuses_in_the_workflow_of_a_covered_tracker
    assert create_rule.usable?
    assert create_rule(tracker_id: nil).usable?
    assert_not create_rule(new_status_id: CLOSED).usable?
    assert_not create_rule(tracker_id: 3).usable?
  end

  def test_deleting_a_tracker_deletes_its_rules_only
    tracker = Tracker.generate!
    create_rule(tracker_id: tracker.id)
    kept = [create_rule, create_rule(tracker_id: nil)]
    tracker.destroy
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
