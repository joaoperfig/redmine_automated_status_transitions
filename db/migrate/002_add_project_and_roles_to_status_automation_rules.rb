# frozen_string_literal: true

class AddProjectAndRolesToStatusAutomationRules < ActiveRecord::Migration[7.2]
  # The table as it is during this migration, whatever the plugin's own model
  # becomes later.
  class StatusAutomationRule < ActiveRecord::Base
  end

  def up
    # No project means every project.
    add_column :status_automation_rules, :project_id, :integer
    # A JSON list, for the actors that are about roles.
    add_column :status_automation_rules, :role_ids, :text
    name_exempt_roles
    remove_column :status_automation_rules, :skip_exempt_roles
  end

  def down
    add_column :status_automation_rules, :skip_exempt_roles, :boolean, null: false, default: false
    # Without its project, a rule would start applying to all of them.
    StatusAutomationRule.reset_column_information
    StatusAutomationRule.where.not(project_id: nil).update_all(active: false)
    remove_column :status_automation_rules, :role_ids
    remove_column :status_automation_rules, :project_id
  end

  private

  # "Ignore exempt roles" left alone the roles with a permission that no longer
  # exists. The same rule is now "Anyone except roles...", with those roles.
  def name_exempt_roles
    role_ids = Role.all.select { |role| role.has_permission?(:skip_automatic_status_update) }.map(&:id)
    return if role_ids.empty?

    StatusAutomationRule.reset_column_information
    StatusAutomationRule.where(skip_exempt_roles: true, actor: 'anyone').
      update_all(actor: 'not_roles', role_ids: role_ids.to_json)
  end
end
