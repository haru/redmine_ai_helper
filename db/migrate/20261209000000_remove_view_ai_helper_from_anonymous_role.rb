# frozen_string_literal: true

# The anonymous user can no longer use AI Helper, so removes the grant that
# could be stored on the Anonymous role before view_ai_helper required login.
# Data owned by the anonymous user is left as it is.
class RemoveViewAiHelperFromAnonymousRole < ActiveRecord::Migration[7.2]
  # Removes view_ai_helper from the built-in Anonymous role.
  # @return [void]
  def up
    role = Role.anonymous
    role.remove_permission!(:view_ai_helper) if role.has_permission?(:view_ai_helper)
  end

  # Does nothing: the permission has no effect for the anonymous user, and
  # whether the role held it before is not recorded.
  # @return [void]
  def down
  end
end
