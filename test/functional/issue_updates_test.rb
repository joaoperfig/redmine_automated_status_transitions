# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

# The routes a reply can take into Redmine, end to end.
class IssueUpdatesTest < Redmine::ControllerTest
  include StatusAutomationTestHelper
  tests IssuesController

  def setup
    set_up_automations
    @request.session[:user_id] = @author.id
  end

  def test_note_by_a_user_who_can_only_add_notes
    Role.find(MANAGER).remove_permission!(:edit_issues, :edit_own_issues)
    create_rule(override_permissions: true, override_workflow: true)
    put :update, params: { id: @issue.id, issue: { notes: 'A reply' } }
    assert_redirected_to "/issues/#{@issue.id}"
    assert_equal IN_PROGRESS, @issue.reload.status_id
  end

  # The edit form always sends the current status.
  def test_edit_form_sending_the_unchanged_status
    create_rule
    put :update, params: { id: @issue.id, issue: { notes: 'A reply', status_id: FEEDBACK.to_s } }
    assert_equal IN_PROGRESS, @issue.reload.status_id
  end

  def test_edit_form_changing_the_status
    create_rule
    put :update, params: { id: @issue.id, issue: { notes: 'A reply', status_id: RESOLVED.to_s } }
    assert_equal RESOLVED, @issue.reload.status_id
  end

  def test_file_from_the_edit_form
    set_tmp_attachments_directory
    create_rule(trigger_event: 'file_added')
    put :update, params: { id: @issue.id, issue: { notes: '' },
                           attachments: { '1' => { 'file' => uploaded_test_file('testfile.txt', 'text/plain') } } }
    assert_equal IN_PROGRESS, @issue.reload.status_id
    assert_equal %w[attachment attr], @issue.journals.last.details.map(&:property).sort
  end

  def test_bulk_edit
    create_rule
    post :bulk_update, params: { ids: [@issue.id], notes: 'A reply', issue: { priority_id: '' } }
    assert_equal IN_PROGRESS, @issue.reload.status_id
  end

  def test_email_reply
    create_rule
    email = <<~MAIL
      From: #{@author.mail}
      To: redmine@example.net
      Subject: Re: [Bug ##{@issue.id}] Something
      Message-ID: <reply-1@example.net>
      Content-Type: text/plain

      A reply by email
    MAIL
    assert_kind_of Journal, MailHandler.receive(email)
    assert_equal IN_PROGRESS, @issue.reload.status_id
  end
end
