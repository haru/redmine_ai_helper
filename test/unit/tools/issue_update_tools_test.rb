require File.expand_path("../../../test_helper", __FILE__)

class IssueUpdateToolsTest < ActiveSupport::TestCase
  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :issue_categories, :versions, :custom_fields, :issue_relations,
           :enabled_modules, :roles, :members, :member_roles

  def setup
    @provider = RedmineAiHelper::Tools::IssueUpdateTools.new
    User.current = User.find(1)
    # The issue write tools require the ai_helper module on the target project
    # (project 1) in addition to Redmine's own add_issues/edit_issues permissions.
    EnabledModule.create!(project_id: 1, name: "ai_helper")
  end

  context "project scope" do
    setup do
      EnabledModule.where(project_id: 1, name: "ai_helper").destroy_all
      Project.find(1).reload
    end

    should "refuse to create an issue in a module-disabled project when all_projects_scope is OFF" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(false)

      assert_raises(RuntimeError) do
        @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "scope denied", description: "test description")
      end
    end

    should "refuse to update an issue in a module-disabled project when all_projects_scope is OFF" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(false)
      original_subject = Issue.find(1).subject

      assert_raises(RuntimeError) do
        @provider.update_issue(issue_id: 1, subject: "scope denied")
      end
      assert_equal original_subject, Issue.find(1).subject
    end

    should "create an issue in a module-disabled project when all_projects_scope is ON" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(true)

      response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "scope allowed", description: "test description")

      assert_predicate response[:id], :present?
    end
  end

  context "IssueUpdateTools" do
    context "create_new_issue" do
      should "create issue" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description")

        assert_predicate response[:id], :present?
      end

      should "return error with invalid project" do
        assert_raises(RuntimeError, "Project not found. id = 999") do
          @provider.create_new_issue(project_id: 999, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description")
        end
      end

      should "return error with invalid tracker" do
        assert_raises(RuntimeError, "Tracker not found. id = 999") do
          @provider.create_new_issue(project_id: 1, tracker_id: 999, status_id: 1, subject: "test issue", description: "test description")
        end
      end

      should "return error with invalid subject" do
        assert_raises(RuntimeError, "Subject can't be blank") do
          @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "", description: "test description")
        end
      end

      should "create issue with custom fields" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description", custom_fields: [ { field_id: 1, value: "MySQL" } ])

        assert_predicate response[:id], :present?
      end

      should "create issue with string-key custom fields from RubyLLM" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "string key cf", custom_fields: [ { "field_id" => 1, "value" => "MySQL" } ])
        issue = Issue.find(response[:id])

        assert_equal "MySQL", issue.custom_field_values.find { |cfv| cfv.custom_field_id == 1 }.value
      end

      should "create issue with string-key relations from RubyLLM" do
        target = Issue.find(3)
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "string key relation", relations: [ { "issue_id" => target.id, "relation_type" => "relates" } ])
        created_issue = Issue.find(response[:id])

        assert(created_issue.relations.any? { |r| (r.issue_from_id == created_issue.id && r.issue_to_id == target.id) || (r.issue_from_id == target.id && r.issue_to_id == created_issue.id) })
      end

      should "create issue when custom_fields contains nil field_id" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test nil field_id", custom_fields: [ { field_id: nil, value: "x" } ])

        assert_predicate response[:id], :present?
      end

      should "create issue with mixed nil and valid field_ids, processing only valid ones" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test mixed field_ids", custom_fields: [ { field_id: nil, value: "skip me" }, { field_id: 1, value: "MySQL" } ])

        assert_predicate response[:id], :present?
        issue = Issue.find(response[:id])

        assert_equal "MySQL", issue.custom_field_values.find { |cfv| cfv.custom_field_id == 1 }.value
      end

      should "log warn when custom_fields contains nil field_id" do
        logger = mock("logger")
        logger.expects(:warn).at_least_once
        @provider.stubs(:ai_helper_logger).returns(logger)
        @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test warn log", custom_fields: [ { field_id: nil, value: "x" } ])
      end

      should "create issue when custom_fields contains nonexistent field_id" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test nonexistent field_id", custom_fields: [ { field_id: 99999, value: "x" } ])

        assert_predicate response[:id], :present?
      end

      should "create issue when optional id fields are nil" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test nil optional ids", priority_id: nil, category_id: nil, version_id: nil, assigned_to_id: nil)

        assert_predicate response[:id], :present?
      end

      context "validate_only is true" do
        should "validate issue" do
          response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description", validate_only: true)

          assert_nil response[:issue_id]
        end

        should "return error with invalid project" do
          assert_raises(RuntimeError, "Validation failed") do
            @provider.create_new_issue(project_id: 999, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description", validate_only: true)
          end
        end
      end

      context "parent_issue_id" do
        should "set parent when valid parent_issue_id is provided" do
          parent = Issue.find(1)
          response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "child issue", parent_issue_id: parent.id)
          created_issue = Issue.find(response[:id])

          assert_equal parent.id, created_issue.parent_id
        end

        should "raise error when parent_issue_id does not exist" do
          assert_raises(RuntimeError) do
            @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "child issue", parent_issue_id: 99999)
          end
        end

        should "skip parent assignment when parent_issue_id is nil" do
          response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "no parent issue", parent_issue_id: nil)

          assert_predicate response[:id], :present?
          issue = Issue.find(response[:id])

          assert_nil issue.parent_issue_id
        end

        should "validate parent_issue_id existence when validate_only is true without saving" do
          parent = Issue.find(1)
          count_before = Issue.count
          @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "validate only child", parent_issue_id: parent.id, validate_only: true)

          assert_equal count_before, Issue.count
        end

        should "raise error for non-existent parent_issue_id when validate_only is true" do
          assert_raises(RuntimeError) do
            @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "validate parent", parent_issue_id: 99999, validate_only: true)
          end
        end
      end

      context "relations" do
        should "create relation when valid relations are provided" do
          target = Issue.find(3)
          response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "issue with relation", relations: [ { issue_id: target.id, relation_type: "relates" } ])
          created_issue = Issue.find(response[:id])

          assert(created_issue.relations.any? { |r| (r.issue_from_id == created_issue.id && r.issue_to_id == target.id) || (r.issue_from_id == target.id && r.issue_to_id == created_issue.id) })
        end

        should "raise error when relation_type is invalid" do
          assert_raises(RuntimeError) do
            @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "bad relation type", relations: [ { issue_id: 1, relation_type: "invalid_type" } ])
          end
        end

        should "skip and log warning when relations entry has nil issue_id" do
          logger = mock("logger")
          logger.stubs(:warn)
          @provider.stubs(:ai_helper_logger).returns(logger)
          logger.expects(:warn).with(regexp_matches(/issue_id/)).at_least_once
          response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "nil issue_id relation", relations: [ { issue_id: nil, relation_type: "relates" } ])

          assert_predicate response[:id], :present?
        end

        should "validate relation existence when validate_only is true without saving" do
          target = Issue.find(3)
          count_before = Issue.count
          @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "validate relations", relations: [ { issue_id: target.id, relation_type: "relates" } ], validate_only: true)

          assert_equal count_before, Issue.count
        end

        should "raise error for non-existent issue_id in relations when validate_only is true" do
          assert_raises(RuntimeError) do
            @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "validate bad relation", relations: [ { issue_id: 99999, relation_type: "relates" } ], validate_only: true)
          end
        end
      end
    end

    context "update_issue" do
      should "update issue" do
        issue = Issue.find(1)
        @provider.update_issue(issue_id: 1, subject: "test issue")

        assert_equal "test issue", Issue.find(issue.id).subject
      end

      should "return error with invalid id" do
        assert_raises(RuntimeError, "Issue not found. id = 999") do
          @provider.update_issue(issue_id: 999, subject: "test issue")
        end
      end

      should "return error with invalid subject" do
        assert_raises(RuntimeError, "Subject can't be blank") do
          @provider.update_issue(issue_id: 1, subject: "")
        end
      end

      should "update issue with custom fields" do
        @provider.update_issue(issue_id: 1, subject: "test issue", custom_fields: [ { field_id: 1, value: "MySQL" } ])

        assert_equal "MySQL", Issue.find(1).custom_field_values.filter { |cfv| cfv.custom_field_id == 1 }.first.value
      end

      should "update issue with string-key custom fields from RubyLLM" do
        @provider.update_issue(issue_id: 1, subject: "string key cf update", custom_fields: [ { "field_id" => 1, "value" => "PostgreSQL" } ])

        assert_equal "PostgreSQL", Issue.find(1).custom_field_values.filter { |cfv| cfv.custom_field_id == 1 }.first.value
      end

      should "update issue with string-key relations_to_add from RubyLLM" do
        target = Issue.find(3)
        issue = Issue.find(1)
        @provider.update_issue(issue_id: issue.id, relations_to_add: [ { "issue_id" => target.id, "relation_type" => "relates" } ])

        assert(issue.relations.any? { |r| (r.issue_from_id == issue.id && r.issue_to_id == target.id) || (r.issue_from_id == target.id && r.issue_to_id == issue.id) })
      end

      context "with all_projects_scope ON, module-disabled project (US2)" do
        setup do
          AiHelperSetting.stubs(:all_projects_scope?).returns(true)
          @module_disabled_project = Project.create!(name: "Update Scope Test", identifier: "update-scope-test")
          EnabledModule.where(project_id: @module_disabled_project.id, name: "ai_helper").destroy_all
          @tracker = Tracker.find(1)
          @module_disabled_project.trackers << @tracker unless @module_disabled_project.trackers.include?(@tracker)
          @issue = Issue.create!(
            project: @module_disabled_project, tracker: @tracker, subject: "US2 Update Target",
            author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
          )
          @no_edit_role = Role.create!(name: "US2 No Edit Role", permissions: [ :view_project, :view_issues ])
          Member.create!(user: User.find(2), project: @module_disabled_project, roles: [ @no_edit_role ])
          @previous_user = User.current
          User.current = User.find(2)
        end

        teardown do
          User.current = @previous_user
          @issue&.destroy
          @module_disabled_project&.destroy
        end

        should "not update the issue when the user lacks edit permission" do
          assert_raises(RuntimeError, "Permission denied") do
            @provider.update_issue(issue_id: @issue.id, subject: "Should not apply")
          end
          assert_equal "US2 Update Target", Issue.find(@issue.id).subject
        end

        should "update the issue when the user holds edit permission" do
          @no_edit_role.permissions = [ :view_project, :view_issues, :edit_issues ]
          @no_edit_role.save!

          @provider.update_issue(issue_id: @issue.id, subject: "Updated via all projects scope")

          assert_equal "Updated via all projects scope", Issue.find(@issue.id).subject
        end
      end

      should "update issue when custom_fields contains nil field_id" do
        original_subject = Issue.find(1).subject
        @provider.update_issue(issue_id: 1, subject: original_subject, custom_fields: [ { field_id: nil, value: "x" } ])

        assert_equal original_subject, Issue.find(1).subject
      end

      should "log warn when update_issue custom_fields contains nil field_id" do
        logger = mock("logger")
        logger.expects(:warn).at_least_once
        @provider.stubs(:ai_helper_logger).returns(logger)
        @provider.update_issue(issue_id: 1, custom_fields: [ { field_id: nil, value: "x" } ])
      end

      should "update issue when optional id fields are nil" do
        @provider.update_issue(issue_id: 1, subject: "updated subject", category_id: nil, version_id: nil, assigned_to_id: nil)

        assert_equal "updated subject", Issue.find(1).subject
      end

      should "update issue with comment_to_add" do
        issue = Issue.find(1)
        original_journal_count = issue.journals.size
        @provider.update_issue(issue_id: issue.id, subject: "test issue", comment_to_add: "test comment")

        assert_equal "test issue", Issue.find(1).subject
        assert_equal original_journal_count + 1, Issue.find(1).journals.size
        assert_equal "test comment", Issue.find(1).journals[original_journal_count].notes
      end

      context "validate_only is true" do
        should "validate issue" do
          issue = Issue.find(1)
          original_subject = issue.subject
          @provider.update_issue(issue_id: 1, subject: "test issue", validate_only: true)

          assert_equal original_subject, Issue.find(1).subject
        end

        should "return error with invalid id" do
          assert_raises(RuntimeError, "Validation failed") do
            @provider.update_issue(issue_id: 999, subject: "test issue", validate_only: true)
          end
        end
      end

      context "parent_issue_id" do
        should "set parent when valid parent_issue_id is provided" do
          parent = Issue.find(1)
          child = Issue.find(2)
          @provider.update_issue(issue_id: child.id, parent_issue_id: parent.id)

          assert_equal parent.id, Issue.find(child.id).parent_id
        end

        should "clear parent when parent_issue_id is 0" do
          parent = Issue.find(1)
          child = Issue.find(2)
          child.parent_issue_id = parent.id
          child.save!
          @provider.update_issue(issue_id: child.id, parent_issue_id: 0)

          assert_nil Issue.find(child.id).parent_id
        end

        should "raise error when parent_issue_id does not exist" do
          assert_raises(RuntimeError) do
            @provider.update_issue(issue_id: 1, parent_issue_id: 99999)
          end
        end

        should "skip when parent_issue_id is nil leaving existing parent unchanged" do
          parent = Issue.find(1)
          child = Issue.find(2)
          child.parent_issue_id = parent.id
          child.save!
          @provider.update_issue(issue_id: child.id, parent_issue_id: nil)

          assert_equal parent.id, Issue.find(child.id).parent_id
        end
      end

      context "relations_to_add" do
        should "add a new relation when valid relations_to_add is provided" do
          issue = Issue.find(1)
          target = Issue.find(3)
          @provider.update_issue(issue_id: issue.id, relations_to_add: [ { issue_id: target.id, relation_type: "relates" } ])
          issue.reload

          assert(issue.relations.any? { |r| r.issue_from_id == target.id || r.issue_to_id == target.id })
        end

        should "be idempotent when adding a relation that already exists" do
          issue = Issue.find(1)
          target = Issue.find(3)
          IssueRelation.create!(issue_from_id: issue.id, issue_to_id: target.id, relation_type: "relates")
          assert_nothing_raised do
            @provider.update_issue(issue_id: issue.id, relations_to_add: [ { issue_id: target.id, relation_type: "relates" } ])
          end
        end

        should "validate relation existence when validate_only is true without saving" do
          target = Issue.find(3)
          original_subject = Issue.find(1).subject
          @provider.update_issue(issue_id: 1, relations_to_add: [ { issue_id: target.id, relation_type: "relates" } ], validate_only: true)

          assert_equal original_subject, Issue.find(1).subject
        end

        should "raise error for non-existent issue_id in relations_to_add when validate_only is true" do
          assert_raises(RuntimeError) do
            @provider.update_issue(issue_id: 1, relations_to_add: [ { issue_id: 99999, relation_type: "relates" } ], validate_only: true)
          end
        end
      end

      context "relations_to_remove" do
        should "remove an existing relation when relations_to_remove is provided" do
          issue = Issue.find(1)
          target = Issue.find(3)
          IssueRelation.create!(issue_from_id: issue.id, issue_to_id: target.id, relation_type: "relates")
          @provider.update_issue(issue_id: issue.id, relations_to_remove: [ { issue_id: target.id } ])
          issue.reload

          assert(issue.relations.none? { |r| r.issue_from_id == target.id || r.issue_to_id == target.id })
        end

        should "be idempotent when removing a relation that does not exist" do
          issue = Issue.find(1)
          assert_nothing_raised do
            @provider.update_issue(issue_id: issue.id, relations_to_remove: [ { issue_id: 99 } ])
          end
        end
      end
    end

    context "create_new_issue authorization" do
      context "with add_issues limited to tracker 2" do
        setup do
          sign_in_project_member(%i[add_issues manage_subtasks], add_issue_tracker_ids: [ 2 ])
        end

        should "reject a tracker that is not allowed" do
          assert_create_denied(/tracker 1 is not allowed/, tracker_id: 1)
        end

        should "reject a tracker that is not allowed when validate_only is true" do
          assert_create_denied(/tracker 1 is not allowed/, tracker_id: 1, validate_only: true)
        end

        should "reject a tracker that does not exist" do
          assert_create_denied(/tracker 999 is not allowed/, tracker_id: 999)
        end

        should "create an issue of the allowed tracker" do
          assert_difference "Issue.count", 1 do
            create_issue(tracker_id: 2)
          end
        end

        should "create a sub-issue of the allowed tracker with manage_subtasks" do
          assert_difference "Issue.count", 1 do
            create_issue(tracker_id: 2, parent_issue_id: 1)
          end

          assert_equal 1, Issue.order(:id).last.parent_id
        end
      end

      context "without manage_subtasks" do
        setup do
          sign_in_project_member(%i[add_issues])
        end

        should "reject a parent issue" do
          assert_create_denied(/managing subtasks is not allowed/, parent_issue_id: 1)
        end

        should "reject a parent issue when validate_only is true" do
          assert_create_denied(/managing subtasks is not allowed/, parent_issue_id: 1, validate_only: true)
        end

        should "not reveal whether the parent issue exists" do
          assert_create_denied(/managing subtasks is not allowed/, parent_issue_id: 999_999)
        end

        should "create an issue without a parent" do
          assert_difference "Issue.count", 1 do
            create_issue
          end
        end
      end
    end

    context "write_tool?" do
      should "mark create_new_issue as a write tool" do
        tool_class = RedmineAiHelper::Tools::IssueUpdateTools.tool_classes.find { |tc| tc.name.end_with?("::CreateNewIssue") }

        assert_equal true, tool_class.write_tool?
      end

      should "mark update_issue as a write tool" do
        tool_class = RedmineAiHelper::Tools::IssueUpdateTools.tool_classes.find { |tc| tc.name.end_with?("::UpdateIssue") }

        assert_equal true, tool_class.write_tool?
      end
    end
  end

  private

  # Makes a new non-admin member of project 1 the current user.
  # add_issue_tracker_ids limits add_issues to those trackers.
  def sign_in_project_member(permissions, add_issue_tracker_ids: nil)
    User.current, = create_project_member(permissions, add_issue_tracker_ids: add_issue_tracker_ids)
  end

  def create_issue(**args)
    @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "authorization", **args)
  end

  def assert_create_denied(message, **args)
    assert_no_difference "Issue.count" do
      error = assert_raises(RuntimeError) { create_issue(**args) }
      assert_match message, error.message
    end
  end
end
