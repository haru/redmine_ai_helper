require File.expand_path("../../../test_helper", __FILE__)

module AiHelper
  class CustomCommandsControllerTest < ActionController::TestCase
    fixtures :users, :projects, :roles, :members, :member_roles

    def setup
      @controller = AiHelper::CustomCommandsController.new
      @request = ActionController::TestRequest.create(@controller.class)
      @response = ActionDispatch::TestResponse.new

      @user = User.find(2)
      @request.session[:user_id] = @user.id
      @project = Project.find(1)

      # Grant view_ai_helper permission to the user's role
      Role.find(1).add_permission!(:view_ai_helper)
      @project.enable_module!(:ai_helper)

      # Create test commands
      @global_command = AiHelperCustomCommand.create!(
        name: "global-test",
        prompt: "Global test prompt",
        command_type: :global,
        user_id: @user.id
      )

      @project_command = AiHelperCustomCommand.create!(
        name: "project-test",
        prompt: "Project test prompt",
        command_type: :project,
        project_id: @project.id,
        user_id: @user.id
      )

      @user_command = AiHelperCustomCommand.create!(
        name: "user-test",
        prompt: "User test prompt",
        command_type: :user,
        user_scope: :common,
        user_id: @user.id
      )
    end

    context "authorization on project URLs" do
      should "forbid new and create in a project where the user lacks view_ai_helper" do
        user = project_member([ :view_issues ])
        @request.session[:user_id] = user.id

        get :new, params: { id: @project.id }
        assert_response :forbidden

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("denied-one") }
        end
        assert_response :forbidden
      end

      should "forbid edit, update and destroy in a project where the user lacks view_ai_helper" do
        user = project_member([ :view_issues ])
        command = AiHelperCustomCommand.create!(name: "own-project", prompt: "p", command_type: :project,
                                                project: @project, user: user)
        @request.session[:user_id] = user.id

        get :edit, params: { id: @project.id, custom_command_id: command.id }
        assert_response :forbidden

        patch :update, params: { id: @project.id, custom_command_id: command.id,
                                 ai_helper_custom_command: { prompt: "changed" } }
        assert_response :forbidden
        assert_equal "p", command.reload.prompt

        assert_no_difference "AiHelperCustomCommand.count" do
          delete :destroy, params: { id: @project.id, custom_command_id: command.id }
        end
        assert_response :forbidden
      end

      should "let a non-admin holding only view_ai_helper create a project command" do
        user = project_member([ :view_ai_helper ])
        @request.session[:user_id] = user.id

        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("allowed-one") }
        end

        assert_equal @project.id, AiHelperCustomCommand.last.project_id
        assert_equal user.id, AiHelperCustomCommand.last.user_id
      end

      should "let an administrator create a project command" do
        @request.session[:user_id] = 1

        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("admin-one") }
        end
      end

      should "forbid an administrator when the module is disabled" do
        @project.disable_module!(:ai_helper)
        @request.session[:user_id] = 1

        get :new, params: { id: @project.id }
        assert_response :forbidden

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("mod-off") }
        end
        assert_response :forbidden
      end

      should "forbid an administrator in an archived project" do
        @project.update_column(:status, Project::STATUS_ARCHIVED)
        @request.session[:user_id] = 1

        get :new, params: { id: @project.id }
        assert_response :forbidden

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("archived") }
        end
        assert_response :forbidden
      end

      should "forbid an administrator in a closed project" do
        @project.update_column(:status, Project::STATUS_CLOSED)
        @request.session[:user_id] = 1

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: project_command_params("closed") }
        end
        assert_response :forbidden
      end
    end

    context "commands that belong to another project" do
      setup do
        @other_project = Project.find(2)
        @other_project.enable_module!(:ai_helper)
        @creator = project_member([ :view_ai_helper ])
        create_member_with_exact_permissions([ :view_ai_helper ], project: @other_project, user: @creator)
        @q_command = AiHelperCustomCommand.create!(name: "q-command", prompt: "q", command_type: :project,
                                                   project: @other_project, user: @creator)
        @q_limited = AiHelperCustomCommand.create!(name: "q-limited", prompt: "q", command_type: :user,
                                                   user_scope: :project_limited, project: @other_project,
                                                   user: @creator)
        @request.session[:user_id] = @creator.id
      end

      should "answer 404 for edit, update and destroy from another project's URL" do
        [ @q_command, @q_limited ].each do |command|
          get :edit, params: { id: @project.id, custom_command_id: command.id }
          assert_response :not_found

          patch :update, params: { id: @project.id, custom_command_id: command.id,
                                   ai_helper_custom_command: { prompt: "moved" } }
          assert_response :not_found

          assert_no_difference "AiHelperCustomCommand.count" do
            delete :destroy, params: { id: @project.id, custom_command_id: command.id }
          end
          assert_response :not_found

          command.reload
          assert_equal @other_project.id, command.project_id
          assert_equal "q", command.prompt
        end
      end

      should "answer 404 for edit, update and destroy from a URL without a project" do
        [ @q_command, @q_limited ].each do |command|
          get :edit, params: { id: command.id }
          assert_response :not_found

          patch :update, params: { id: command.id, ai_helper_custom_command: { prompt: "moved" } }
          assert_response :not_found

          assert_no_difference "AiHelperCustomCommand.count" do
            delete :destroy, params: { id: command.id }
          end
          assert_response :not_found

          assert_equal @other_project.id, command.reload.project_id
        end
      end

      should "update from the command's own project URL" do
        patch :update, params: { id: @other_project.id, custom_command_id: @q_command.id,
                                 ai_helper_custom_command: { prompt: "updated" } }

        assert_redirected_to ai_helper_dashboard_path(@other_project, tab: "custom_commands")
        assert_equal "updated", @q_command.reload.prompt
        assert_equal @other_project.id, @q_command.project_id
      end

      should "still load a common user command and a global command from any URL" do
        common = AiHelperCustomCommand.create!(name: "my-common", prompt: "c", command_type: :user,
                                               user_scope: :common, user: @creator)
        get :edit, params: { id: @project.id, custom_command_id: common.id }
        assert_response :success
        get :edit, params: { id: common.id }
        assert_response :success

        @request.session[:user_id] = 1
        get :edit, params: { id: @project.id, custom_command_id: @global_command.id }
        assert_response :success
        get :edit, params: { id: @global_command.id }
        assert_response :success
      end

      should "forbid moving a common user command to a project command without a project URL" do
        common = AiHelperCustomCommand.create!(name: "my-common", prompt: "c", command_type: :user,
                                               user_scope: :common, user: @creator)

        patch :update, params: { id: common.id,
                                 ai_helper_custom_command: { command_type: "project" } }

        assert_response :forbidden
        common.reload
        assert_equal "user", common.command_type
        assert_nil common.project_id
      end
    end

    # A common user command is not tied to a project and the user is its creator,
    # so only the view_ai_helper check of a project URL can refuse these requests.
    context "common user commands on a project URL without view_ai_helper" do
      setup do
        @plain = project_member([ :view_issues ])
        @request.session[:user_id] = @plain.id
        @common = AiHelperCustomCommand.create!(name: "plain-common", prompt: "p", command_type: :user,
                                                user_scope: :common, user: @plain)
      end

      should "forbid create" do
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: common_command_params("plain-new") }
        end
        assert_response :forbidden
      end

      should "forbid edit, update and destroy" do
        get :edit, params: { id: @project.id, custom_command_id: @common.id }
        assert_response :forbidden

        patch :update, params: { id: @project.id, custom_command_id: @common.id,
                                 ai_helper_custom_command: { prompt: "changed" } }
        assert_response :forbidden
        assert_equal "p", @common.reload.prompt
        assert_nil @common.project_id

        assert_no_difference "AiHelperCustomCommand.count" do
          delete :destroy, params: { id: @project.id, custom_command_id: @common.id }
        end
        assert_response :forbidden
      end

      should "forbid an administrator in a closed project" do
        @project.update_column(:status, Project::STATUS_CLOSED)
        @request.session[:user_id] = 1

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: common_command_params("closed-common") }
        end
        assert_response :forbidden
      end

      should "forbid an administrator when the module is disabled or the project is archived" do
        @request.session[:user_id] = 1
        @project.disable_module!(:ai_helper)

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: common_command_params("off-common") }
        end
        assert_response :forbidden

        @project.enable_module!(:ai_helper)
        @project.update_column(:status, Project::STATUS_ARCHIVED)

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: common_command_params("arch-common") }
        end
        assert_response :forbidden
      end
    end

    context "non-admin owners of project-bound commands on the project's own URL" do
      setup do
        @owner = project_member([ :view_ai_helper ])
        @request.session[:user_id] = @owner.id
      end

      should "edit and delete a project command" do
        command = AiHelperCustomCommand.create!(name: "own-project", prompt: "p", command_type: :project,
                                                project: @project, user: @owner)

        get :edit, params: { id: @project.id, custom_command_id: command.id }
        assert_response :success

        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @project.id, custom_command_id: command.id }
        end
        assert_redirected_to ai_helper_dashboard_path(@project, tab: "custom_commands")
      end

      should "update and delete a project-limited user command" do
        command = AiHelperCustomCommand.create!(name: "own-limited", prompt: "p", command_type: :user,
                                                user_scope: :project_limited, project: @project, user: @owner)

        patch :update, params: { id: @project.id, custom_command_id: command.id,
                                 ai_helper_custom_command: { prompt: "changed" } }
        assert_redirected_to ai_helper_dashboard_path(@project, tab: "custom_commands")
        assert_equal "changed", command.reload.prompt
        assert_equal @project.id, command.project_id

        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @project.id, custom_command_id: command.id }
        end
      end
    end

    # Rails casts a blank enum value to nil, which the authorization check must
    # not turn into a server error: the request ends in a validation error.
    context "blank command_type or user_scope" do
      should "show a validation error on create when command_type is blank" do
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id,
                                  ai_helper_custom_command: { name: "blank-type", prompt: "P", command_type: "" } }
        end
        assert_response :success
        assert_select "#errorExplanation"
      end

      should "show a validation error on create when a user command has a blank user_scope" do
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id,
                                  ai_helper_custom_command: { name: "blank-scope", prompt: "P",
                                                              command_type: "user", user_scope: "" } }
        end
        assert_response :success
        assert_select "#errorExplanation"
      end

      should "show a validation error on update when command_type is blank and keep the record" do
        patch :update, params: { id: @project.id, custom_command_id: @project_command.id,
                                 ai_helper_custom_command: { command_type: "" } }

        assert_response :success
        assert_select "#errorExplanation"
        assert_equal "project", @project_command.reload.command_type
      end

      should "let the creator list, edit and delete an existing user command without a scope" do
        @user_command.update_column(:user_scope, nil)

        get :index
        assert_response :success

        get :edit, params: { id: @user_command.id }
        assert_response :success

        patch :update, params: { id: @user_command.id,
                                 ai_helper_custom_command: { user_scope: "common" } }
        assert_response :redirect
        assert_equal "common", @user_command.reload.user_scope

        @user_command.update_column(:user_scope, nil)
        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @user_command.id }
        end
      end
    end

    # The form never offers these, so the request is crafted: no project, no command.
    context "project-bound types sent without a project" do
      should "forbid a project command and a project-limited user command" do
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { ai_helper_custom_command: project_command_params("no-project-1") }
          assert_response :forbidden

          post :create, params: { ai_helper_custom_command: { name: "no-project-2", prompt: "P",
                                                              command_type: "user",
                                                              user_scope: "project_limited" } }
          assert_response :forbidden
        end
      end
    end

    context "global commands" do
      setup do
        @plain_user = project_member([ :view_ai_helper ])
      end

      should "forbid creating a global command without the permission, from a project URL and from none" do
        @request.session[:user_id] = @plain_user.id

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: global_command_params("g-denied-1") }
          assert_response :forbidden
          post :create, params: { ai_helper_custom_command: global_command_params("g-denied-2") }
          assert_response :forbidden
        end
      end

      should "let a non-admin holding the permission through a role in another project create one" do
        holder = project_member([ :manage_ai_helper_global_custom_commands ], project: Project.find(2))
        @request.session[:user_id] = holder.id

        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: { ai_helper_custom_command: global_command_params("g-allowed") }
        end

        assert_equal "global", AiHelperCustomCommand.last.command_type
        assert_equal holder.id, AiHelperCustomCommand.last.user_id
      end

      should "forbid changing a user command to global without the permission" do
        command = AiHelperCustomCommand.create!(name: "to-global", prompt: "p", command_type: :user,
                                                user_scope: :common, user: @plain_user)
        @request.session[:user_id] = @plain_user.id

        patch :update, params: { id: command.id, ai_helper_custom_command: { command_type: "global" } }

        assert_response :forbidden
        assert_equal "user", command.reload.command_type
      end

      should "let an administrator create a global command" do
        @request.session[:user_id] = 1

        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: { ai_helper_custom_command: global_command_params("g-admin") }
        end
      end

      should "require view_ai_helper on a project URL even for a holder of the global permission" do
        holder = project_member([ :manage_ai_helper_global_custom_commands ])
        @request.session[:user_id] = holder.id

        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: { id: @project.id, ai_helper_custom_command: global_command_params("g-no-view") }
        end
        assert_response :forbidden

        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: { ai_helper_custom_command: global_command_params("g-no-project") }
        end
      end
    end

    context "editing shared commands" do
      setup do
        @creator, @holder_role = create_member_with_exact_permissions(
          [ :manage_ai_helper_global_custom_commands ], project: Project.find(2)
        )
        @shared = AiHelperCustomCommand.create!(name: "shared-cmd", prompt: "orig", command_type: :global,
                                                user: @creator)
        @request.session[:user_id] = @creator.id
      end

      should "let a creator who holds the permission update and delete" do
        patch :update, params: { id: @shared.id, ai_helper_custom_command: { prompt: "new" } }
        assert_redirected_to custom_commands_path
        assert_equal "new", @shared.reload.prompt

        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @shared.id }
        end
      end

      should "forbid a creator who lost the permission from updating and deleting" do
        @holder_role.remove_permission!(:manage_ai_helper_global_custom_commands)

        patch :update, params: { id: @shared.id, ai_helper_custom_command: { prompt: "new" } }
        assert_response :forbidden
        assert_equal "orig", @shared.reload.prompt

        assert_no_difference "AiHelperCustomCommand.count" do
          delete :destroy, params: { id: @shared.id }
        end
        assert_response :forbidden
      end

      should "forbid a non-creator who holds the permission" do
        other = User.generate!
        Member.create!(principal: other, project: Project.find(2), roles: [ @holder_role ])
        @request.session[:user_id] = other.id

        patch :update, params: { id: @shared.id, ai_helper_custom_command: { prompt: "new" } }
        assert_response :forbidden

        assert_no_difference "AiHelperCustomCommand.count" do
          delete :destroy, params: { id: @shared.id }
        end
        assert_response :forbidden
        assert_equal "orig", @shared.reload.prompt
      end

      should "let an administrator update and delete another user's command" do
        @request.session[:user_id] = 1

        patch :update, params: { id: @shared.id, ai_helper_custom_command: { prompt: "by admin" } }
        assert_redirected_to custom_commands_path
        assert_equal "by admin", @shared.reload.prompt

        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @shared.id }
        end
      end
    end

    context "form choices and links" do
      setup do
        @request.session[:user_id] = project_member([ :view_ai_helper ]).id
      end

      should "not offer global commands without the permission" do
        get :new, params: { id: @project.id }

        assert_response :success
        assert_select "select#ai_helper_custom_command_command_type" do
          assert_select "option[value=project]", 1
          assert_select "option[value=user]", 1
          assert_select "option[value=global]", 0
        end
      end

      should "offer global commands with the permission held through another project" do
        holder = project_member([ :manage_ai_helper_global_custom_commands ], project: Project.find(2))
        @request.session[:user_id] = holder.id

        get :new

        assert_response :success
        assert_select "select#ai_helper_custom_command_command_type" do
          assert_select "option[value=global]", 1
        end
      end

      should "not offer project commands or the project-limited scope outside a project" do
        get :new

        assert_response :success
        assert_select "select#ai_helper_custom_command_command_type" do
          assert_select "option[value=user]", 1
          assert_select "option[value=project]", 0
        end
        assert_select "select#ai_helper_custom_command_user_scope" do
          assert_select "option[value=common]", 1
          assert_select "option[value=project_limited]", 0
        end
      end

      should "offer the project-limited scope inside a project" do
        get :new, params: { id: @project.id }

        assert_select "select#ai_helper_custom_command_user_scope" do
          assert_select "option[value=project_limited]", 1
        end
      end

      should "offer an administrator editing another user's command its current type" do
        @request.session[:user_id] = 1

        get :edit, params: { id: @project.id, custom_command_id: @project_command.id }

        assert_response :success
        assert_select "select#ai_helper_custom_command_command_type option[selected][value=project]", 1
      end

      should "show edit and delete links on the project tab only to the creator and administrators" do
        viewer = project_member([ :view_ai_helper ])
        creator = project_member([ :view_ai_helper ])
        command = AiHelperCustomCommand.create!(name: "tab-cmd", prompt: "p", command_type: :project,
                                                project: @project, user: creator)

        get_dashboard_tab(viewer)
        edit_path = edit_project_custom_command_path(@project, command)
        assert_select "a[href=?]", new_project_custom_command_path(@project), count: 1
        assert_select "a[href=?]", edit_path, count: 0
        assert_select "table", minimum: 1

        get_dashboard_tab(creator)
        assert_select "a[href=?]", edit_path, count: 1
      end

      should "hide edit and delete links in the list outside a project from non-creators" do
        creator = project_member([ :manage_ai_helper_global_custom_commands ], project: Project.find(2))
        command = AiHelperCustomCommand.create!(name: "list-cmd", prompt: "p", command_type: :global, user: creator)

        get :index
        edit_path = edit_custom_command_path(command)
        assert_select "table", minimum: 1
        assert_select "a[href=?]", edit_path, count: 0

        @request.session[:user_id] = creator.id
        get :index
        assert_select "a[href=?]", edit_path, count: 1
      end
    end

    context "GET index" do
      should "redirect to dashboard for project context" do
        @user.stubs(:allowed_to?).returns(true)
        User.stubs(:current).returns(@user)
        # Use project_id param since no project-scoped index route exists;
        # find_project still handles params[:project_id] for backward compatibility
        get :index, params: { project_id: @project.id }

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "custom_commands")
      end

      should "show commands without project" do
        get :index

        assert_response :success
        assert_not_nil assigns(:commands)
        assert_not_nil assigns(:grouped_commands)
      end

      should "require login" do
        @request.session[:user_id] = nil
        get :index, params: { id: @project.id }

        assert_response :found
      end
    end

    context "GET available" do
      should "return commands as JSON" do
        @user.stubs(:allowed_to?).returns(true)
        User.stubs(:current).returns(@user)
        get :available, params: { id: @project.id, format: :json }

        assert_response :success
        json = JSON.parse(response.body)

        assert_not_nil json["commands"]
        assert_kind_of Array, json["commands"]
      end

      should "filter by prefix" do
        @user.stubs(:allowed_to?).returns(true)
        User.stubs(:current).returns(@user)
        get :available, params: {
                      id: @project.id,
                      prefix: "global",
                      format: :json
                    }

        assert_response :success
        json = JSON.parse(response.body)

        assert_equal 1, json["commands"].select { |c| c["name"].start_with?("global") }.count
      end

      should "work without project" do
        @user.stubs(:logged?).returns(true)
        @user.stubs(:allowed_to?).returns(true)
        User.stubs(:current).returns(@user)
        get :available, params: { format: :json }

        assert_response :success
        json = JSON.parse(response.body)

        assert_not_nil json["commands"]
      end

      should "include description in available commands JSON" do
        @global_command.update!(description: "Test description")
        @user.stubs(:allowed_to?).returns(true)
        User.stubs(:current).returns(@user)
        get :available, params: { id: @project.id, format: :json }

        assert_response :success
        json = JSON.parse(response.body)
        command = json["commands"].find { |c| c["name"] == "global-test" }

        assert_not_nil command
        assert_equal "Test description", command["description"]
      end
    end

    context "GET new" do
      should "render new form for project" do
        get :new, params: { id: @project.id }

        assert_response :success
        assert_not_nil assigns(:command)
        assert_equal @project, assigns(:command).project
      end

      should "render new form without project" do
        get :new

        assert_response :success
        assert_not_nil assigns(:command)
        assert_nil assigns(:command).project
      end
    end

    context "POST create" do
      should "create global command" do
        grant_global_permission
        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: {
                     ai_helper_custom_command: {
                       name: "new-global",
                       prompt: "New global prompt",
                       command_type: "global"
                     }
                   }
        end
        assert_redirected_to custom_commands_path

        command = AiHelperCustomCommand.last

        assert_equal "new-global", command.name
        assert_equal "global", command.command_type
        assert_equal @user.id, command.user_id
      end

      should "create project command" do
        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: {
                     id: @project.id,
                     ai_helper_custom_command: {
                       name: "new-project",
                       prompt: "New project prompt",
                       command_type: "project"
                     }
                   }
        end
        assert_redirected_to ai_helper_dashboard_path(@project, tab: "custom_commands")

        command = AiHelperCustomCommand.last

        assert_equal "new-project", command.name
        assert_equal "project", command.command_type
        assert_equal @project.id, command.project_id
      end

      should "create user command" do
        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: {
                     ai_helper_custom_command: {
                       name: "new-user",
                       prompt: "New user prompt",
                       command_type: "user",
                       user_scope: "common"
                     }
                   }
        end
        assert_redirected_to custom_commands_path

        command = AiHelperCustomCommand.last

        assert_equal "new-user", command.name
        assert_equal "user", command.command_type
        assert_equal "common", command.user_scope
      end

      should "validate command name uniqueness" do
        grant_global_permission
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: {
                     ai_helper_custom_command: {
                       name: "global-test",
                       prompt: "Duplicate prompt",
                       command_type: "global"
                     }
                   }
        end
        assert_response :success
        assert_not_nil assigns(:command).errors[:name]
      end

      should "validate required fields" do
        grant_global_permission
        assert_no_difference "AiHelperCustomCommand.count" do
          post :create, params: {
                     ai_helper_custom_command: {
                       name: "",
                       prompt: "",
                       command_type: "global"
                     }
                   }
        end
        assert_response :success
        assert_not_nil assigns(:command).errors[:name]
        assert_not_nil assigns(:command).errors[:prompt]
      end

      should "create command with description" do
        grant_global_permission
        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: {
            ai_helper_custom_command: {
              name: "with-desc",
              prompt: "Test prompt",
              description: "A helpful command",
              command_type: "global"
            }
          }
        end
        assert_redirected_to custom_commands_path

        command = AiHelperCustomCommand.last

        assert_equal "with-desc", command.name
        assert_equal "A helpful command", command.description
      end

      should "create command without description" do
        grant_global_permission
        assert_difference "AiHelperCustomCommand.count", 1 do
          post :create, params: {
            ai_helper_custom_command: {
              name: "no-desc",
              prompt: "Test prompt",
              command_type: "global"
            }
          }
        end
        assert_redirected_to custom_commands_path

        command = AiHelperCustomCommand.last

        assert_nil command.description
      end
    end

    context "GET edit" do
      should "render edit form" do
        grant_global_permission
        get :edit, params: { id: @global_command.id }

        assert_response :success
        assert_equal @global_command, assigns(:command)
      end

      should "not allow non-creator to edit" do
        other_user = User.find(3)
        @request.session[:user_id] = other_user.id

        get :edit, params: { id: @global_command.id }

        assert_response :forbidden
      end
    end

    context "PATCH update" do
      should "update command" do
        grant_global_permission
        patch :update, params: {
                   id: @global_command.id,
                   ai_helper_custom_command: {
                     prompt: "Updated prompt"
                   }
                 }

        assert_redirected_to custom_commands_path

        @global_command.reload

        assert_equal "Updated prompt", @global_command.prompt
      end

      should "not allow non-creator to update" do
        other_user = User.find(3)
        @request.session[:user_id] = other_user.id

        patch :update, params: {
                   id: @global_command.id,
                   ai_helper_custom_command: {
                     prompt: "Hacked prompt"
                   }
                 }

        assert_response :forbidden

        @global_command.reload

        assert_not_equal "Hacked prompt", @global_command.prompt
      end

      should "validate on update" do
        grant_global_permission
        patch :update, params: {
                   id: @global_command.id,
                   ai_helper_custom_command: {
                     name: ""
                   }
                 }

        assert_response :success
        assert_not_nil assigns(:command).errors[:name]
      end
    end

    context "DELETE destroy" do
      should "delete command" do
        grant_global_permission
        assert_difference "AiHelperCustomCommand.count", -1 do
          delete :destroy, params: { id: @global_command.id }
        end
        assert_redirected_to custom_commands_path
      end

      should "not allow non-creator to delete" do
        other_user = User.find(3)
        @request.session[:user_id] = other_user.id

        assert_no_difference "AiHelperCustomCommand.count" do
          delete :destroy, params: { id: @global_command.id }
        end
        assert_response :forbidden
      end

      should "redirect to project path when in project context" do
        delete :destroy, params: {
                    id: @project.id,
                    custom_command_id: @project_command.id
                  }

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "custom_commands")
      end
    end

    private

    # Renders the project dashboard's custom commands tab for the user, with
    # the dashboard controller in place of this one.
    def get_dashboard_tab(user)
      @controller = AiHelperDashboardController.new
      @request.session[:user_id] = user.id
      get :index, params: { id: @project.id, tab: "custom_commands" }
      assert_response :success
    end

    # Gives the signed-in user 2 the global custom command permission through
    # the role that makes them a member of project 1.
    def grant_global_permission
      Role.find(1).add_permission!(:manage_ai_helper_global_custom_commands)
    end

    # Creates a non-admin member of the project whose role holds exactly the
    # given permissions (no stubbing of allowed_to?).
    def project_member(permissions, project: @project)
      create_member_with_exact_permissions(permissions, project: project).first
    end

    def global_command_params(name)
      { name: name, prompt: "Prompt", command_type: "global" }
    end

    def project_command_params(name)
      { name: name, prompt: "Prompt", command_type: "project" }
    end

    def common_command_params(name)
      { name: name, prompt: "Prompt", command_type: "user", user_scope: "common" }
    end
  end
end
