# frozen_string_literal: true

class StatusAutomationRulesController < ApplicationController
  layout 'admin'
  self.main_menu = false
  menu_item :status_automations

  before_action :require_admin
  before_action :find_rule, only: [:edit, :update, :destroy]

  def index
    @rules = StatusAutomationRule.sorted.preload(:tracker, :old_status, :new_status, project: :trackers).to_a
  end

  def new
    @rule = StatusAutomationRule.new
  end

  def create
    @rule = StatusAutomationRule.new
    @rule.safe_attributes = params[:status_automation_rule]
    if @rule.save
      flash[:notice] = l(:notice_successful_create)
      redirect_to status_automation_rules_path
    else
      render action: 'new'
    end
  end

  def edit
  end

  # Also called by the drag handles of the list, which send only a position.
  def update
    @rule.safe_attributes = params[:status_automation_rule]
    if @rule.save
      respond_to do |format|
        format.html do
          flash[:notice] = l(:notice_successful_update)
          redirect_to status_automation_rules_path
        end
        format.js { head :ok }
      end
    else
      respond_to do |format|
        format.html { render action: 'edit' }
        format.js { head :unprocessable_content }
      end
    end
  end

  def destroy
    @rule.destroy
    flash[:notice] = l(:notice_successful_delete)
    redirect_to status_automation_rules_path
  end

  private

  def find_rule
    @rule = StatusAutomationRule.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end
end
