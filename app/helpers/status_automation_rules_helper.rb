# frozen_string_literal: true

module StatusAutomationRulesHelper
  def status_automation_trigger_label(trigger_event)
    l("label_status_automation_trigger_#{trigger_event}")
  end

  def status_automation_project_text(rule)
    return l(:label_project_all) unless rule.project
    return rule.project.name unless rule.include_subprojects?

    l(:label_and_its_subprojects, rule.project.name)
  end

  # What the list shows: unlike the option of the form, it names the roles.
  def status_automation_actor_text(rule)
    return l("label_status_automation_actor_#{rule.actor}") unless rule.role_actor?

    l("text_status_automation_actor_#{rule.actor}", roles: rule.roles.map(&:name).join(', '))
  end

  def status_automation_trigger_options
    StatusAutomationRule::TRIGGER_EVENTS.map { |event| [status_automation_trigger_label(event), event] }
  end

  def status_automation_actor_options
    StatusAutomationRule::ACTORS.map { |actor| [l("label_status_automation_actor_#{actor}"), actor] }
  end

  # Keeps the rule's own project in the list if it has been closed since,
  # so that saving the form does not turn it into a rule for every project.
  def status_automation_project_options(rule)
    projects = Project.active.or(Project.where(id: rule.project_id))
    project_tree_options_for_select(projects, selected: rule.project)
  end
end
