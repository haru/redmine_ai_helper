require_relative "../test_helper"

class AiHelperCustomCommandTest < ActiveSupport::TestCase
  fixtures :users, :projects, :members, :member_roles, :roles

  def setup
    @user = User.find(2)
    @project = Project.find(1)
    @another_user = User.find(3)
  end

  context "name normalization" do
    should "convert name to lowercase on save" do
      command = AiHelperCustomCommand.create!(
        name: "Test-Command",
        prompt: "Test prompt",
        command_type: :global,
        user: @user
      )

      assert_equal "test-command", command.name
    end

    should "handle mixed case names" do
      command = AiHelperCustomCommand.create!(
        name: "MyCustomCommand",
        prompt: "Test prompt",
        command_type: :global,
        user: @user
      )

      assert_equal "mycustomcommand", command.name
    end
  end

  context "validations" do
    should "validate presence of name" do
      command = AiHelperCustomCommand.new(
        prompt: "Test prompt",
        command_type: :global,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:name], :present?
    end

    should "validate presence of prompt" do
      command = AiHelperCustomCommand.new(
        name: "test",
        command_type: :global,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:prompt], :present?
    end

    should "validate presence of command_type" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        user: @user
      )
      command.command_type = nil

      assert_not command.valid?
      assert_predicate command.errors[:command_type], :present?
    end

    should "validate format of name" do
      invalid_names = [ "test space", "test@", "test!", "test#", "テスト" ]
      invalid_names.each do |invalid_name|
        command = AiHelperCustomCommand.new(
          name: invalid_name,
          prompt: "Test prompt",
          command_type: :global,
          user: @user
        )

        assert_not command.valid?, "#{invalid_name} should be invalid"
        assert_predicate command.errors[:name], :present?
      end
    end

    should "accept valid name formats" do
      valid_names = [ "test", "test_command", "test-command", "Test123", "test_123-cmd" ]
      valid_names.each do |valid_name|
        command = AiHelperCustomCommand.new(
          name: valid_name,
          prompt: "Test prompt",
          command_type: :global,
          user: @user
        )

        assert_predicate command, :valid?, "#{valid_name} should be valid"
      end
    end

    should "validate length of name" do
      command = AiHelperCustomCommand.new(
        name: "a" * 51,
        prompt: "Test prompt",
        command_type: :global,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:name], :present?
    end

    should "validate uniqueness of global commands" do
      AiHelperCustomCommand.create!(
        name: "global_test",
        prompt: "Test prompt",
        command_type: :global,
        user: @user
      )

      duplicate = AiHelperCustomCommand.new(
        name: "global_test",
        prompt: "Another prompt",
        command_type: :global,
        user: @another_user
      )

      assert_not duplicate.valid?
      assert_predicate duplicate.errors[:name], :present?
    end

    should "validate uniqueness of project commands within project" do
      AiHelperCustomCommand.create!(
        name: "project_test",
        prompt: "Test prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      duplicate = AiHelperCustomCommand.new(
        name: "project_test",
        prompt: "Another prompt",
        command_type: :project,
        project: @project,
        user: @another_user
      )

      assert_not duplicate.valid?
      assert_predicate duplicate.errors[:name], :present?
    end

    should "allow same name for project commands in different projects" do
      project2 = Project.find(2)

      AiHelperCustomCommand.create!(
        name: "project_test",
        prompt: "Test prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      command = AiHelperCustomCommand.new(
        name: "project_test",
        prompt: "Another prompt",
        command_type: :project,
        project: project2,
        user: @user
      )

      assert_predicate command, :valid?
    end

    should "validate uniqueness of user commands for same user" do
      AiHelperCustomCommand.create!(
        name: "user_test",
        prompt: "Test prompt",
        command_type: :user,
        user_scope: :common,
        user: @user
      )

      duplicate = AiHelperCustomCommand.new(
        name: "user_test",
        prompt: "Another prompt",
        command_type: :user,
        user_scope: :common,
        user: @user
      )

      assert_not duplicate.valid?
      assert_predicate duplicate.errors[:name], :present?
    end

    should "allow same name for user commands of different users" do
      AiHelperCustomCommand.create!(
        name: "user_test",
        prompt: "Test prompt",
        command_type: :user,
        user_scope: :common,
        user: @user
      )

      command = AiHelperCustomCommand.new(
        name: "user_test",
        prompt: "Another prompt",
        command_type: :user,
        user_scope: :common,
        user: @another_user
      )

      assert_predicate command, :valid?
    end

    should "validate uniqueness of user project commands within user and project" do
      AiHelperCustomCommand.create!(
        name: "user_project_test",
        prompt: "Test prompt",
        command_type: :user,
        user_scope: :project_limited,
        project: @project,
        user: @user
      )

      duplicate = AiHelperCustomCommand.new(
        name: "user_project_test",
        prompt: "Another prompt",
        command_type: :user,
        user_scope: :project_limited,
        project: @project,
        user: @user
      )

      assert_not duplicate.valid?
      assert_predicate duplicate.errors[:name], :present?
    end

    should "require project for project commands" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        command_type: :project,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:project], :present?
    end

    should "require project for user project_limited commands" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        command_type: :user,
        user_scope: :project_limited,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:project], :present?
    end

    should "allow project for global commands" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        command_type: :global,
        project: @project,
        user: @user
      )

      assert_predicate command, :valid?
    end

    should "allow project for user common commands (project_id ignored)" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        command_type: :user,
        user_scope: :common,
        project: @project,
        user: @user
      )

      assert_predicate command, :valid?
    end
  end

  context "description validation" do
    should "accept valid description" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        description: "This is a test command",
        command_type: :global,
        user: @user
      )

      assert_predicate command, :valid?
    end

    should "accept nil description" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        description: nil,
        command_type: :global,
        user: @user
      )

      assert_predicate command, :valid?
    end

    should "accept empty description" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        description: "",
        command_type: :global,
        user: @user
      )

      assert_predicate command, :valid?
    end

    should "reject description longer than 200 characters" do
      command = AiHelperCustomCommand.new(
        name: "test",
        prompt: "Test prompt",
        description: "a" * 201,
        command_type: :global,
        user: @user
      )

      assert_not command.valid?
      assert_predicate command.errors[:description], :present?
    end
  end

  context "scopes" do
    setup do
      @global_cmd = AiHelperCustomCommand.create!(
        name: "global",
        prompt: "Global prompt",
        command_type: :global,
        user: @user
      )

      @project_cmd = AiHelperCustomCommand.create!(
        name: "project",
        prompt: "Project prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      @user_common_cmd = AiHelperCustomCommand.create!(
        name: "user_common",
        prompt: "User common prompt",
        command_type: :user,
        user_scope: :common,
        user: @user
      )

      @user_project_cmd = AiHelperCustomCommand.create!(
        name: "user_project",
        prompt: "User project prompt",
        command_type: :user,
        user_scope: :project_limited,
        project: @project,
        user: @user
      )
    end

    should "return global commands" do
      commands = AiHelperCustomCommand.global_commands

      assert_includes commands, @global_cmd
      assert_not_includes commands, @project_cmd
      assert_not_includes commands, @user_common_cmd
      assert_not_includes commands, @user_project_cmd
    end

    should "return project commands for specific project" do
      commands = AiHelperCustomCommand.project_commands(@project.id)

      assert_not_includes commands, @global_cmd
      assert_includes commands, @project_cmd
      assert_not_includes commands, @user_common_cmd
      assert_not_includes commands, @user_project_cmd
    end

    should "return user common commands" do
      commands = AiHelperCustomCommand.user_common_commands(@user.id)

      assert_not_includes commands, @global_cmd
      assert_not_includes commands, @project_cmd
      assert_includes commands, @user_common_cmd
      assert_not_includes commands, @user_project_cmd
    end

    should "return user project commands" do
      commands = AiHelperCustomCommand.user_project_commands(@user.id, @project.id)

      assert_not_includes commands, @global_cmd
      assert_not_includes commands, @project_cmd
      assert_not_includes commands, @user_common_cmd
      assert_includes commands, @user_project_cmd
    end
  end

  context ".available_for" do
    setup do
      @global_cmd = AiHelperCustomCommand.create!(
        name: "global",
        prompt: "Global prompt",
        command_type: :global,
        user: @user
      )

      @project_cmd = AiHelperCustomCommand.create!(
        name: "project",
        prompt: "Project prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      @user_common_cmd = AiHelperCustomCommand.create!(
        name: "user_common",
        prompt: "User common prompt",
        command_type: :user,
        user_scope: :common,
        user: @user
      )

      @user_project_cmd = AiHelperCustomCommand.create!(
        name: "user_project",
        prompt: "User project prompt",
        command_type: :user,
        user_scope: :project_limited,
        project: @project,
        user: @user
      )
    end

    should "return all command types when project is specified" do
      commands = AiHelperCustomCommand.available_for(user: @user, project: @project)

      assert_includes commands, @global_cmd
      assert_includes commands, @project_cmd
      assert_includes commands, @user_common_cmd
      assert_includes commands, @user_project_cmd
    end

    should "return global and user common commands when project is nil" do
      commands = AiHelperCustomCommand.available_for(user: @user, project: nil)

      assert_includes commands, @global_cmd
      assert_not_includes commands, @project_cmd
      assert_includes commands, @user_common_cmd
      assert_not_includes commands, @user_project_cmd
    end

    should "not return other users commands" do
      commands = AiHelperCustomCommand.available_for(user: @another_user, project: @project)

      assert_includes commands, @global_cmd
      assert_includes commands, @project_cmd
      assert_not_includes commands, @user_common_cmd
      assert_not_includes commands, @user_project_cmd
    end
  end

  context ".find_command" do
    setup do
      @global_cmd = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Global prompt",
        command_type: :global,
        user: @user
      )
    end

    should "find global command by name" do
      command = AiHelperCustomCommand.find_command(name: "test", user: @user, project: nil)

      assert_equal @global_cmd, command
    end

    should "prioritize user command over project command" do
      AiHelperCustomCommand.create!(
        name: "priority",
        prompt: "Project prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      user_cmd = AiHelperCustomCommand.create!(
        name: "priority",
        prompt: "User prompt",
        command_type: :user,
        user_scope: :project_limited,
        project: @project,
        user: @user
      )

      command = AiHelperCustomCommand.find_command(name: "priority", user: @user, project: @project)

      assert_equal user_cmd, command
    end

    should "prioritize project command over global command" do
      AiHelperCustomCommand.create!(
        name: "priority",
        prompt: "Global prompt",
        command_type: :global,
        user: @user
      )

      project_cmd = AiHelperCustomCommand.create!(
        name: "priority",
        prompt: "Project prompt",
        command_type: :project,
        project: @project,
        user: @user
      )

      command = AiHelperCustomCommand.find_command(name: "priority", user: @user, project: @project)

      assert_equal project_cmd, command
    end

    should "find command regardless of input case" do
      command = AiHelperCustomCommand.find_command(name: "TEST", user: @user, project: nil)

      assert_equal @global_cmd, command

      command = AiHelperCustomCommand.find_command(name: "TeSt", user: @user, project: nil)

      assert_equal @global_cmd, command
    end

    should "return nil for non-existent command" do
      command = AiHelperCustomCommand.find_command(name: "nonexistent", user: @user, project: nil)

      assert_nil command
    end
  end

  context "#expand" do
    should "expand {input} variable" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Process this: {input}",
        command_type: :global,
        user: @user
      )

      result = command.expand(input: "some text", user: @user)

      assert_equal "Process this: some text", result
    end

    should "expand {project_name} variable" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Project: {project_name}",
        command_type: :project,
        project: @project,
        user: @user
      )

      result = command.expand(user: @user, project: @project)

      assert_equal "Project: #{@project.name}", result
    end

    should "expand {user_name} variable" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "User: {user_name}",
        command_type: :global,
        user: @user
      )

      result = command.expand(user: @user)

      assert_equal "User: #{@user.name}", result
    end

    should "expand {datetime} variable" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Date: {datetime}",
        command_type: :global,
        user: @user
      )

      datetime = Time.zone.parse("2026-02-01 12:00:00")
      result = command.expand(user: @user, datetime: datetime)

      assert_includes result, "2026-02-01"
    end

    should "expand multiple variables" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "User {user_name} in project {project_name}: {input}",
        command_type: :project,
        project: @project,
        user: @user
      )

      result = command.expand(input: "test data", user: @user, project: @project)

      assert_equal "User #{@user.name} in project #{@project.name}: test data", result
    end

    should "handle empty input" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Process: {input}",
        command_type: :global,
        user: @user
      )

      result = command.expand(user: @user)

      assert_equal "Process: ", result
    end

    should "handle missing project_name when project is nil" do
      command = AiHelperCustomCommand.create!(
        name: "test",
        prompt: "Project: {project_name}",
        command_type: :global,
        user: @user
      )

      result = command.expand(user: @user, project: nil)

      assert_equal "Project: ", result
    end
  end

  context "#editable_by?" do
    setup do
      @project.enable_module!(:ai_helper)
    end

    should "deny a nil user" do
      assert_not create_command(:global, user: @user).editable_by?(nil)
    end

    should "allow the creator of a global command who holds the permission" do
      grant_global_permission

      assert create_command(:global, user: @user).editable_by?(@user)
    end

    should "deny the creator of a global command who does not hold the permission" do
      command = create_command(:global, user: @user)

      assert_not command.editable_by?(@user)
    end

    should "deny a non-creator who holds the creation permission" do
      holder = member_with([ :manage_ai_helper_global_custom_commands, :view_ai_helper ], project: @project)
      command = create_command(:global, user: @user)

      assert_not command.editable_by?(holder)
      assert_not create_command(:project, name: "p-cmd", user: @user, project: @project).editable_by?(holder)
    end

    should "allow an administrator for any type" do
      admin = User.find(1)

      assert create_command(:global, user: @user).editable_by?(admin)
      assert create_command(:project, name: "p-cmd", user: @user, project: @project).editable_by?(admin)
      assert create_command(:user, name: "u-cmd", user: @user, user_scope: :common).editable_by?(admin)
    end

    should "follow view_ai_helper for the creator of a project command" do
      creator, role = create_member_with_exact_permissions([ :view_ai_helper ], project: @project)
      command = create_command(:project, user: creator, project: @project)

      assert command.editable_by?(creator)

      role.remove_permission!(:view_ai_helper)
      assert_not AiHelperCustomCommand.find(command.id).editable_by?(User.find(creator.id))
    end

    should "allow the creator of a common user command and deny others" do
      command = create_command(:user, user: @user, user_scope: :common)

      assert command.editable_by?(@user)
      assert_not command.editable_by?(@another_user)
    end

    should "deny the creator of a project-limited user command without view_ai_helper" do
      creator = member_with([ :view_issues ], project: @project)
      command = create_command(:user, user: creator, user_scope: :project_limited, project: @project)

      assert_not command.editable_by?(creator)
    end
  end

  context "selectable types and scopes" do
    setup do
      @project.enable_module!(:ai_helper)
      @admin = User.find(1)
      @plain = member_with([ :view_issues ], project: @project)
      @viewer = member_with([ :view_ai_helper ], project: @project)
      @global_holder = member_with([ :manage_ai_helper_global_custom_commands ], project: Project.find(2))
      @both = member_with([ :view_ai_helper, :manage_ai_helper_global_custom_commands ], project: @project)
    end

    should "offer only user commands to a user with no AI Helper permission" do
      assert_equal %w[user], AiHelperCustomCommand.selectable_command_types(user: @plain, project: @project)
      assert_equal %w[common], AiHelperCustomCommand.selectable_user_scopes(user: @plain, project: @project)
    end

    should "offer project and user commands with view_ai_helper in the project" do
      assert_equal %w[project user], AiHelperCustomCommand.selectable_command_types(user: @viewer, project: @project)
      assert_equal %w[common project_limited], AiHelperCustomCommand.selectable_user_scopes(user: @viewer, project: @project)
    end

    should "offer global commands to a holder of the global permission" do
      assert_equal %w[global user], AiHelperCustomCommand.selectable_command_types(user: @global_holder, project: @project)
      assert_equal %w[global project user], AiHelperCustomCommand.selectable_command_types(user: @both, project: @project)
    end

    should "offer every type and scope to an administrator in a project" do
      assert_equal %w[global project user], AiHelperCustomCommand.selectable_command_types(user: @admin, project: @project)
      assert_equal %w[common project_limited], AiHelperCustomCommand.selectable_user_scopes(user: @admin, project: @project)
    end

    should "not offer project commands or project-limited scope without a project" do
      assert_equal %w[global user], AiHelperCustomCommand.selectable_command_types(user: @admin, project: nil)
      assert_equal %w[common], AiHelperCustomCommand.selectable_user_scopes(user: @admin, project: nil)
      assert_equal %w[user], AiHelperCustomCommand.selectable_command_types(user: @viewer, project: nil)
      assert_equal %w[common], AiHelperCustomCommand.selectable_user_scopes(user: @viewer, project: nil)
    end
  end

  context "global custom command permission" do
    should "not be granted to any existing role" do
      assert(Role.all.none? { |role| role.permissions.include?(:manage_ai_helper_global_custom_commands) })
    end

    should "be registered as a logged-in permission of the ai_helper module with a label in en and ja" do
      permission = Redmine::AccessControl.permission(:manage_ai_helper_global_custom_commands)

      assert_not_nil permission
      assert_equal :ai_helper, permission.project_module
      assert_not permission.public?
      assert_not permission.require_member?
      assert permission.require_loggedin?
      %i[en ja].each do |locale|
        assert I18n.exists?(:permission_manage_ai_helper_global_custom_commands, locale), locale
      end
    end
  end

  context "permitted_for?" do
    setup do
      @project.enable_module!(:ai_helper)
      @admin = User.find(1)
    end

    should "allow a global command for a non-admin holding the permission in another project" do
      user = member_with([ :manage_ai_helper_global_custom_commands ], project: Project.find(2))

      assert build_command(:global).permitted_for?(user)
    end

    should "deny a global command without the permission" do
      user = member_with([ :view_ai_helper ], project: @project)

      assert_not build_command(:global).permitted_for?(user)
    end

    should "allow a global command for an administrator" do
      assert build_command(:global).permitted_for?(@admin)
    end

    should "allow a project command with view_ai_helper" do
      user = member_with([ :view_ai_helper ], project: @project)

      assert build_command(:project, project: @project).permitted_for?(user)
    end

    should "deny a project command without view_ai_helper" do
      user = member_with([ :view_issues ], project: @project)

      assert_not build_command(:project, project: @project).permitted_for?(user)
    end

    should "deny a project command without a project" do
      assert_not build_command(:project).permitted_for?(@admin)
    end

    should "deny a project command when the module is disabled, even for an administrator" do
      @project.disable_module!(:ai_helper)

      assert_not build_command(:project, project: @project.reload).permitted_for?(@admin)
    end

    should "deny a project command for an archived project, even for an administrator" do
      @project.update_column(:status, Project::STATUS_ARCHIVED)

      assert_not build_command(:project, project: Project.find(@project.id)).permitted_for?(@admin)
    end

    should "apply the project rule to a project-limited user command" do
      allowed = member_with([ :view_ai_helper ], project: @project)
      denied = member_with([ :view_issues ], project: @project)
      command = build_command(:user, user_scope: :project_limited, project: @project)

      assert command.permitted_for?(allowed)
      assert_not command.permitted_for?(denied)
      assert_not build_command(:user, user_scope: :project_limited).permitted_for?(@admin)
    end

    should "allow a common user command for any logged-in user" do
      assert build_command(:user, user_scope: :common).permitted_for?(@another_user)
      assert_not build_command(:user, user_scope: :common).permitted_for?(User.anonymous)
    end

    should "raise for an unknown type or scope" do
      command = build_command(:global)
      command.stubs(:command_type).returns("bogus")
      assert_raises(ArgumentError) { command.permitted_for?(@admin) }

      user_command = build_command(:user, user_scope: :common)
      user_command.stubs(:user_scope).returns("bogus")
      assert_raises(ArgumentError) { user_command.permitted_for?(@admin) }
    end
  end

  context "blank command_type or user_scope" do
    should "not be authorizable without a type, or a user command without a scope" do
      assert_not build_command(nil).authorizable?
      assert_not build_command(:user, user_scope: nil).authorizable?
      assert build_command(:global).authorizable?
      assert build_command(:user, user_scope: :common).authorizable?
    end

    should "require a user scope for a user command" do
      command = build_command(:user, user_scope: nil)

      assert_not command.valid?
      assert command.errors[:user_scope].present?
      assert build_command(:global).valid?
    end

    should "let the creator of an existing user command without a scope edit it, but not another user" do
      command = create_command(:user, user: @user, user_scope: :common)
      command.update_column(:user_scope, nil)
      command = AiHelperCustomCommand.find(command.id)

      assert command.editable_by?(@user)
      assert_not command.editable_by?(@another_user)
    end
  end

  context "#permitted_for? in a closed project" do
    should "deny an administrator for project-bound commands" do
      @project.enable_module!(:ai_helper)
      @project.update_column(:status, Project::STATUS_CLOSED)

      assert_not build_command(:project, project: Project.find(@project.id)).permitted_for?(User.find(1))
    end
  end

  context "#project_bound?" do
    should "be true for project and project-limited user commands only" do
      assert build_command(:project, project: @project).project_bound?
      assert build_command(:user, user_scope: :project_limited, project: @project).project_bound?
      assert_not build_command(:user, user_scope: :common).project_bound?
      assert_not build_command(:global).project_bound?
    end
  end

  private

  def create_command(type, name: "edit-test", user:, user_scope: nil, project: nil)
    AiHelperCustomCommand.create!(name: name, prompt: "p", command_type: type, user_scope: user_scope,
                                  project: project, user: user)
  end

  # Role 1 is the role that makes user 2 a member of project 1
  def grant_global_permission
    Role.find(1).add_permission!(:manage_ai_helper_global_custom_commands)
  end

  def build_command(type, user_scope: nil, project: nil)
    AiHelperCustomCommand.new(
      name: "perm-test", prompt: "p", command_type: type,
      user_scope: user_scope, project: project, user: @user
    )
  end

  def member_with(permissions, project:)
    create_member_with_exact_permissions(permissions, project: project).first
  end
end
