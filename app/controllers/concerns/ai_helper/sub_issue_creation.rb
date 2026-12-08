# frozen_string_literal: true

module AiHelper
  # Authorization and building of the sub-issues created from AI drafts.
  # The including controller must set @issue to the parent issue.
  module SubIssueCreation
    extend ActiveSupport::Concern

    private

    # Deny sub-issue drafting and registration unless the user may add issues
    # of at least one tracker and manage subtasks in the parent issue's project.
    # @return [void]
    def authorize_sub_issue_creation
      deny_access unless User.current.allowed_to?(:add_issues, @issue.project) &&
                         User.current.allowed_to?(:manage_subtasks, @issue.project) &&
                         addable_trackers.exists?
    end

    # Trackers the current user may use for a new issue in the parent issue's
    # project. Unlike @issue.allowed_target_trackers, the parent's own tracker
    # is included only when the user may add issues with it.
    # @return [ActiveRecord::Relation<Tracker>]
    def addable_trackers
      Issue.allowed_target_trackers(@issue.project, User.current)
    end

    # Build an unsaved sub-issue of @issue from one submitted draft.
    # @param issue_param [ActionController::Parameters] the permitted draft fields
    # @return [Issue]
    def build_sub_issue_from_param(issue_param)
      issue = Issue.new
      issue.author = User.current
      issue.project = @issue.project
      issue.parent_id = @issue.id
      issue.subject = issue_param[:subject]
      issue.description = issue_param[:description]
      issue.tracker_id = issue_param[:tracker_id]
      issue.fixed_version_id = issue_param[:fixed_version_id] if issue_param[:fixed_version_id].present?
      issue
    end

    # Set the submitted assignee when it is assignable for the draft's tracker.
    # @param issue [Issue] the sub-issue being built
    # @param issue_param [ActionController::Parameters] the permitted draft fields
    # @return [Boolean] false when the submitted assignee is not assignable
    def apply_assignee_to_sub_issue(issue, issue_param)
      return true if issue_param[:assigned_to_id].blank?

      assignee_id = issue_param[:assigned_to_id].to_i
      tracker = Tracker.find_by(id: issue.tracker_id)
      return false unless tracker && @issue.project.assignable_users(tracker).exists?(assignee_id)

      issue.assigned_to_id = assignee_id
      true
    end
  end
end
