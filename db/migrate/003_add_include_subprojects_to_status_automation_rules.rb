# frozen_string_literal: true

class AddIncludeSubprojectsToStatusAutomationRules < ActiveRecord::Migration[7.2]
  def change
    add_column :status_automation_rules, :include_subprojects, :boolean, null: false, default: false
  end
end
