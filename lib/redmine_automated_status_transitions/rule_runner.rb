# frozen_string_literal: true

module RedmineAutomatedStatusTransitions
  # Applies the first rule that fits the update an issue is about to be saved
  # with. At most one: a transition made by a rule never triggers another.
  class RuleRunner
    def initialize(issue)
      @issue = issue
      @journal = issue.current_journal
      @user = @journal&.user
    end

    def run
      return unless user_update?

      rule = candidates.detect { |candidate| applies?(candidate) }
      return unless rule

      Rails.logger.info "Status automation ##{rule.id}: issue ##{issue.id} " \
                        "from #{rule.old_status} to #{rule.new_status}"
      issue.status = rule.new_status
    end

    private

    attr_reader :issue, :journal, :user

    # Saves without a journal are Redmine's own bookkeeping, such as a parent
    # recalculating its dates. A journal already written means the same update is
    # being saved a second time.
    def user_update?
      !issue.new_record? && journal&.new_record? && user
    end

    # Read on every update instead of cached: with more than one application
    # server, a cache would keep applying old rules on the others.
    def candidates
      StatusAutomationRule.active.sorted.preload(:old_status, :new_status).
        where(project_id: [nil, issue.project_id], tracker_id: [nil, issue.tracker_id],
              old_status_id: issue.status_id_in_database)
    end

    def applies?(rule)
      triggered?(rule) &&
        performed_by?(rule) &&
        (rule.override_user_status? || !status_set_by_user?) &&
        !(rule.skip_same_user? && made_previous_update?) &&
        transition_possible?(rule)
    end

    def triggered?(rule)
      case rule.trigger_event
      when 'note_added' then note_added?(rule)
      when 'file_added' then file_added?(rule)
      when 'assignee_changed' then issue.assigned_to_id_changed?
      when 'any_update' then note_added?(rule) || file_added?(rule) || field_changed?
      end
    end

    def note_added?(rule)
      journal.notes.present? && (rule.include_private_notes? || !private_note?)
    end

    # Files from the form and the API wait in saved_attachments until the issue
    # is saved. Files attached directly are already in the journal.
    def file_added?(rule)
      return false if private_note? && !rule.include_private_notes?

      issue.saved_attachments.any? ||
        journal.details.any? { |detail| detail.property == 'attachment' && detail.value.present? }
    end

    def private_note?
      journal.private_notes? && journal.notes.present?
    end

    # The status does not count: otherwise a rule for any update, set to replace
    # the user's status, would make it impossible to leave its status by hand.
    def field_changed?
      ((issue.changed & issue.journalized_attribute_names) - ['status_id']).any? ||
        issue.custom_field_values.any? { |field| comparable(field.value) != comparable(field.value_was) }
    end

    def comparable(value)
      Array(value).map(&:to_s).reject(&:empty?).sort
    end

    def performed_by?(rule)
      case rule.actor
      when 'anyone' then true
      when 'author' then author?
      when 'not_author' then !author?
      when 'assignee' then assignee?
      when 'not_assignee' then !assignee?
      when 'roles' then listed_role?(rule)
      when 'not_roles' then !listed_role?(rule)
      end
    end

    def author?
      issue.author_id == user.id
    end

    # The assignee before the update, directly or through a group.
    def assignee?
      assignee_id = issue.assigned_to_id_in_database
      assignee_id.present? && (assignee_id == user.id || user.group_ids.include?(assignee_id))
    end

    def status_set_by_user?
      issue.status_id_changed?
    end

    def made_previous_update?
      (issue.last_updated_by || issue.author) == user
    end

    # Roles in the issue's project, inherited and group ones included. For a user
    # who is not a member of a public project, that is Non member or Anonymous.
    def listed_role?(rule)
      user.roles_for_project(issue.project).any? { |role| rule.role_ids.include?(role.id) }
    end

    def transition_possible?(rule)
      status = rule.new_status
      valid_transition?(status) &&
        (rule.override_permissions? || issue.attributes_editable?(user)) &&
        (rule.override_workflow? || workflow_allows?(status))
    end

    # What no option can override: a status the tracker does not use would leave
    # the issue with no way out, and the rest is what core never allows, such as
    # closing a blocked issue or reopening one on a closed version.
    def valid_transition?(status)
      return false unless issue.tracker.issue_status_ids.include?(status.id)

      was_closed = issue.status_was&.is_closed?
      return false if status.is_closed? && !was_closed && !issue.closable?
      return false if was_closed && !status.is_closed? && !issue.reopenable?

      passes_with?(status, :validate_issue)
    end

    def workflow_allows?(status)
      issue.new_statuses_allowed_to(user).include?(status) && passes_with?(status, :validate_required_fields)
    end

    # Runs one of core's validations again, as if the issue had the new status.
    # They have already run, but against the status the issue had then.
    def passes_with?(status, validation)
      current_status = issue.status
      issue.status = status
      issue.send(validation)
      issue.errors.empty?
    ensure
      issue.errors.clear
      issue.status = current_status
    end
  end
end
