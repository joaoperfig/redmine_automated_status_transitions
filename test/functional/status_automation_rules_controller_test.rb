# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class StatusAutomationRulesControllerTest < Redmine::ControllerTest
  include StatusAutomationTestHelper

  def setup
    set_up_automations
    @request.session[:user_id] = 1
  end

  def test_only_administrators_have_access
    rule = create_rule
    @request.session[:user_id] = 2
    get :index
    assert_response :forbidden
    assert_no_difference 'StatusAutomationRule.count' do
      post :create, params: { status_automation_rule: { old_status_id: 4, new_status_id: 2 } }
      assert_response :forbidden
      delete :destroy, params: { id: rule.id }
      assert_response :forbidden
    end
  end

  def test_index_without_rules
    get :index
    assert_response :success
    assert_select 'p.nodata'
    assert_select '#admin-menu a.icon-robot.selected', text: 'Status Automations' do
      assert_select 'use[href*="redmine_automated_status_transitions"][href$="#icon--robot"]'
    end
  end

  def test_index_lists_rules_in_order_and_flags_unusable_ones
    create_rule(override_workflow: true)
    create_rule(tracker_id: nil, new_status_id: CLOSED, active: false)
    get :index
    assert_response :success
    assert_select 'table.status-automations tbody tr', 2
    assert_select 'tbody tr:first-child' do
      assert_select 'td.name', text: 'Bug'
      assert_select 'td', text: 'Ignore workflow rules'
      assert_select '.icon-checked'
      assert_select '.icon-warning', 0
      assert_select 'a.icon-del[data-method=delete]'
    end
    assert_select 'tbody tr:last-child' do
      assert_select 'td.name', text: 'All trackers'
      assert_select '.icon-checked', 0
      assert_select '.icon-warning'
    end
    assert_select '.translation_missing', 0
  end

  def test_new
    get :new
    assert_response :success
    assert_select 'select[name=?]', 'status_automation_rule[tracker_id]' do
      assert_select 'option', text: 'All trackers'
      assert_select 'option', text: 'Bug'
    end
    assert_select 'select[name=?] option', 'status_automation_rule[trigger_event]', 4
    assert_select 'select[name=?] option', 'status_automation_rule[actor]', 5
    assert_select 'input[type=checkbox]:not([disabled])', 7
    assert_select '.translation_missing', 0
  end

  def test_create
    assert_difference 'StatusAutomationRule.count', 1 do
      post :create, params: { status_automation_rule: {
        tracker_id: '1', old_status_id: '4', new_status_id: '2', trigger_event: 'note_added',
        actor: 'author', active: '1', override_workflow: '1', override_permissions: '0'
      } }
    end
    assert_redirected_to '/status_automations'
    rule = StatusAutomationRule.sorted.last
    assert_equal [1, 4, 2, 'author'], [rule.tracker_id, rule.old_status_id, rule.new_status_id, rule.actor]
    assert_equal ['override_workflow'], rule.enabled_options
  end

  def test_create_invalid
    assert_no_difference 'StatusAutomationRule.count' do
      post :create, params: { status_automation_rule: { old_status_id: '4', new_status_id: '4' } }
    end
    assert_response :success
    assert_select_error /must be different from the current status/
  end

  def test_edit_and_update
    rule = create_rule
    get :edit, params: { id: rule.id }
    assert_response :success
    assert_select 'option[selected]', text: 'Feedback'

    put :update, params: { id: rule.id, status_automation_rule: { tracker_id: '', skip_same_user: '1' } }
    assert_redirected_to '/status_automations'
    rule.reload
    assert_nil rule.tracker_id
    assert rule.skip_same_user?
  end

  def test_reorder
    first = create_rule
    second = create_rule
    put :update, params: { id: second.id, status_automation_rule: { position: 1 }, format: 'js' }
    assert_response :ok
    assert_equal [second, first], StatusAutomationRule.sorted.to_a
  end

  def test_destroy
    rule = create_rule
    assert_difference 'StatusAutomationRule.count', -1 do
      delete :destroy, params: { id: rule.id }
    end
    assert_redirected_to '/status_automations'
  end

  def test_missing_rule
    get :edit, params: { id: 999 }
    assert_response :not_found
  end
end
