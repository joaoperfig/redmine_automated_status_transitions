# frozen_string_literal: true

class CreateStatusAutomationRules < ActiveRecord::Migration[7.2]
  def change
    create_table :status_automation_rules do |t|
      # No tracker means every tracker.
      t.integer :tracker_id
      t.integer :old_status_id, null: false
      t.integer :new_status_id, null: false
      t.string :trigger_event, limit: 30, null: false
      t.string :actor, limit: 30, null: false
      t.boolean :active, null: false, default: true
      t.boolean :override_workflow, null: false, default: false
      t.boolean :override_permissions, null: false, default: false
      t.boolean :override_user_status, null: false, default: false
      t.boolean :include_private_notes, null: false, default: false
      t.boolean :skip_same_user, null: false, default: false
      t.boolean :skip_exempt_roles, null: false, default: false
      t.integer :position
      t.timestamps
    end
    add_index :status_automation_rules, :old_status_id
  end
end
