# frozen_string_literal: true

require 'redmine'

Redmine::Plugin.register :redmine_automated_status_transitions do
  name 'Redmine Automated Status Transitions'
  author 'joaoperfig'
  description 'Changes the status of an issue automatically when it is updated, ' \
              'following rules managed under Administration -> Status Automations.'
  version '1.0.0'
  url 'https://github.com/joaoperfig/redmine_automated_status_transitions'
  author_url 'https://github.com/joaoperfig'

  # Only tested on Redmine 7 -- widen this if you verify an earlier version.
  requires_redmine version_or_higher: '7.0.0'

  menu :admin_menu, :status_automations,
       { controller: 'status_automation_rules', action: 'index' },
       caption: :label_status_automations,
       after: :workflows,
       icon: 'robot',
       plugin: :redmine_automated_status_transitions,
       html: { class: 'icon icon-robot' }

  # Marks the roles that rules with "Ignore exempt roles" leave alone. The name
  # is the one redmine_issue_feedback registered. Roles keep their permissions
  # as a list of names, so a role that granted it under that plugin, and has not
  # been saved since the plugin was removed, still grants it here.
  permission :skip_automatic_status_update, {}
end

# Redmine runs this file inside to_prepare, after the plugin's lib directory has
# been added to the autoload paths, so the patches are applied again whenever
# the core classes are reloaded in development.
Issue.include RedmineAutomatedStatusTransitions::IssuePatch
Tracker.include RedmineAutomatedStatusTransitions::TrackerPatch
IssueStatus.include RedmineAutomatedStatusTransitions::IssueStatusPatch
