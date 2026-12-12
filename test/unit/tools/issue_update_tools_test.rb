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

      assert_tool_error do
        @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "scope denied", description: "test description")
      end
    end

    should "refuse to update an issue in a module-disabled project when all_projects_scope is OFF" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(false)
      original_subject = Issue.find(1).subject

      assert_tool_error do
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

  context "private notes in the returned issue data" do
    setup do
      @member, = create_project_member([ :edit_issues ], project: Project.find(1))
      create_issue_note(Issue.find(1), "VPRIV-UPD foreign", user: User.find(2), private_notes: true)
      create_issue_note(Issue.find(1), "VPRIV-UPD own", user: @member, private_notes: true)
      User.current = User.find(@member.id)
    end

    should "exclude another user's private note and keep the actor's own from update_issue" do
      json = @provider.update_issue(issue_id: 1, subject: "visibility check").to_json

      assert_includes json, "VPRIV-UPD own"
      assert_not_includes json, "VPRIV-UPD foreign"
    end
  end

  context "IssueUpdateTools" do
    context "create_new_issue" do
      should "create issue" do
        response = @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description")

        assert_predicate response[:id], :present?
      end

      should "return error with invalid project" do
        assert_tool_error do
          @provider.create_new_issue(project_id: 999, tracker_id: 1, status_id: 1, subject: "test issue", description: "test description")
        end
      end

      should "return error with invalid tracker" do
        assert_tool_error do
          @provider.create_new_issue(project_id: 1, tracker_id: 999, status_id: 1, subject: "test issue", description: "test description")
        end
      end

      should "return error with invalid subject" do
        assert_tool_error do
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
          assert_tool_error do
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
          assert_tool_error do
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
          assert_tool_error do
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
          assert_tool_error do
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
          assert_tool_error do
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
        assert_tool_error do
          @provider.update_issue(issue_id: 999, subject: "test issue")
        end
      end

      should "return error with invalid subject" do
        assert_tool_error do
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
          assert_tool_error do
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
        assert_equal "test comment", Issue.find(1).journals.reorder(:id).last.notes
      end

      context "validate_only is true" do
        should "validate issue" do
          issue = Issue.find(1)
          original_subject = issue.subject
          @provider.update_issue(issue_id: 1, subject: "test issue", validate_only: true)

          assert_equal original_subject, Issue.find(1).subject
        end

        should "return error with invalid id" do
          assert_tool_error do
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
          assert_tool_error do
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
          assert_tool_error do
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

    context "update_issue visibility" do
      setup do
        @user, @role = sign_in_project_member(%i[edit_issues add_issue_notes manage_issue_relations], issues_visibility: "own")
        @hidden = Issue.generate!(project_id: 1, author_id: 2, subject: "Secret subject", description: "Secret description")
        @own = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Own subject")
        @visible_target = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Related target")
      end

      should "not let the visibility fixture see the hidden issue" do
        assert_not @hidden.visible?(@user)
        assert @own.visible?(@user)
      end

      should "treat a hidden issue as missing, the same as an issue that does not exist" do
        hidden_error = assert_tool_error { @provider.update_issue(issue_id: @hidden.id, subject: "Changed") }
        missing_error = assert_tool_error { @provider.update_issue(issue_id: 999_999, subject: "Changed") }

        assert_equal "Issue not found. id = #{@hidden.id}", hidden_error
        assert_equal "Issue not found. id = 999999", missing_error
        assert_equal "Secret subject", @hidden.reload.subject
      end

      should "treat a hidden issue as missing when adding a comment" do
        assert_no_difference "Journal.count" do
          error = assert_tool_error { @provider.update_issue(issue_id: @hidden.id, comment_to_add: "hello") }

          assert_equal "Issue not found. id = #{@hidden.id}", error
        end
      end

      should "treat a hidden issue as missing when changing relations" do
        IssueRelation.create!(issue_from_id: @hidden.id, issue_to_id: @visible_target.id, relation_type: "relates")

        assert_no_difference "IssueRelation.count" do
          error = assert_tool_error do
            @provider.update_issue(issue_id: @hidden.id,
                                   relations_to_add: [ { issue_id: @own.id, relation_type: "relates" } ],
                                   relations_to_remove: [ { issue_id: @visible_target.id } ])
          end

          assert_equal "Issue not found. id = #{@hidden.id}", error
        end
      end

      should "not return the subject or description of a hidden issue when validate_only is true" do
        error = assert_tool_error { @provider.update_issue(issue_id: @hidden.id, subject: "Changed", validate_only: true) }

        assert_equal "Issue not found. id = #{@hidden.id}", error
        assert_no_match(/Secret/, error)
      end

      should "check visibility before the project scope so the error does not reveal the issue" do
        EnabledModule.where(project_id: 1, name: "ai_helper").destroy_all
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)

        error = assert_tool_error { @provider.update_issue(issue_id: @hidden.id, subject: "Changed") }

        assert_equal "Issue not found. id = #{@hidden.id}", error
      end

      should "still update a visible issue" do
        @provider.update_issue(issue_id: @own.id, subject: "Updated own")

        assert_equal "Updated own", @own.reload.subject
      end

      should "still validate a visible issue" do
        assert_nothing_raised { @provider.update_issue(issue_id: @own.id, subject: "Validated own", validate_only: true) }
        assert_equal "Own subject", @own.reload.subject
      end

      should "let an administrator update a hidden issue" do
        User.current = User.find(1)
        @provider.update_issue(issue_id: @hidden.id, subject: "Admin changed")

        assert_equal "Admin changed", @hidden.reload.subject
      end
    end

    context "update_issue comment and attribute permissions" do
      context "with add_issue_notes but not edit_issues" do
        setup do
          sign_in_project_member(%i[add_issue_notes])
          @issue = Issue.find(1)
        end

        should "save a comment" do
          assert_difference "Journal.count", 1 do
            @provider.update_issue(issue_id: @issue.id, comment_to_add: "just a comment")
          end
        end

        should "reject a field change" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, subject: "Changed") }

          assert_match(/Permission denied: subject "Changed" is not allowed for issue #{@issue.id}/, error)
          assert_not_equal "Changed", @issue.reload.subject
        end

        should "reject a field change sent together with a comment and save neither" do
          assert_no_difference "Journal.count" do
            assert_tool_error { @provider.update_issue(issue_id: @issue.id, subject: "Changed", comment_to_add: "x") }
          end
          assert_not_equal "Changed", @issue.reload.subject
        end

        should "reject a field change when validate_only is true" do
          assert_tool_error { @provider.update_issue(issue_id: @issue.id, subject: "Changed", validate_only: true) }
        end

        should "reject a change to a custom field the role can see" do
          field = IssueCustomField.create!(name: "Visible #{SecureRandom.hex(3)}", field_format: "string",
                                           is_for_all: true, tracker_ids: [ 1 ])
          assert_includes @issue.editable_custom_field_values(User.current).map(&:custom_field_id), field.id

          error = assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: field.id, value: "bypass" } ])
          end

          assert_match(/Permission denied: custom field #{field.id} value "bypass" is not allowed for issue #{@issue.id}/, error)
          assert_nil Issue.find(@issue.id).custom_field_value(field.id)
        end
      end

      context "with add_issues and add_issue_notes but not edit_issues" do
        setup do
          @user, @role = sign_in_project_member(%i[add_issues add_issue_notes], add_issue_tracker_ids: [ 1, 2 ])
          @issue = Issue.find(1)
        end

        should "reject a status the workflow offers" do
          allow_status_transition(@role, from: 1, to: 2)
          assert_includes @issue.new_statuses_allowed_to(@user).map(&:id), 2

          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, status_id: 2) }

          assert_match(/Permission denied: status 2 is not allowed for issue #{@issue.id}/, error)
          assert_equal 1, @issue.reload.status_id
        end

        should "reject a tracker the user may add issues with" do
          assert_includes @issue.allowed_target_trackers(@user).map(&:id), 2

          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, tracker_id: 2) }

          assert_match(/Permission denied: tracker 2 is not allowed for issue #{@issue.id}/, error)
          assert_equal 1, @issue.reload.tracker_id
        end
      end

      context "with edit_issues but not add_issue_notes" do
        setup do
          sign_in_project_member(%i[edit_issues])
          @issue = Issue.find(1)
        end

        should "reject a comment" do
          assert_no_difference "Journal.count" do
            error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, comment_to_add: "no") }

            assert_match(/adding comments is not allowed for issue #{@issue.id}/, error)
          end
        end

        should "save a field change without a comment" do
          @provider.update_issue(issue_id: @issue.id, subject: "Changed by editor")

          assert_equal "Changed by editor", @issue.reload.subject
        end
      end

      should "keep the existing Permission denied for a user with neither permission" do
        sign_in_project_member([])

        error = assert_tool_error { @provider.update_issue(issue_id: 1, subject: "Changed") }

        assert_equal "Permission denied", error
      end
    end

    context "update_issue field authorization" do
      setup do
        @user, @role = sign_in_project_member(%i[edit_issues add_issue_notes])
        @issue = Issue.find(1)
      end

      context "for the status" do
        setup { allow_status_transition(@role, from: 1, to: 2) }

        should "reject a status the workflow does not allow and name the allowed statuses" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, status_id: 3) }

          assert_match(/Permission denied: status 3 is not allowed for issue #{@issue.id}/, error)
          assert_match(/Allowed statuses: .*2 \(#{IssueStatus.find(2).name}\)/, error)
          assert_equal 1, @issue.reload.status_id
        end

        should "save nothing when a forbidden status is sent with other changes" do
          assert_no_difference "Journal.count" do
            assert_tool_error do
              @provider.update_issue(issue_id: @issue.id, status_id: 3, subject: "Changed", comment_to_add: "x")
            end
          end
          assert_not_equal "Changed", @issue.reload.subject
        end

        should "reject a forbidden status when validate_only is true" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, status_id: 3, validate_only: true) }

          assert_match(/status 3 is not allowed/, error)
        end

        should "save an allowed transition" do
          @provider.update_issue(issue_id: @issue.id, status_id: 2)

          assert_equal 2, @issue.reload.status_id
        end

        should "accept the status the issue already has" do
          assert_nothing_raised { @provider.update_issue(issue_id: @issue.id, status_id: 1, subject: "Same status") }
        end
      end

      should "let an administrator change the status through the combined workflow" do
        allow_status_transition(@role, from: 1, to: 2)
        User.current = User.find(1)

        @provider.update_issue(issue_id: @issue.id, status_id: 2)

        assert_equal 2, @issue.reload.status_id
      end

      context "for a read-only field" do
        setup { make_readonly(@role, "due_date") }

        should "reject a changed value" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, due_date: "2030-01-01") }

          assert_match(/Permission denied: due_date "2030-01-01" is not allowed for issue #{@issue.id}/, error)
          assert_not_equal Date.new(2030, 1, 1), @issue.reload.due_date
        end

        should "reject a changed value when validate_only is true" do
          assert_tool_error { @provider.update_issue(issue_id: @issue.id, due_date: "2030-01-01", validate_only: true) }
        end

        should "accept the same date as a string" do
          assert_nothing_raised { @provider.update_issue(issue_id: @issue.id, due_date: @issue.due_date.to_s, subject: "Same date") }
        end

        should "accept a field the workflow does not restrict" do
          new_start = (@issue.start_date - 1).to_s
          @provider.update_issue(issue_id: @issue.id, start_date: new_start)

          assert_equal new_start, @issue.reload.start_date.to_s
        end
      end

      should "reject a target version the workflow makes read-only" do
        make_readonly(@role, "fixed_version_id")
        assert_not_equal 2, @issue.fixed_version_id

        error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, version_id: 2) }

        assert_match(/Permission denied: version_id 2 is not allowed for issue #{@issue.id}/, error)
        assert_not_equal 2, @issue.reload.fixed_version_id
      end

      should "shorten a long refused value in the error" do
        make_readonly(@role, "description")
        long_text = "a" * 500

        error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, description: long_text) }

        assert_match(/Permission denied: description "a+\.\.\." is not allowed for issue #{@issue.id}/, error)
        assert_operator error.length, :<, 200
      end

      should "accept the same estimated_hours as a string or a float" do
        make_readonly(@role, "estimated_hours")

        assert_nothing_raised do
          @provider.update_issue(issue_id: @issue.id, estimated_hours: "200", subject: "Same hours")
          @provider.update_issue(issue_id: @issue.id, estimated_hours: "200.0")
        end
      end

      should "reject estimated_hours when the tracker disables the field" do
        tracker = Tracker.find(1)
        tracker.core_fields = tracker.core_fields - [ "estimated_hours" ]
        tracker.save!

        error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, estimated_hours: "3") }

        assert_match(/estimated_hours "3" is not allowed/, error)
        assert_equal 200.0, @issue.reload.estimated_hours
      end

      should "reject a date the parent derives from its children" do
        parent = Issue.generate_with_child!(project_id: 1)

        with_settings parent_issue_dates: "derived" do
          assert_not parent.leaf?
          error = assert_tool_error { @provider.update_issue(issue_id: parent.id, due_date: "2030-01-01") }

          assert_match(/due_date "2030-01-01" is not allowed/, error)
        end
      end

      context "for is_private" do
        should "reject making an issue private without set_issues_private" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, is_private: true) }

          assert_match(/is_private true is not allowed for issue #{@issue.id}/, error)
          assert_not @issue.reload.is_private
        end

        should "reject making an issue private when validate_only is true" do
          assert_tool_error { @provider.update_issue(issue_id: @issue.id, is_private: true, validate_only: true) }
        end

        should "keep a private issue private when is_private is false" do
          private_issue = Issue.generate!(project_id: 1, author_id: @user.id, is_private: true)

          assert_nothing_raised { @provider.update_issue(issue_id: private_issue.id, is_private: false, subject: "Still private") }
          assert private_issue.reload.is_private
        end

        should "let the author make an own issue private with set_own_issues_private" do
          @role.add_permission!(:set_own_issues_private)
          own = Issue.generate!(project_id: 1, author_id: @user.id)

          @provider.update_issue(issue_id: own.id, is_private: true)

          assert own.reload.is_private
        end
      end

      context "for custom fields" do
        setup do
          @hidden_field = IssueCustomField.create!(name: "Hidden #{SecureRandom.hex(3)}", field_format: "string",
                                                   is_for_all: true, tracker_ids: [ 1 ], visible: false, role_ids: [ Role.find(2).id ])
          @visible_field = IssueCustomField.create!(name: "Visible #{SecureRandom.hex(3)}", field_format: "string",
                                                    is_for_all: true, tracker_ids: [ 1 ])
        end

        should "reject a change to a field the user may not edit" do
          error = assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @hidden_field.id, value: "x" } ])
          end

          assert_match(/Permission denied: custom field #{@hidden_field.id} value "x" is not allowed for issue #{@issue.id}/, error)
          assert_nil Issue.find(@issue.id).custom_field_value(@hidden_field.id)
        end

        should "reject a change to a field the user may not edit when validate_only is true" do
          assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @hidden_field.id, value: "x" } ], validate_only: true)
          end
        end

        should "accept a field sent with its current value" do
          assert_nothing_raised do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @hidden_field.id, value: "" } ], subject: "No change")
          end
        end

        should "save a change to an editable field" do
          @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @visible_field.id, value: "ok" } ])

          assert_equal "ok", Issue.find(@issue.id).custom_field_value(@visible_field.id)
        end

        should "reject a change to a field the workflow makes read-only" do
          make_readonly(@role, @visible_field.id.to_s)

          error = assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @visible_field.id, value: "x" } ])
          end

          assert_match(/custom field #{@visible_field.id} value "x" is not allowed for issue #{@issue.id}/, error)
        end

        should "accept a read-only field sent with its stored value" do
          @issue.custom_field_values = { @visible_field.id => "abc" }
          @issue.save!
          make_readonly(@role, @visible_field.id.to_s)

          assert_nothing_raised do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: @visible_field.id, value: "abc" } ], subject: "Same value")
          end
        end

        should "accept a read-only multi-value field sent with its stored values" do
          field = IssueCustomField.create!(name: "Multi #{SecureRandom.hex(3)}", field_format: "list", multiple: true,
                                           possible_values: %w[A B C], is_for_all: true, tracker_ids: [ 1 ])
          @issue.custom_field_values = { field.id => %w[A B] }
          @issue.save!
          make_readonly(@role, field.id.to_s)

          assert_nothing_raised do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: field.id, value: %w[A B] } ], subject: "Same values")
          end
        end

        should "reject a field that is not enabled for the issue" do
          field = IssueCustomField.create!(name: "Other tracker #{SecureRandom.hex(3)}", field_format: "string",
                                           is_for_all: true, tracker_ids: [ 2 ])

          error = assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: field.id, value: "x" } ])
          end

          assert_equal "Custom field #{field.id} is not available for issue #{@issue.id}", error
        end

        should "keep skipping a custom field that does not exist" do
          assert_nothing_raised do
            @provider.update_issue(issue_id: @issue.id, custom_fields: [ { field_id: 999_999, value: "x" } ], subject: "Skip unknown")
          end
        end
      end

      context "for the tracker" do
        setup do
          @role.set_permission_trackers(:add_issues, [ 2 ])
          @role.add_permission!(:add_issues)
        end

        should "reject a tracker the user may not use" do
          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, tracker_id: 3) }

          assert_match(/Permission denied: tracker 3 is not allowed for issue #{@issue.id}/, error)
          assert_equal 1, @issue.reload.tracker_id
        end

        should "reject a forbidden tracker when validate_only is true" do
          assert_tool_error { @provider.update_issue(issue_id: @issue.id, tracker_id: 3, validate_only: true) }
        end

        should "accept the current tracker" do
          assert_nothing_raised { @provider.update_issue(issue_id: @issue.id, tracker_id: 1, subject: "Same tracker") }
        end

        should "reject a tracker change the workflow of the current tracker makes read-only" do
          make_readonly(@role, "tracker_id", tracker_id: 1)

          error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, tracker_id: 2) }

          assert_match(/Permission denied: tracker 2 is not allowed for issue #{@issue.id}/, error)
          assert_equal 1, @issue.reload.tracker_id
        end

        should "accept a tracker change when only the new tracker makes the tracker read-only" do
          make_readonly(@role, "tracker_id", tracker_id: 2)

          @provider.update_issue(issue_id: @issue.id, tracker_id: 2)

          assert_equal 2, @issue.reload.tracker_id
        end
      end
    end

    context "create_new_issue field authorization" do
      setup do
        @user, @role = sign_in_project_member(%i[add_issues])
      end

      should "reject a field the workflow makes read-only" do
        make_readonly(@role, "due_date", status_id: 1)

        assert_create_denied(/due_date "2030-01-01" is not allowed for new issues in project 1/, due_date: "2030-01-01")
      end

      should "reject a read-only field when validate_only is true" do
        make_readonly(@role, "due_date", status_id: 1)

        assert_create_denied(/due_date "2030-01-01" is not allowed/, due_date: "2030-01-01", validate_only: true)
      end

      should "reject a status a new issue may not start in and name the allowed statuses" do
        allow_status_transition(@role, from: 1, to: 2)

        assert_create_denied(/status 3 is not allowed for new issues in project 1\. Allowed statuses: /, status_id: 3)
      end

      should "reject a forbidden status when validate_only is true" do
        allow_status_transition(@role, from: 1, to: 2)

        assert_create_denied(/status 3 is not allowed/, status_id: 3, validate_only: true)
      end

      should "reject is_private without set_issues_private" do
        assert_create_denied(/is_private true is not allowed for new issues in project 1/, is_private: true)
      end

      should "reject is_private without set_issues_private when validate_only is true" do
        assert_create_denied(/is_private true is not allowed/, is_private: true, validate_only: true)
      end

      should "create an issue when is_private is left at its default" do
        assert_difference "Issue.count", 1 do
          create_issue
        end
      end

      should "reject a custom field the user may not edit" do
        field = IssueCustomField.create!(name: "Hidden #{SecureRandom.hex(3)}", field_format: "string",
                                         is_for_all: true, tracker_ids: [ 1 ], visible: false, role_ids: [ Role.find(2).id ])

        assert_create_denied(/custom field #{field.id} value "x" is not allowed for new issues in project 1/,
                             custom_fields: [ { field_id: field.id, value: "x" } ])
        assert_create_denied(/custom field #{field.id}/, custom_fields: [ { field_id: field.id, value: "x" } ], validate_only: true)
      end

      should "let a member with set_issues_private create a private issue" do
        @user, @role = sign_in_project_member(%i[add_issues set_issues_private])

        assert_difference "Issue.count", 1 do
          create_issue(is_private: true)
        end
        assert Issue.order(:id).last.is_private
      end

      should "create an issue in a status the workflow offers for new issues" do
        allow_status_transition(@role, from: 0, to: 2)

        create_issue(status_id: 2)

        assert_equal 2, Issue.order(:id).last.status_id
      end

      should "reject a custom field that is not enabled for the new issue" do
        field = IssueCustomField.create!(name: "Other tracker #{SecureRandom.hex(3)}", field_format: "string",
                                         is_for_all: true, tracker_ids: [ 2 ])

        assert_create_denied(/\ACustom field #{field.id} is not available for new issues in project 1\z/,
                             custom_fields: [ { field_id: field.id, value: "x" } ])
      end

      should "let an administrator create an issue" do
        User.current = User.find(1)

        assert_difference "Issue.count", 1 do
          create_issue(is_private: true, due_date: "2030-01-01")
        end
      end
    end

    context "update_issue parent authorization" do
      context "without manage_subtasks" do
        setup { prepare_parent_fixtures(%i[edit_issues]) }

        should "reject changing the parent" do
          error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: @new_parent.id) }

          assert_match(/managing subtasks is not allowed in project 1/, error)
          assert_equal @current_parent.id, @child.reload.parent_id
        end

        should "reject clearing the parent" do
          error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: 0) }

          assert_match(/managing subtasks is not allowed in project 1/, error)
          assert_equal @current_parent.id, @child.reload.parent_id
        end

        should "accept 0 for an issue that has no parent" do
          @provider.update_issue(issue_id: @new_parent.id, parent_issue_id: 0, subject: "Still no parent")

          assert_equal "Still no parent", @new_parent.reload.subject
          assert_nil @new_parent.parent_id
        end

        should "reject changing the parent when validate_only is true" do
          assert_tool_error do
            @provider.update_issue(issue_id: @child.id, parent_issue_id: @new_parent.id, validate_only: true)
          end
        end

        should "accept the parent the issue already has" do
          assert_nothing_raised { @provider.update_issue(issue_id: @child.id, parent_issue_id: @current_parent.id, subject: "Same parent") }
          assert_equal @current_parent.id, @child.reload.parent_id
        end

        should "not reveal whether a missing parent exists" do
          error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: 999_999) }

          assert_match(/managing subtasks is not allowed/, error)
        end
      end

      context "with manage_subtasks but not edit_issues" do
        setup { prepare_parent_fixtures(%i[add_issue_notes manage_subtasks]) }

        should "name the parent rather than the subtask permission" do
          error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: @new_parent.id) }

          assert_equal "Permission denied: parent_issue_id #{@new_parent.id} is not allowed for issue #{@child.id}", error
          assert_equal @current_parent.id, @child.reload.parent_id
        end
      end

      should "name the parent when the workflow makes it read-only" do
        prepare_parent_fixtures(%i[edit_issues manage_subtasks])
        make_readonly(@role, "parent_issue_id")

        error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: @new_parent.id) }

        assert_equal "Permission denied: parent_issue_id #{@new_parent.id} is not allowed for issue #{@child.id}", error
      end

      context "with manage_subtasks" do
        setup { prepare_parent_fixtures(%i[edit_issues manage_subtasks]) }

        should "treat a hidden parent as missing" do
          hidden_error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: @hidden.id) }
          missing_error = assert_tool_error { @provider.update_issue(issue_id: @child.id, parent_issue_id: 999_999) }

          assert_equal "Parent issue not found. id = #{@hidden.id}", hidden_error
          assert_equal "Parent issue not found. id = 999999", missing_error
          assert_equal @current_parent.id, @child.reload.parent_id
        end

        should "treat a hidden parent as missing when validate_only is true" do
          error = assert_tool_error do
            @provider.update_issue(issue_id: @child.id, parent_issue_id: @hidden.id, validate_only: true)
          end

          assert_equal "Parent issue not found. id = #{@hidden.id}", error
        end

        should "set a visible parent" do
          @provider.update_issue(issue_id: @child.id, parent_issue_id: @new_parent.id)

          assert_equal @new_parent.id, @child.reload.parent_id
        end

        should "clear the parent with 0" do
          @provider.update_issue(issue_id: @child.id, parent_issue_id: 0)

          assert_nil @child.reload.parent_id
        end
      end
    end

    context "create_new_issue parent visibility" do
      setup do
        @user, @role = sign_in_project_member(%i[add_issues manage_subtasks], issues_visibility: "own")
        @hidden = Issue.generate!(project_id: 1, author_id: 2, subject: "Hidden parent")
        @own = Issue.generate!(project_id: 1, author_id: @user.id)
      end

      should "treat a hidden parent as missing, the same as a parent that does not exist" do
        hidden_error = assert_tool_error { create_issue(parent_issue_id: @hidden.id) }
        missing_error = assert_tool_error { create_issue(parent_issue_id: 999_999) }

        assert_equal "Parent issue not found. id = #{@hidden.id}", hidden_error
        assert_equal "Parent issue not found. id = 999999", missing_error
      end

      should "create nothing for a hidden parent" do
        assert_create_denied(/Parent issue not found/, parent_issue_id: @hidden.id)
      end

      should "reject a hidden parent when validate_only is true" do
        assert_create_denied(/Parent issue not found/, parent_issue_id: @hidden.id, validate_only: true)
      end

      should "create a sub-issue of a visible parent" do
        assert_difference "Issue.count", 1 do
          create_issue(parent_issue_id: @own.id)
        end
        assert_equal @own.id, Issue.order(:id).last.parent_id
      end
    end

    context "relations authorization" do
      context "without manage_issue_relations" do
        setup do
          prepare_relation_fixtures(%i[edit_issues add_issues])
          @relation = IssueRelation.create!(issue_from_id: @issue.id, issue_to_id: @visible.id, relation_type: "relates")
        end

        should "reject adding a relation and save nothing else of the request" do
          assert_no_difference "IssueRelation.count" do
            error = assert_tool_error do
              @provider.update_issue(issue_id: @issue.id, subject: "Changed",
                                     relations_to_add: [ { issue_id: @visible2.id, relation_type: "relates" } ])
            end

            assert_match(/managing issue relations is not allowed in project 1/, error)
          end
          assert_equal "Relation source", @issue.reload.subject
        end

        should "reject removing a relation" do
          assert_no_difference "IssueRelation.count" do
            error = assert_tool_error { @provider.update_issue(issue_id: @issue.id, relations_to_remove: [ { issue_id: @visible.id } ]) }

            assert_match(/managing issue relations is not allowed/, error)
          end
          assert IssueRelation.exists?(@relation.id)
        end

        should "reject relations on a new issue" do
          assert_create_denied(/managing issue relations is not allowed in project 1/,
                               relations: [ { issue_id: @visible.id, relation_type: "relates" } ])
        end

        should "reject adding a relation when validate_only is true" do
          assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, validate_only: true,
                                   relations_to_add: [ { issue_id: @visible2.id, relation_type: "relates" } ])
          end
        end

        should "reject relations on a new issue when validate_only is true" do
          assert_create_denied(/managing issue relations is not allowed/,
                               relations: [ { issue_id: @visible.id, relation_type: "relates" } ], validate_only: true)
        end

        should "still save a change that has no relations" do
          @provider.update_issue(issue_id: @issue.id, subject: "No relations")

          assert_equal "No relations", @issue.reload.subject
        end
      end

      context "with manage_issue_relations" do
        setup { prepare_relation_fixtures(%i[edit_issues add_issues manage_issue_relations]) }

        should "treat a hidden related issue as missing, the same as one that does not exist" do
          assert_no_difference "IssueRelation.count" do
            hidden_error = assert_tool_error do
              @provider.update_issue(issue_id: @issue.id, subject: "Changed",
                                     relations_to_add: [ { issue_id: @hidden.id, relation_type: "relates" } ])
            end
            missing_error = assert_tool_error do
              @provider.update_issue(issue_id: @issue.id, relations_to_add: [ { issue_id: 999_999, relation_type: "relates" } ])
            end

            assert_equal "Related issue not found. id = #{@hidden.id}", hidden_error
            assert_equal "Related issue not found. id = 999999", missing_error
          end
          assert_equal "Relation source", @issue.reload.subject
        end

        should "not create the visible relations of a request that also names a hidden issue" do
          assert_no_difference "IssueRelation.count" do
            assert_tool_error do
              @provider.update_issue(issue_id: @issue.id,
                                     relations_to_add: [ { issue_id: @visible.id, relation_type: "relates" },
                                                         { issue_id: @hidden.id, relation_type: "relates" } ])
            end
          end
        end

        should "reject a hidden related issue when validate_only is true" do
          error = assert_tool_error do
            @provider.update_issue(issue_id: @issue.id, validate_only: true,
                                   relations_to_add: [ { issue_id: @hidden.id, relation_type: "relates" } ])
          end

          assert_match(/Related issue not found/, error)
        end

        should "reject a hidden related issue on a new issue" do
          assert_create_denied(/Related issue not found. id = #{@hidden.id}/,
                               relations: [ { issue_id: @hidden.id, relation_type: "relates" } ])
          assert_create_denied(/Related issue not found/,
                               relations: [ { issue_id: @hidden.id, relation_type: "relates" } ], validate_only: true)
        end

        should "leave a relation to a hidden issue alone when asked to remove it" do
          IssueRelation.create!(issue_from_id: @issue.id, issue_to_id: @hidden.id, relation_type: "relates")

          assert_no_difference "IssueRelation.count" do
            assert_nothing_raised { @provider.update_issue(issue_id: @issue.id, relations_to_remove: [ { issue_id: @hidden.id } ]) }
          end
        end

        should "add and remove relations to visible issues" do
          IssueRelation.create!(issue_from_id: @issue.id, issue_to_id: @visible.id, relation_type: "relates")

          @provider.update_issue(issue_id: @issue.id,
                                 relations_to_add: [ { issue_id: @visible2.id, relation_type: "relates" } ],
                                 relations_to_remove: [ { issue_id: @visible.id } ])

          related = IssueRelation.where("issue_from_id = :id OR issue_to_id = :id", id: @issue.id).map { |r| [ r.issue_from_id, r.issue_to_id ] }.flatten
          assert_includes related, @visible2.id
          assert_not_includes related, @visible.id
        end

        should "create a new issue with a relation to a visible issue" do
          assert_difference [ "Issue.count", "IssueRelation.count" ], 1 do
            create_issue(relations: [ { issue_id: @visible.id, relation_type: "relates" } ])
          end
        end
      end

      should "let an administrator add and remove relations" do
        prepare_relation_fixtures(%i[edit_issues])
        User.current = User.find(1)
        IssueRelation.create!(issue_from_id: @issue.id, issue_to_id: @hidden.id, relation_type: "relates")

        @provider.update_issue(issue_id: @issue.id,
                               relations_to_add: [ { issue_id: @visible.id, relation_type: "relates" } ],
                               relations_to_remove: [ { issue_id: @hidden.id } ])

        related = IssueRelation.where("issue_from_id = :id OR issue_to_id = :id", id: @issue.id).map { |r| [ r.issue_from_id, r.issue_to_id ] }.flatten
        assert_includes related, @visible.id
        assert_not_includes related, @hidden.id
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
  # @return [Array(User, Role)] the member and the role
  def sign_in_project_member(permissions, add_issue_tracker_ids: nil, issues_visibility: nil)
    user, role = create_project_member(permissions, add_issue_tracker_ids: add_issue_tracker_ids, issues_visibility: issues_visibility)
    User.current = user
    [ user, role ]
  end

  # Signs in a member who can only see own issues and builds a user-owned child with a
  # parent, a user-owned candidate parent and an issue the user cannot see.
  def prepare_parent_fixtures(permissions)
    @user, @role = sign_in_project_member(permissions, issues_visibility: "own")
    @current_parent = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Current parent")
    @child = Issue.generate!(project_id: 1, author_id: @user.id, parent_issue_id: @current_parent.id)
    @new_parent = Issue.generate!(project_id: 1, author_id: @user.id, subject: "New parent")
    @hidden = Issue.generate!(project_id: 1, author_id: 2, subject: "Hidden parent")
  end

  # Signs in a member who can only see own issues and builds a source issue, two visible targets
  # and an issue the user cannot see.
  def prepare_relation_fixtures(permissions)
    @user, @role = sign_in_project_member(permissions, issues_visibility: "own")
    @issue = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Relation source")
    @visible = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Visible target")
    @visible2 = Issue.generate!(project_id: 1, author_id: @user.id, subject: "Visible target 2")
    @hidden = Issue.generate!(project_id: 1, author_id: 2, subject: "Hidden target")
  end

  # Lets the role move issues of tracker 1 from one status to another.
  def allow_status_transition(role, from:, to:, tracker_id: 1)
    WorkflowTransition.create!(role_id: role.id, tracker_id: tracker_id, old_status_id: from, new_status_id: to)
  end

  # Makes a field read-only for the role on issues of tracker 1 in the given status.
  def make_readonly(role, field_name, tracker_id: 1, status_id: 1)
    WorkflowPermission.create!(role_id: role.id, tracker_id: tracker_id, old_status_id: status_id,
                               field_name: field_name, rule: "readonly")
  end

  def create_issue(**args)
    @provider.create_new_issue(project_id: 1, tracker_id: 1, status_id: 1, subject: "authorization", **args)
  end

  def assert_create_denied(message, **args)
    assert_no_difference "Issue.count" do
      error = assert_tool_error { create_issue(**args) }
      assert_match message, error
    end
  end
end
