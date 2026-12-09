# frozen_string_literal: true

module RedmineAiHelper
  # Denies every AI Helper permission to the anonymous user. All visitors who are
  # not logged in are one user in Redmine, so they would share conversations.
  # Roles are left untouched: the roles of the anonymous group members are
  # ordinary roles that logged-in users hold too.
  module AnonymousUserPatch
    # Same contract as User#allowed_to?, but false for every AI Helper action.
    # @param action [Symbol, Hash, nil] A permission name, a Hash with :controller and :action,
    #   or nil, which is left to User#allowed_to?
    # @param context [Project, Array<Project>, nil] The context of the check
    # @param options [Hash] Options of User#allowed_to?
    # @return [Boolean] true if the anonymous user may perform the action
    def allowed_to?(action, context, options = {}, &block)
      # Redmine passes nil for a model without a view permission (UserQuery).
      return super if action.nil?
      return false if RedmineAiHelper::Util::PermissionChecker.ai_helper_action?(action)

      super
    end
  end
end

unless AnonymousUser.ancestors.include?(RedmineAiHelper::AnonymousUserPatch)
  AnonymousUser.prepend RedmineAiHelper::AnonymousUserPatch
end
