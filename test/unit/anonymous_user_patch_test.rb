# frozen_string_literal: true

require File.expand_path("../../test_helper", __FILE__)

class RedmineAiHelper::AnonymousUserPatchTest < ActiveSupport::TestCase
  fixtures :projects, :users, :roles, :members, :member_roles, :enabled_modules

  # Every controller/action Hash granted by a permission of the ai_helper module.
  def ai_helper_action_hashes
    Redmine::AccessControl.permissions.select { |p| p.project_module == :ai_helper }.flat_map(&:actions).map do |path|
      controller, action = path.split("/")
      { controller: controller, action: action }
    end
  end

  def contexts
    [ [ Project.find(1), {} ], [ [ Project.find(1) ], {} ], [ nil, { global: true } ] ]
  end

  def self.should_deny_the_anonymous_user
    should "deny every AI Helper permission and action in every context" do
      (AI_HELPER_PERMISSIONS + ai_helper_action_hashes).each do |action|
        contexts.each do |context, options|
          assert_equal false, User.anonymous.allowed_to?(action, context, options), "#{action.inspect} #{context.inspect}"
        end
      end
    end

    should "not call the block" do
      called = false
      User.anonymous.allowed_to?(:view_ai_helper, Project.find(1)) { called = true }

      assert_not called
    end

    # UserQuery has no view_permission, so QueriesController#filter passes nil.
    should "answer false for a nil or String action as Redmine does" do
      [ nil, "view_ai_helper" ].each do |action|
        contexts.each do |context, options|
          assert_equal false, User.anonymous.allowed_to?(action, context, options), "#{action.inspect} #{context.inspect}"
        end
      end
    end

    # The answer for these is false either way, so a context only User#allowed_to?
    # rejects shows that they reach it.
    should "leave a nil or String action to User#allowed_to?" do
      [ nil, "view_ai_helper" ].each do |action|
        error = assert_raises(ArgumentError) { User.anonymous.allowed_to?(action, "not a project") }
        assert_match(/context argument/, error.message, action.inspect)
      end
    end

    should "still allow permissions outside the AI Helper module" do
      assert User.anonymous.allowed_to?(:view_issues, Project.find(1))
    end
  end

  setup do
    EnabledModule.create!(project_id: 1, name: "ai_helper")
  end

  context "anonymous user with the Anonymous role granting view_ai_helper" do
    setup { Role.anonymous.add_permission!(:view_ai_helper, :view_issues) }

    should_deny_the_anonymous_user
  end

  context "anonymous user with a role through the anonymous group" do
    setup do
      create_member_with_exact_permissions(AI_HELPER_PERMISSIONS + [ :view_issues ], project: Project.find(1), user: Group.anonymous)
    end

    should_deny_the_anonymous_user

    should "not allow deleting or editing a health report" do
      report = AiHelperHealthReport.create!(project: Project.find(1), user: User.find(2), health_report: "report")

      assert_not report.deletable?(User.anonymous)
      assert_not report.editable?(User.anonymous)
    end

    should "not permit a global custom command" do
      command = AiHelperCustomCommand.new(command_type: "global")

      assert_not command.permitted_for?(User.anonymous)
    end
  end

  context "permission settings" do
    should "require login but not membership for view_ai_helper" do
      permission = Redmine::AccessControl.permission(:view_ai_helper)

      assert permission.require_loggedin?
      assert_not permission.require_member?
    end

    should "offer no AI Helper permission to the Anonymous role" do
      assert_empty AI_HELPER_PERMISSIONS & Role.anonymous.setable_permissions.map(&:name)
    end

    should "still offer view_ai_helper to the Non member role and ordinary roles" do
      [ Role.non_member, Role.find(1) ].each do |role|
        assert_includes role.setable_permissions.map(&:name), :view_ai_helper, role.name
      end
    end
  end

  context "logged-in users" do
    should "keep view_ai_helper for a non-member through the Non member role" do
      Role.non_member.add_permission!(:view_ai_helper)

      assert User.find_by(login: "rhill").allowed_to?(:view_ai_helper, Project.find(1))
    end

    should "keep view_ai_helper for a member" do
      user, = create_member_with_exact_permissions(AI_HELPER_PERMISSIONS + [ :view_issues ], project: Project.find(1))

      assert user.allowed_to?(:view_ai_helper, Project.find(1))
    end

    should "keep view_ai_helper for an administrator" do
      assert User.find(1).allowed_to?(:view_ai_helper, Project.find(1))
    end
  end
end
