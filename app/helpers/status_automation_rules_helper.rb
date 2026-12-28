# frozen_string_literal: true

module StatusAutomationRulesHelper
  def status_automation_trigger_label(trigger_event)
    l("label_status_automation_trigger_#{trigger_event}")
  end

  def status_automation_actor_label(actor)
    l("label_status_automation_actor_#{actor}")
  end

  def status_automation_trigger_options
    StatusAutomationRule::TRIGGER_EVENTS.map { |event| [status_automation_trigger_label(event), event] }
  end

  def status_automation_actor_options
    StatusAutomationRule::ACTORS.map { |actor| [status_automation_actor_label(actor), actor] }
  end
end
