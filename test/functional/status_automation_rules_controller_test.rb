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
    create_rule(project_id: 1, override_workflow: true, actor: 'not_roles', role_ids: [DEVELOPER, MANAGER])
    create_rule(tracker_id: nil, new_status_id: CLOSED, active: false)
    get :index
    assert_response :success
    assert_select 'table.status-automations tbody tr', 2
    assert_select 'tbody tr:first-child' do
      assert_select 'td.name', text: 'eCookbook'
      assert_select 'td', text: 'Bug'
      assert_select 'td', text: 'Anyone except roles: Manager, Developer'
      assert_select 'td', text: 'Ignore workflow rules'
      assert_select '.icon-checked'
      assert_select '.icon-warning', 0
      assert_select 'a.icon-del[data-method=delete]'
    end
    assert_select 'tbody tr:last-child' do
      assert_select 'td.name', text: 'All Projects'
      assert_select 'td', text: 'All trackers'
      assert_select 'td', text: 'Anyone'
      assert_select '.icon-checked', 0
      assert_select '.icon-warning'
    end
    assert_select '.translation_missing', 0
  end

  def test_index_names_the_subprojects_that_are_included
    create_rule(project_id: 1, include_subprojects: true)
    get :index
    assert_select 'td.name', text: 'eCookbook and its subprojects'
  end

  def test_new
    get :new
    assert_response :success
    assert_select 'select[name=?]', 'status_automation_rule[project_id]' do
      assert_select 'option:first-child[value=""]', text: 'All Projects'
      assert_select 'option[value="1"]', text: 'eCookbook'
      assert_select 'option[selected]', 0
    end
    assert_select 'select[name=?]', 'status_automation_rule[tracker_id]' do
      assert_select 'option', text: 'All trackers'
      assert_select 'option', text: 'Bug'
    end
    assert_select 'select[name=?] option', 'status_automation_rule[trigger_event]', 4
    assert_select 'select[name=?] option', 'status_automation_rule[actor]', 7
    assert_select '#status-automation-subprojects input[type=checkbox]:not([checked])', 1
    assert_select 'fieldset input[type=checkbox]', 5
    assert_select '#status-automation-roles input[type=checkbox]', Role.count
    assert_select '#status-automation-roles input[checked]', 0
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

  def test_create_with_a_project_and_roles
    post :create, params: { status_automation_rule: {
      project_id: '1', include_subprojects: '1', old_status_id: '4', new_status_id: '2',
      actor: 'not_roles', role_ids: ['2', '']
    } }
    assert_redirected_to '/status_automations'
    rule = StatusAutomationRule.sorted.last
    assert_equal [1, nil, 'not_roles', [2]], [rule.project_id, rule.tracker_id, rule.actor, rule.role_ids]
    assert rule.include_subprojects?
  end

  def test_edit_shows_the_project_and_roles
    Project.find(1).close
    rule = create_rule(project_id: 1, actor: 'roles', role_ids: [DEVELOPER])
    get :edit, params: { id: rule.id }
    assert_response :success
    assert_select 'select[name=?] option[selected]', 'status_automation_rule[project_id]', text: 'eCookbook'
    assert_select '#status-automation-roles input[checked]', 1
    assert_select '#status-automation-roles input[checked][value="2"]'
  end

  def test_removing_every_role_is_refused_and_not_saved
    rule = create_rule(actor: 'roles', role_ids: [DEVELOPER])
    put :update, params: { id: rule.id, status_automation_rule: { role_ids: [''] } }
    assert_response :success
    assert_select_error /Roles cannot be blank/
    assert_equal [DEVELOPER], rule.reload.role_ids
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
    second = create_rule(actor: 'roles', role_ids: [DEVELOPER])
    put :update, params: { id: second.id, status_automation_rule: { position: 1 }, format: 'js' }
    assert_response :ok
    assert_equal [second, first], StatusAutomationRule.sorted.to_a
    assert_equal [DEVELOPER], second.reload.role_ids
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
