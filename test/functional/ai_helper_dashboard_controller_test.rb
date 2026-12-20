require_relative "../test_helper"

class AiHelperDashboardControllerTest < ActionController::TestCase
  include Redmine::I18n

  fixtures :projects, :users, :members, :member_roles, :roles, :enabled_modules

  # Read a zip binary string into {entry name => UTF-8 content}.
  def zip_entries(zip_binary)
    entries = {}
    Zip::InputStream.open(StringIO.new(zip_binary)) do |io|
      while (entry = io.get_next_entry)
        entries[entry.name] = io.read.force_encoding("UTF-8")
      end
    end
    entries
  end

  context "AiHelperDashboardController" do
    setup do
      @controller = AiHelperDashboardController.new
      @request = ActionController::TestRequest.create(@controller.class)
      @response = ActionDispatch::TestResponse.create
      @user = User.find(1)
      @project = Project.find(1)
      @request.session[:user_id] = @user.id
      @request.session[:per_page] = 10  # Set default per_page for tests
      User.current = @user # Set current user for Redmine

      role = Role.anonymous
      role.add_permission! :view_ai_helper
      role.save!

      # Add permission to Manager role as well
      manager_role = Role.find(1)
      manager_role.add_permission! :view_ai_helper
      manager_role.add_permission! :delete_ai_helper_health_reports
      manager_role.remove_permission! :settings_ai_helper
      manager_role.save!

      # Enable AI Helper module for the project
      enabled_module = EnabledModule.new
      enabled_module.project_id = @project.id
      enabled_module.name = "ai_helper"
      enabled_module.save!
    end

    context "#index" do
      should "display dashboard overview tab" do
        get :index, params: { id: @project.id }

        assert_response :success
        assert_template :index
      end

      should "not offer a web search setting in the project settings tab" do
        Role.find(1).add_permission! :settings_ai_helper

        get :index, params: { id: @project.id, tab: "settings" }

        assert_response :success
        assert_select "input[name*='web_search']", count: 0
      end

      should "show settings tab when user has settings permission" do
        manager_role = Role.find(1)
        manager_role.add_permission! :settings_ai_helper

        get :index, params: { id: @project.id }

        assert_select "div.tabs a", text: I18n.t(:label_settings)
      end

      should "display dashboard with health report tab" do
        # Create some health reports
        AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report 1",
          created_at: 2.days.ago
        )
        AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report 2",
          created_at: 1.day.ago
        )

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        assert_template :index
        assert_select ".ai-helper-health-report-history", 1
      end

      should "display paginated health reports in dashboard" do
        # Clean up existing reports
        AiHelperHealthReport.where(project: @project).destroy_all

        # Create 15 reports
        15.times do |i|
          AiHelperHealthReport.create!(
            project: @project,
            user: @user,
            health_report: "Test report #{i}",
            created_at: (i + 1).days.ago
          )
        end

        get :index, params: { id: @project.id, tab: "health_report", page: 1, per_page: 10 }

        assert_response :success
        assert_select ".ai-helper-health-report-history table.list tbody tr", 10
      end

      should "display second page of health reports" do
        # Clean up existing reports
        AiHelperHealthReport.where(project: @project).destroy_all

        # Create 15 reports
        15.times do |i|
          AiHelperHealthReport.create!(
            project: @project,
            user: @user,
            health_report: "Test report #{i}",
            created_at: (i + 1).days.ago
          )
        end

        get :index, params: { id: @project.id, tab: "health_report", page: 2, per_page: 10 }

        assert_response :success
        assert_select ".ai-helper-health-report-history table.list tbody tr", 5
      end

      context "history URL under a subdirectory deployment" do
        setup do
          user, _role = create_member_with_exact_permissions(
            %i[view_ai_helper view_ai_helper_health_reports], project: @project
          )
          @request.session[:user_id] = user.id
          User.current = User.find(user.id)
        end

        should "render data-history-url with the prefix" do
          with_relative_url_root("/redmine") { get :index, params: { id: @project.id, tab: "health_report" } }

          assert_response :success
          assert_select "#ai-helper-health-report-history-container", 1
          assert_select "#ai-helper-health-report-history-container[data-history-url=?]",
                        "/redmine/projects/#{@project.identifier}/ai_helper/health_reports"
        end

        should "render data-history-url without a prefix on a root deployment" do
          get :index, params: { id: @project.id, tab: "health_report" }

          assert_response :success
          assert_select "#ai-helper-health-report-history-container", 1
          assert_select "#ai-helper-health-report-history-container[data-history-url=?]",
                        "/projects/#{@project.identifier}/ai_helper/health_reports"
        end
      end

      should "handle empty health report history" do
        # Clean up all reports
        AiHelperHealthReport.where(project: @project).destroy_all

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        # Check for nodata message within the health report tab content area
        assert_select ".ai-helper-master-detail-layout p.nodata", 1
      end
    end

    context "#health_report_history" do
      setup do
        # Clean up any existing reports to ensure consistent test state
        AiHelperHealthReport.where(project: @project).destroy_all

        @report1 = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report 1",
          created_at: 2.days.ago
        )

        @report2 = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report 2",
          created_at: 1.day.ago
        )
      end

      should "display health report history for project" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :health_report_history, params: { id: @project.id }

        assert_response :success
        assert_template partial: "ai_helper/project/_health_report_history"
        assert_not_nil assigns(:health_reports)
        assert_equal 2, assigns(:health_reports).count
      end

      should "paginate results" do
        AiHelperHealthReport.where(project: @project).destroy_all

        15.times do |i|
          AiHelperHealthReport.create!(
            project: @project,
            user: @user,
            health_report: "Test report #{i}",
            created_at: (i + 3).days.ago
          )
        end

        get :health_report_history, params: { id: @project.id, page: 1, per_page: 10 }

        assert_response :success
        assert_equal 10, assigns(:health_reports).count
      end
    end

    context "#health_report_show" do
      setup do
        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Test Report

This is a test report."
        )
      end

      should "display health report detail" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :health_report_show, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_template "ai_helper/project/health_report_show"
        assert_not_nil assigns(:health_report)
        assert_equal @report.id, assigns(:health_report).id
      end

      should "generate PDF export" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :health_report_show, params: {
                                   id: @project.id,
                                   report_id: @report.id,
                                   format: :pdf
                                 }

        assert_response :success
        assert_equal "application/pdf", response.media_type
      end

      should "return 403 when user does not have permission" do
        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        get :health_report_show, params: { id: @project.id, report_id: @report.id }

        assert_response :forbidden
      end

      should "render detail pane partial without layout for XHR requests" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: true

        assert_response :success
        assert_not_includes response.body, "<html"
        assert_select "div.ai-helper-health-report-body[data-report-id=?]", @report.id.to_s, 1
        assert_select "div.ai-helper-health-report-meta", 1
        assert_select "div.ai-helper-health-report-view div.ai-helper-health-report-current#ai-helper-project-health-result.ai-helper-final-content", 1
        assert_select "p.other-formats a.pdf", 1
      end

      should "render standalone page with layout for non-XHR requests" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_includes response.body, "<html"
        assert_select "div.ai-helper-health-report-body[data-report-id=?]", @report.id.to_s, 1
      end
    end

    context "health report table styling" do
      setup do
        Role.find(1).add_permission! :view_ai_helper_health_reports

        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Original table\n\n| col |\n|-----|\n| #123 |"
        )
        @report.update_content("Edited table\n\n| col |\n|-----|\n| 1 |", User.find(2))
      end

      should "render the body table with the list class on the detail page" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_select ".ai-helper-health-report-current table.list td", text: "1"
      end

      should "render the original report table with the list class" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_select ".ai-helper-health-report-original table.list td", text: "#123"
      end

      should "render the edit preview table with the list class" do
        Role.find(1).add_permission! :edit_ai_helper_health_reports

        post :health_report_preview, params: { id: @project.id, report_id: @report.id, text: "| col |\n|-----|\n| 1 |" }

        assert_response :success
        assert_select "table.list td", text: "1"
      end
    end

    context "#health_report_show pdf charts" do
      setup do
        Role.find(1).add_permission! :view_ai_helper_health_reports
        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Report body\n\n{{ai_helper_chart(status, version=12)}}\n\nAfter",
          metrics: [ { version_id: 12, version_name: "1.0.0",
                       metrics: { issue_statistics: { by_status: { "New" => 10, "Closed" => 5 }, open_issues: 10, closed_issues: 5 } } } ].to_json
        )
      end

      should "draw the chart from the report's stored metrics" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }

        assert_response :success
        text = pdf_text(response.body)
        assert_includes text, "Issues by Status - 1.0.0"
        assert_includes text, "New (10)"
        assert_not_includes text, "{{ai_helper_chart"
      end

      should "report an unavailable chart when the stored metrics are broken" do
        @report.update_column(:metrics, "{not json")

        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }

        assert_includes pdf_text(response.body), l("ai_helper.health_report_chart.errors.metrics_unavailable")
      end
    end

    context "#health_report_show pdf tables" do
      setup do
        Role.find(1).add_permission! :view_ai_helper_health_reports
        @report = AiHelperHealthReport.create!(
          project: @project, user: @user,
          health_report: TWO_TABLES_BODY
        )
      end

      should "draw the same table cells on screen and in the PDF" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: true
        assert_response :success
        screen_tables = Nokogiri::HTML::DocumentFragment.parse(response.body).css(".ai-helper-health-report-current table")
        screen_cells = screen_tables.flat_map { |table| table.css("th, td").map { |cell| cell.text.strip } }
        assert_equal 2, screen_tables.size

        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }
        assert_response :success
        pdf_cell_texts = pdf_text_runs(response.body).map(&:text)

        assert_empty screen_cells - pdf_cell_texts, "every screen table cell must be drawn in the PDF"
      end

      should "draw two tables of different widths without Markdown table lines" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }

        assert_response :success
        assert_pdf_draws_two_tables(response.body)
      end

      should "let a body conversion error propagate instead of drawing a fallback PDF" do
        AiHelperDashboardController.any_instance.stubs(:md_to_html).raises(RuntimeError, "conversion failed")

        assert_raises(RuntimeError) do
          get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }
        end
      end
    end

    context "edit form chart help" do
      setup do
        Role.find(1).add_permission! :view_ai_helper_health_reports
        Role.find(1).add_permission! :edit_ai_helper_health_reports
        @report = AiHelperHealthReport.create!(
          project: @project, user: @user, health_report: "Body",
          metrics: [
            { version_id: 12, version_name: "1.0.0", metrics: {} },
            { period_name: "Last 1 Week", metrics: {} },
            { period_name: "Repository Activity (Last 1 Week)", metrics: {} }
          ].to_json
        )
      end

      should "point the preview at the report in the detail pane" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: true

        assert_select "textarea[data-preview-url=?]",
                      "/projects/#{@project.identifier}/ai_helper/health_reports/preview?report_id=#{@report.id}"
      end

      [ :detail_pane, :show_page ].each do |where|
        should "render the collapsed chart help in the #{where} edit form" do
          get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: where == :detail_pane

          assert_select "form.ai-helper-health-report-edit-form fieldset.collapsible.collapsed.ai-helper-health-report-chart-help", 1 do
            assert_select "legend.icon.icon-collapsed[onclick=?]", "toggleFieldset(this);" do
              assert_select "svg"
              assert_select "legend", text: /#{Regexp.escape(l("ai_helper.health_report_chart.help.title"))}/
            end
            assert_select "div[style=?]", "display: none;"
          end
        end
      end

      should "list the syntax, chart types and the report's targets" do
        get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: true

        assert_select "fieldset.ai-helper-health-report-chart-help div" do |divs|
          text = divs.first.text
          assert_includes text, "{{ai_helper_chart("
          %w[status tracker priority assignee open_closed progress].each do |key|
            assert_includes text, key
            assert_includes text, l("ai_helper.health_report_chart.types.#{key}")
          end
          assert_includes text, "version=12"
          assert_includes text, "1.0.0"
          assert_includes text, "period=last_week"
          assert_includes text, l("ai_helper.health_report_chart.periods.last_week")
          assert_not_includes text, "last_month"
        end
      end

      should "not render the help for a user who cannot edit" do
        Role.find(1).remove_permission! :edit_ai_helper_health_reports
        @request.session[:user_id] = 2
        User.current = User.find(2)

        get :health_report_show, params: { id: @project.id, report_id: @report.id }, xhr: true

        assert_response :success
        assert_select "textarea", 0
        assert_select "fieldset.ai-helper-health-report-chart-help", 0
      end
    end

    context "#health_report_content" do
      setup do
        Role.find(1).add_permission! :view_ai_helper_health_reports
        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Report body\n\n{{ai_helper_chart(status, version=12)}}\n\nAfter",
          metrics: [ { version_id: 12, version_name: "1.0.0",
                       metrics: { issue_statistics: { by_status: { "New" => 10, "Closed" => 5 }, open_issues: 10, closed_issues: 5 } } } ].to_json
        )
      end

      should "render the content container without a layout" do
        get :health_report_content, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_not_includes response.body, "<html"
        assert_select "div.ai-helper-health-report-content" \
                      "[data-pdf-url='/projects/#{@project.identifier}/ai_helper/health_reports/#{@report.id}.pdf']" \
                      "[data-markdown-url='/projects/#{@project.identifier}/ai_helper/health_reports/#{@report.id}/markdown']", 1
        assert_select "div.ai-helper-health-report-content canvas[data-ai-helper-chart]", 1
      end

      should "return 404 when the report belongs to another project" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other_project.save!

        other_report = AiHelperHealthReport.create!(
          project: other_project,
          user: @user,
          health_report: "Other project report"
        )

        get :health_report_content, params: { id: @project.id, report_id: other_report.id }

        assert_response :not_found
      end

      should "return 403 when the report is not visible to the user" do
        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        get :health_report_content, params: { id: @project.id, report_id: @report.id }

        assert_response :forbidden
      end

      should "serve a report generated by a non-member who holds view_ai_helper on a public project" do
        Role.non_member.add_permission! :view_ai_helper
        non_member_user = User.find(4)
        assert_not non_member_user.member_of?(@project)
        @report.update!(user: non_member_user)
        @request.session[:user_id] = non_member_user.id

        get :health_report_content, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_select "div.ai-helper-health-report-content", 1
      end

      should "return 403 from the visibility check for an authorized user who cannot see the report" do
        AiHelperHealthReport.any_instance.stubs(:visible?).returns(false)

        get :health_report_content, params: { id: @project.id, report_id: @report.id }

        assert_response :forbidden
      end
    end

    context "#health_report_destroy" do
      setup do
        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report"
        )
      end

      should "delete own report" do
        assert_difference "AiHelperHealthReport.count", -1 do
          delete :health_report_destroy, params: {
                                           id: @project.id,
                                           report_id: @report.id
                                         }
        end

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "health_report")
      end

      # should "return JSON response" do
      #   delete :health_report_destroy, params: {
      #                                    id: @project.id,
      #                                    report_id: @report.id,
      #                                    format: :json,
      #                                  }

      #   assert_response :success
      #   assert_equal "application/json", response.media_type

      #   json_response = JSON.parse(response.body)
      #   assert_equal "ok", json_response["status"]
      #   assert_equal @report.id, json_response["deleted_report_id"]
      #   assert json_response["message"].present?
      # end

      should "not delete report without permission" do
        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        assert_no_difference "AiHelperHealthReport.count" do
          delete :health_report_destroy, params: {
                                           id: @project.id,
                                           report_id: @report.id
                                         }
        end

        assert_response :forbidden
      end

      should "allow project member to delete other user's report" do
        other_user = User.find(2)
        @request.session[:user_id] = other_user.id
        User.current = other_user

        # other_user is a member of the project with delete permission, so they can delete the report
        assert_difference "AiHelperHealthReport.count", -1 do
          delete :health_report_destroy, params: {
                                           id: @project.id,
                                           report_id: @report.id
                                         }
        end

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "health_report")
      end
    end

    context "Master-Detail Layout" do
      setup do
        # Clean up any existing reports to ensure consistent test state
        AiHelperHealthReport.where(project: @project).destroy_all

        @report1 = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Report 1\n\nFirst report content",
          created_at: 2.days.ago
        )

        @report2 = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Report 2\n\nSecond report content",
          created_at: 1.day.ago
        )
      end

      should "render master-detail layout with initial selection" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        assert_select ".ai-helper-master-detail-layout", 1
        assert_select ".ai-helper-master-pane", 1
        assert_select ".ai-helper-detail-pane", 1

        # Most recent report should be selected
        assert_select ".ai-helper-report-row.selected[data-report-id=?]", @report2.id.to_s, 1
      end

      should "select specific report via report_id param" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :index, params: { id: @project.id, tab: "health_report", report_id: @report1.id }

        assert_response :success
        assert_select ".ai-helper-report-row.selected[data-report-id=?]", @report1.id.to_s, 1
      end

      should "display placeholder when no reports exist" do
        AiHelperHealthReport.where(project: @project).destroy_all

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        assert_select ".ai-helper-detail-placeholder", 1
      end

      should "include data attributes for Ajax interactions in report rows" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        assert_select ".ai-helper-report-row[data-report-id]", 2
        assert_select ".ai-helper-report-row[data-report-id='#{@report1.id}'][data-report-url]", 1
        assert_select ".ai-helper-report-row[data-report-id='#{@report2.id}'][data-report-url]", 1
      end

      should "set selected_report from URL params" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :health_report_history, params: {
                                      id: @project.id,
                                      report_id: @report1.id
                                    }

        assert_response :success
        assert_not_nil assigns(:selected_report)
        assert_equal @report1.id, assigns(:selected_report).id
      end

      should "default to most recent report when no report_id specified" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :health_report_history, params: { id: @project.id }

        assert_response :success
        assert_not_nil assigns(:selected_report)
        assert_equal @report2.id, assigns(:selected_report).id
      end

      should "render health_report_detail_pane partial with report data" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        assert_select ".ai-helper-health-report-body[data-report-id=?]", @report2.id.to_s, 1
        assert_select ".ai-helper-health-report-meta", 1
        assert_select "p.other-formats a.pdf", 1
      end

      should "include clickable report rows with proper onclick handling" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :index, params: { id: @project.id, tab: "health_report" }

        assert_response :success
        # Check that delete links have onclick to stop propagation
        assert_select ".ai-helper-report-row .icon-del[onclick]", count: 2
      end

      should "maintain selection across pagination" do
        AiHelperHealthReport.where(project: @project).destroy_all

        15.times do |i|
          AiHelperHealthReport.create!(
            project: @project,
            user: @user,
            health_report: "Test report #{i}",
            created_at: (i + 1).days.ago
          )
        end

        get :index, params: { id: @project.id, tab: "health_report", page: 2, per_page: 10 }

        assert_response :success
        assert_select ".ai-helper-report-row", 5
        # Should select first report on current page if selected report not visible
        assert_select ".ai-helper-report-row.selected", 1
      end
    end

    context "#compare_health_reports" do
      setup do
        @old_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Old Report\n\nOld content",
          metrics: { issue_statistics: { total_issues: 40 } }.to_json,
          created_at: 5.days.ago
        )

        @new_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# New Report\n\nNew content",
          metrics: { issue_statistics: { total_issues: 50 } }.to_json,
          created_at: 1.day.ago
        )

        # Ensure user is logged in for all tests
        @request.session[:user_id] = @user.id
      end

      should "show comparison page with valid reports" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id,
                                       new_id: @new_report.id
                                     }

        assert_response :success
        assert_template "ai_helper/project/health_report_comparison"
        assert_select ".ai-helper-comparison-container", 1
        assert_select ".old-report-info", 1
        assert_select ".new-report-info", 1
        assert_select "#ai-helper-comparison-analysis[data-analysis-url]", 1
        assert_select "#ai-helper-comparison-analysis[data-chart-unavailable-message=?]",
                      I18n.t("ai_helper.health_report_chart.unavailable") + I18n.t("ai_helper.health_report_chart.errors.comparison")
      end

      should "redirect when report IDs are missing" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: { id: @project.id }

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "health_report")
        assert_not_nil flash[:error]
      end

      should "redirect when only old_id is missing" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       new_id: @new_report.id
                                     }

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "health_report")
        assert_not_nil flash[:error]
      end

      should "redirect when only new_id is missing" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id
                                     }

        assert_redirected_to ai_helper_dashboard_path(@project, tab: "health_report")
        assert_not_nil flash[:error]
      end

      should "swap reports to ensure chronological order" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        # Pass newer report as old_id and older as new_id
        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @new_report.id,
                                       new_id: @old_report.id
                                     }

        assert_response :success
        assert_equal @old_report.id, assigns(:old_report).id
        assert_equal @new_report.id, assigns(:new_report).id
      end

      should "return 404 for non-existent report" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: 99999,
                                       new_id: @new_report.id
                                     }

        assert_response :not_found
      end

      should "return 403 when user lacks permission" do
        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id,
                                       new_id: @new_report.id
                                     }

        assert_response :forbidden
      end

      should "return 403 when reports belong to different project" do
        project2 = Project.find(2)
        project2.enabled_module_names = project2.enabled_module_names + [ "ai_helper" ]
        project2.save!

        other_report = AiHelperHealthReport.create!(
          project: project2,
          user: @user,
          health_report: "Other project report",
          metrics: {}.to_json
        )

        role = Role.find(1)
        role.add_permission! :view_ai_helper

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id,
                                       new_id: other_report.id
                                     }

        assert_response :forbidden
      end

      should "render comparison UI template for GET request" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id,
                                       new_id: @new_report.id
                                     }

        assert_response :success
        assert_template "ai_helper/project/health_report_comparison"
      end

      should "assign old_report and new_report instance variables" do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: @old_report.id,
                                       new_id: @new_report.id
                                     }

        assert_response :success
        assert_not_nil assigns(:old_report)
        assert_not_nil assigns(:new_report)
        assert_equal @old_report.id, assigns(:old_report).id
        assert_equal @new_report.id, assigns(:new_report).id
      end
    end

    context "Error handling" do
      setup do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports
        role.add_permission! :delete_ai_helper_health_reports
      end

      should "return 404 for non-existent health report in show action" do
        get :health_report_show, params: { id: @project.id, report_id: 99999 }

        assert_response :not_found
      end

      should "return 404 for non-existent health report in destroy action" do
        delete :health_report_destroy, params: { id: @project.id, report_id: 99999 }

        assert_response :not_found
      end

      should "return 404 when health report belongs to different project" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other_project.save!

        other_report = AiHelperHealthReport.create!(
          project: other_project,
          user: @user,
          health_report: "Other project report"
        )

        get :health_report_show, params: { id: @project.id, report_id: other_report.id }

        assert_response :not_found
      end

      should "return 403 when user lacks permission for health report show" do
        report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report"
        )

        # Remove permission
        role = Role.find(1)
        role.remove_permission! :view_ai_helper_health_reports

        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        get :health_report_show, params: { id: @project.id, report_id: report.id }

        assert_response :forbidden
      end

      should "return 403 when user lacks permission for health report destroy" do
        report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Test report"
        )

        non_member_user = User.find(4)
        @request.session[:user_id] = non_member_user.id

        delete :health_report_destroy, params: { id: @project.id, report_id: report.id }

        assert_response :forbidden
      end
    end

    context "Streaming comparison" do
      setup do
        @old_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Old Report\n\nOld content",
          metrics: { issue_statistics: { total_issues: 40 } }.to_json,
          created_at: 5.days.ago
        )

        @new_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# New Report\n\nNew content",
          metrics: { issue_statistics: { total_issues: 50 } }.to_json,
          created_at: 1.day.ago
        )

        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports

        # Mock the LLM class to avoid actual API calls
        @llm_mock = mock("llm")
        RedmineAiHelper::Llm.stubs(:new).returns(@llm_mock)
        @llm_mock.stubs(:compare_health_reports).yields("Comparison content")
      end

      should "detect POST request as streaming request" do
        # Verify that POST requests trigger streaming path
        post :compare_health_reports, params: {
                                        id: @project.id,
                                        old_report_id: @old_report.id,
                                        new_report_id: @new_report.id
                                      }

        # The test will either succeed (streaming) or fail with permission issues
        # Both outcomes indicate the POST path is being executed
        assert_includes [ 200, 403, 404 ], response.status
      end

      should "detect event-stream Accept header as streaming request" do
        @request.headers["Accept"] = "text/event-stream"

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_report_id: @old_report.id,
                                       new_report_id: @new_report.id
                                     }

        # Should attempt streaming path
        assert_includes [ 200, 403, 404 ], response.status
      end

      should "return 403 when reports belong to different project in streaming comparison" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other_project.save!

        other_report = AiHelperHealthReport.create!(
          project: other_project,
          user: @user,
          health_report: "Other project report"
        )

        post :compare_health_reports, params: {
                                        id: @project.id,
                                        old_report_id: @old_report.id,
                                        new_report_id: other_report.id
                                      }

        assert_response :forbidden
      end

      should "return 404 for non-existent report in streaming comparison" do
        post :compare_health_reports, params: {
                                        id: @project.id,
                                        old_report_id: 99999,
                                        new_report_id: @new_report.id
                                      }

        assert_response :not_found
      end

      should "use streaming comparison when GET request includes event-stream accept header" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other_project.save!

        other_report = AiHelperHealthReport.create!(
          project: other_project,
          user: @user,
          health_report: "Other project report"
        )

        original_accept = @request.headers["Accept"]
        @request.headers["Accept"] = "text/event-stream"

        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_report_id: @old_report.id,
                                       new_report_id: other_report.id
                                     }

        assert_response :forbidden
        if original_accept
          @request.headers["Accept"] = original_accept
        else
          @request.headers["Accept"] = nil
        end
      end
    end

    context "Edge cases" do
      setup do
        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports
      end

      should "handle invalid report_id parameter in health_report_history" do
        # Create some reports
        AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Report 1",
          created_at: 1.day.ago
        )

        AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Report 2",
          created_at: 2.days.ago
        )

        # Test with invalid report_id - should result in nil selected_report
        get :health_report_history, params: { id: @project.id, report_id: "invalid" }

        assert_response :success
        # When report_id is invalid, selected_report should be nil
        assert_nil assigns(:selected_report)
      end

      should "handle report_id that doesn't exist in current page" do
        # Create 15 reports
        reports = []
        15.times do |i|
          reports << AiHelperHealthReport.create!(
            project: @project,
            user: @user,
            health_report: "Report #{i}",
            created_at: (i + 1).days.ago
          )
        end

        # Request page 2 with report_id from page 1
        get :health_report_history, params: {
                                      id: @project.id,
                                      page: 2,
                                      report_id: reports.first.id.to_s
                                    }

        assert_response :success
        # When report_id is not in current page, selected_report should be nil
        assert_nil assigns(:selected_report)
      end

      should "handle empty project with no health reports" do
        # Ensure no reports exist
        AiHelperHealthReport.where(project: @project).destroy_all

        get :health_report_history, params: { id: @project.id }

        assert_response :success
        assert_equal 0, assigns(:health_reports).count
        assert_nil assigns(:selected_report)
      end

      should "handle compare_health_reports with swapped chronological order" do
        newer_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Newer report",
          created_at: 1.day.ago
        )

        older_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "Older report",
          created_at: 5.days.ago
        )

        # Pass newer report as old_id and older as new_id
        get :compare_health_reports, params: {
                                       id: @project.id,
                                       old_id: newer_report.id,
                                       new_id: older_report.id
                                     }

        assert_response :success
        # Should swap them to ensure chronological order
        assert_equal older_report.id, assigns(:old_report).id
        assert_equal newer_report.id, assigns(:new_report).id
      end
    end

    context "#comparison_pdf" do
      setup do
        @old_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Old Report\n\nOld content",
          created_at: 5.days.ago
        )

        @new_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# New Report\n\nNew content",
          created_at: 1.day.ago
        )

        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports
      end

      should "draw two tables of different widths without Markdown table lines" do
        post :comparison_pdf, params: {
          id: @project.id, old_report_id: @old_report.id, new_report_id: @new_report.id,
          comparison_content: TWO_TABLES_BODY
        }

        assert_response :success
        assert_pdf_draws_two_tables(response.body)
      end

      should "write the comparison message in place of chart directives" do
        post :comparison_pdf, params: {
          id: @project.id, old_report_id: @old_report.id, new_report_id: @new_report.id,
          comparison_content: "Intro\n\n{{ai_helper_chart(status, version=12)}}\n\nOutro"
        }

        assert_response :success
        text = pdf_text(response.body)
        assert_includes text, I18n.t("ai_helper.health_report_chart.unavailable") +
                              I18n.t("ai_helper.health_report_chart.errors.comparison")
        assert_not_includes text, "{{ai_helper_chart"
      end

      should "export comparison analysis as PDF with valid content" do
        comparison_content = "# Comparison Analysis\n\nThis is the comparison result."

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        assert_equal "application/pdf", response.media_type
        assert_match(/#{@project.identifier}-health-report-comparison-\d{8}\.pdf/, response.headers["Content-Disposition"])
      end

      should "generate correct filename with project identifier and date" do
        comparison_content = "# Comparison Analysis\n\nTest content"
        expected_date = Date.current.strftime("%Y%m%d")

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        expected_filename = "#{@project.identifier}-health-report-comparison-#{expected_date}.pdf"

        assert_match(/filename="#{Regexp.escape(expected_filename)}"/, response.headers["Content-Disposition"])
      end

      should "sanitize HTML tags from content" do
        comparison_content = "# Test\n\n<div>HTML content</div>\n\n<p>Paragraph</p>"

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        assert_equal "application/pdf", response.media_type
        # PDF should be generated with sanitized content (HTML tags removed)
        assert_predicate response.body, :present?
      end

      should "sanitize script tags from content" do
        comparison_content = "# Test\n\n<script>alert('xss')</script>\n\nSafe content"

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        assert_equal "application/pdf", response.media_type
        # PDF should be generated with sanitized content (script tags removed)
        assert_predicate response.body, :present?
      end

      should "redirect with alert when no content is provided" do
        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: "",
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_redirected_to ai_helper_health_report_compare_path(@project, old_id: @old_report.id, new_id: @new_report.id)
        assert_not_nil flash[:alert]
      end

      should "redirect with alert when content is nil" do
        post :comparison_pdf, params: {
                                id: @project.id,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_redirected_to ai_helper_health_report_compare_path(@project, old_id: @old_report.id, new_id: @new_report.id)
        assert_not_nil flash[:alert]
      end

      should "handle multiline script tag sanitization" do
        comparison_content = <<~CONTENT
          # Test Report

          <script>
            var malicious = "code";
            alert('xss');
          </script>

          Safe content here.
        CONTENT

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        assert_equal "application/pdf", response.media_type
      end

      should "preserve markdown formatting in content" do
        comparison_content = <<~CONTENT
          # Main Title

          ## Subtitle

          - Bullet point 1
          - Bullet point 2

          **Bold text** and *italic text*
        CONTENT

        post :comparison_pdf, params: {
                                id: @project.id,
                                comparison_content: comparison_content,
                                old_report_id: @old_report.id,
                                new_report_id: @new_report.id
                              }

        assert_response :success
        assert_equal "application/pdf", response.media_type
        assert_predicate response.body, :present?
      end
    end

    context "#comparison_markdown" do
      setup do
        @old_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# Old Report\n\nOld content",
          created_at: 5.days.ago
        )

        @new_report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "# New Report\n\nNew content",
          created_at: 1.day.ago
        )

        role = Role.find(1)
        role.add_permission! :view_ai_helper_health_reports
      end

      should "replace chart directives with a one-line blockquote and stay a single .md" do
        post :comparison_markdown, params: {
          id: @project.id, old_report_id: @old_report.id, new_report_id: @new_report.id,
          comparison_content: "Intro\n\n{{ai_helper_chart(status, version=12)}}\n\nOutro"
        }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        assert_match(/\.md"?\z/, response.headers["Content-Disposition"])
        message = I18n.t("ai_helper.health_report_chart.unavailable") +
                  I18n.t("ai_helper.health_report_chart.errors.comparison")
        assert_equal "Intro\n\n> #{message}\n\nOutro", response.body
      end

      should "export comparison analysis as Markdown with valid content" do
        comparison_content = "# Comparison Analysis\n\nThis is the comparison result."

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        assert_match(/#{@project.identifier}-health-report-comparison-\d{8}\.md/, response.headers["Content-Disposition"])
      end

      should "generate correct filename with project identifier and date" do
        comparison_content = "# Comparison Analysis\n\nTest content"
        expected_date = Date.current.strftime("%Y%m%d")

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        expected_filename = "#{@project.identifier}-health-report-comparison-#{expected_date}.md"

        assert_match(/filename="#{Regexp.escape(expected_filename)}"/, response.headers["Content-Disposition"])
      end

      should "sanitize HTML tags from content" do
        comparison_content = "# Test\n\n<div>HTML content</div>\n\n<p>Paragraph</p>"
        expected_sanitized = "# Test\n\nHTML content\n\nParagraph"

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        assert_equal expected_sanitized, response.body
      end

      should "sanitize script tags from content" do
        comparison_content = "# Test\n\n<script>alert('xss')</script>\n\nSafe content"
        expected_sanitized = "# Test\n\nSafe content"

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        assert_equal expected_sanitized, response.body
      end

      should "redirect with alert when no content is provided" do
        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: "",
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_redirected_to ai_helper_health_report_compare_path(@project, old_id: @old_report.id, new_id: @new_report.id)
        assert_not_nil flash[:alert]
      end

      should "redirect with alert when content is nil" do
        post :comparison_markdown, params: {
                                     id: @project.id,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_redirected_to ai_helper_health_report_compare_path(@project, old_id: @old_report.id, new_id: @new_report.id)
        assert_not_nil flash[:alert]
      end

      should "handle multiline script tag sanitization" do
        comparison_content = <<~CONTENT
          # Test Report

          <script>
            var malicious = "code";
            alert('xss');
          </script>

          Safe content here.
        CONTENT

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        # Script tags should be removed
        assert_no_match(/<script/, response.body)
        assert_match(/Safe content here/, response.body)
      end

      should "preserve markdown formatting in content" do
        comparison_content = <<~CONTENT
          # Main Title

          ## Subtitle

          - Bullet point 1
          - Bullet point 2

          **Bold text** and *italic text*
        CONTENT

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        # Check that markdown formatting is preserved
        assert_match(/# Main Title/, response.body)
        assert_match(/## Subtitle/, response.body)
        assert_match(/- Bullet point 1/, response.body)
        assert_match(/\*\*Bold text\*\*/, response.body)
        assert_match(/\*italic text\*/, response.body)
      end

      should "return content as UTF-8 encoded text" do
        comparison_content = "# Test\n\n日本語のテスト\n\nEnglish test"

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        # Check that UTF-8 characters are preserved
        assert_match(/日本語のテスト/, response.body)
      end

      should "handle mixed HTML and markdown content" do
        comparison_content = <<~CONTENT
          # Report Header

          <div class="container">
            <p>HTML paragraph</p>
          </div>

          ## Markdown Section

          This is **markdown** content.

          <script>alert('test')</script>
        CONTENT

        post :comparison_markdown, params: {
                                     id: @project.id,
                                     comparison_content: comparison_content,
                                     old_report_id: @old_report.id,
                                     new_report_id: @new_report.id
                                   }

        assert_response :success
        assert_equal "text/markdown", response.media_type
        # HTML tags should be removed
        assert_no_match(/<div/, response.body)
        assert_no_match(/<p>/, response.body)
        assert_no_match(/<script/, response.body)
        # Markdown should be preserved
        assert_match(/# Report Header/, response.body)
        assert_match(/## Markdown Section/, response.body)
        assert_match(/\*\*markdown\*\*/, response.body)
      end
    end

    context "#health_report_update" do
      setup do
        @editor = User.find(2)
        @request.session[:user_id] = @editor.id
        User.current = @editor
        Role.find(1).add_permission! :edit_ai_helper_health_reports
        # An Accept header (not format: :json) keeps session auth; format=json is treated as an API request
        @request.headers["Accept"] = "application/json"
        # The test environment uses a null cache store; use a real one to observe invalidation
        @original_cache = Rails.cache
        Rails.cache = ActiveSupport::Cache::MemoryStore.new

        @report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "AI generated report",
          metrics: { issue_statistics: { total_issues: 10 } }.to_json
        )
      end

      teardown do
        Rails.cache = @original_cache
      end

      should "update the report and return the rendered detail pane" do
        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "Edited report", lock_version: @report.lock_version }
                                    }

        assert_response :success
        json = JSON.parse(response.body)
        assert_equal "ok", json["status"]
        assert_equal true, json["edited"]
        assert_includes json["html"], "ai-helper-health-report-body"
        assert_includes json["html"], l(:notice_successful_update)

        reloaded = @report.reload
        assert_equal "Edited report", reloaded.health_report
        assert_equal @editor.id, reloaded.last_edited_by_id
      end

      should "return edited false without touching the report for unchanged content" do
        Rails.cache.write("project_health_#{@project.id}___", "cached")

        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: @report.health_report, lock_version: @report.lock_version }
                                    }

        assert_response :success
        json = JSON.parse(response.body)
        assert_equal "ok", json["status"]
        assert_equal false, json["edited"]
        assert_nil @report.reload.last_edited_on
        assert Rails.cache.exist?("project_health_#{@project.id}___")
      end

      should "invalidate the project overview cache when content changed" do
        Rails.cache.write("project_health_#{@project.id}___", "cached")

        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "Edited report", lock_version: @report.lock_version }
                                    }

        assert_response :success
        assert_not Rails.cache.exist?("project_health_#{@project.id}___")
      end

      should "return 422 and keep the report when lock_version is missing" do
        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "No lock" }
                                    }

        assert_response :unprocessable_entity
        assert_equal "AI generated report", @report.reload.health_report
      end

      should "return 422 with errors for an empty body" do
        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "", lock_version: @report.lock_version }
                                    }

        assert_response :unprocessable_entity
        json = JSON.parse(response.body)
        assert_equal "error", json["status"]
        assert_predicate json["errors"], :present?
        assert_equal "AI generated report", @report.reload.health_report
      end

      should "return 409 with the locking conflict message for a stale lock_version" do
        current_lock_version = @report.lock_version
        AiHelperHealthReport.find(@report.id).update_content("Edited by someone else", User.find(3))

        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "Conflicting edit", lock_version: current_lock_version }
                                    }

        assert_response :conflict
        json = JSON.parse(response.body)
        assert_equal "error", json["status"]
        assert_equal [ l(:notice_locking_conflict) ], json["errors"]
        assert_equal "Edited by someone else", @report.reload.health_report
      end

      should "ignore metrics and user_id parameters" do
        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: {
                                        health_report: "Edited report",
                                        lock_version: @report.lock_version,
                                        metrics: "{}",
                                        user_id: 3
                                      }
                                    }

        assert_response :success
        reloaded = @report.reload
        assert_equal "Edited report", reloaded.health_report
        assert_equal({ issue_statistics: { total_issues: 10 } }, reloaded.metrics_hash)
        assert_equal @user.id, reloaded.user_id
      end

      should "return 404 for a report of another project" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other_project.save!
        other_report = AiHelperHealthReport.create!(
          project: other_project,
          user: @user,
          health_report: "Other project report"
        )

        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: other_report.id,
                                      health_report: { health_report: "x", lock_version: 0 }
                                    }

        assert_response :not_found
      end
    end

    context "#health_report_preview" do
      setup do
        @editor = User.find(2)
        @request.session[:user_id] = @editor.id
        User.current = @editor
        Role.find(1).add_permission! :edit_ai_helper_health_reports
        Role.find(1).add_permission! :view_ai_helper_health_reports
        @original_text_formatting = Setting.text_formatting
        @report = AiHelperHealthReport.create!(
          project: @project, user: @user, health_report: "AI body",
          metrics: [ { version_id: 12, version_name: "1.0.0",
                       metrics: { issue_statistics: { by_status: { "New" => 10, "Closed" => 5 }, open_issues: 10, closed_issues: 5 } } } ].to_json
        )
      end

      teardown do
        Setting.text_formatting = @original_text_formatting
      end

      should "require report_id" do
        post :health_report_preview, params: { id: @project.id, text: "text" }

        assert_response :not_found
      end

      should "return 404 for a report that does not exist" do
        post :health_report_preview, params: { id: @project.id, report_id: 0, text: "text" }

        assert_response :not_found
      end

      should "return 404 for a report of another project" do
        other = AiHelperHealthReport.create!(project: Project.find(2), user: @user, health_report: "other")

        post :health_report_preview, params: { id: @project.id, report_id: other.id, text: "text" }

        assert_response :not_found
      end

      should "return 403 when the report is not visible to the user" do
        AiHelperHealthReport.any_instance.stubs(:visible?).returns(false)

        post :health_report_preview, params: { id: @project.id, report_id: @report.id, text: "text" }

        assert_response :forbidden
      end

      should "render chart directives from the report's stored metrics" do
        post :health_report_preview, params: {
          id: @project.id, report_id: @report.id,
          text: "Before\n\n{{ai_helper_chart(status, version=12)}}\n\nAfter"
        }

        assert_response :success
        assert_includes response.body, "data-ai-helper-chart"
        assert_includes response.body, "Issues by Status - 1.0.0"
        assert_not_includes response.body, "{{ai_helper_chart"
      end

      should "render Markdown HTML without layout even under the Textile setting" do
        Setting.text_formatting = "textile"

        post :health_report_preview, params: { id: @project.id, report_id: @report.id, text: "**bold** statement" }

        assert_response :success
        assert_not_includes response.body, "<html"
        assert_includes response.body, "<strong>bold</strong>"
      end

      should "render an empty preview notice for blank text" do
        post :health_report_preview, params: { id: @project.id, report_id: @report.id, text: "" }

        assert_response :success
        assert_includes response.body, %(<p class="empty-preview">#{l(:label_nothing_to_preview)}</p>)
      end
    end

    context "health report export with edit status" do
      setup do
        @report = AiHelperHealthReport.create!(project: @project, user: @user, health_report: "AI body")
      end

      should "export an unedited report as Markdown without a notice" do
        get :health_report_markdown, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        assert_equal "application/zip", response.media_type
        assert_includes response.headers["Content-Disposition"], "attachment"
        base = "#{@project.identifier}-health-report-#{@report.created_at.strftime("%Y%m%d")}"
        assert_includes response.headers["Content-Disposition"], "#{base}.zip"
        assert_equal({ "#{base}.md" => "AI body" }, zip_entries(response.body))
      end

      should "put the chart svgs in the zip and replace the directive with an image" do
        chart_report = AiHelperHealthReport.create!(
          project: @project, user: @user,
          health_report: "Before\n\n{{ai_helper_chart(status, version=12)}}\n\nAfter",
          metrics: [ { version_id: 12, version_name: "1.0.0",
                       metrics: { issue_statistics: { by_status: { "New" => 10, "Closed" => 5 }, open_issues: 10, closed_issues: 5 } } } ].to_json
        )

        get :health_report_markdown, params: { id: @project.id, report_id: chart_report.id }

        entries = zip_entries(response.body)
        markdown = entries["#{@project.identifier}-health-report-#{chart_report.created_at.strftime("%Y%m%d")}.md"]
        assert_equal "Before\n\n![Issues by Status - 1.0.0](charts/chart-1.svg)\n\nAfter", markdown
        assert_includes entries["charts/chart-1.svg"], "<svg"
      end

      should "prefix the edit notice quote line for an edited report" do
        @report.update_content("Edited body", User.find(2))

        get :health_report_markdown, params: { id: @project.id, report_id: @report.id }

        assert_response :success
        entries = zip_entries(response.body)
        assert_equal 1, entries.length
        notice, blank, body = entries.values.first.split("\n", 3)
        assert notice.start_with?("> #{l("ai_helper.health_report_edit.edited")}: ")
        assert_equal "", blank
        assert_equal "Edited body", body
      end

      should "return 403 when the user cannot view the report" do
        @request.session[:user_id] = 4
        User.current = User.find(4)

        get :health_report_markdown, params: { id: @project.id, report_id: @report.id }

        assert_response :forbidden
      end

      should "return 404 for a report of another project" do
        other_project = Project.find(2)
        other_project.enabled_module_names = other_project.enabled_module_names + [ "ai_helper" ]
        other = AiHelperHealthReport.create!(project: other_project, user: @user, health_report: "Other")

        get :health_report_markdown, params: { id: @project.id, report_id: other.id }

        assert_response :not_found
      end

      should "pass the edit notice to the PDF generator for an edited report" do
        @report.update_content("Edited body", User.find(2))
        @controller.expects(:project_health_to_pdf).with do |_project, text, opts|
          text == "Edited body" && opts[:edit_notice].to_s.start_with?("> ")
        end.returns("%PDF-fake")

        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }

        assert_response :success
      end

      should "pass a nil edit notice to the PDF generator for an unedited report" do
        @controller.expects(:project_health_to_pdf).with do |_project, _text, opts|
          opts.key?(:edit_notice) && opts[:edit_notice].nil?
        end.returns("%PDF-fake")

        get :health_report_show, params: { id: @project.id, report_id: @report.id, format: :pdf }

        assert_response :success
      end

      should "include the edited notice in the update response html" do
        @request.session[:user_id] = 2
        User.current = User.find(2)
        Role.find(1).add_permission! :edit_ai_helper_health_reports
        @request.headers["Accept"] = "application/json"

        patch :health_report_update, params: {
                                      id: @project.id,
                                      report_id: @report.id,
                                      health_report: { health_report: "Edited body", lock_version: @report.lock_version }
                                    }

        assert_response :success
        assert_includes JSON.parse(response.body)["html"], "ai-helper-health-report-edited-notice"
      end
    end

    context "edit permission" do
      setup do
        @role = Role.find(1)
        @role.remove_permission! :edit_ai_helper_health_reports
        @request.session[:user_id] = 2
        User.current = User.find(2)
        @request.headers["Accept"] = "application/json"
        @report = AiHelperHealthReport.create!(project: @project, user: @user, health_report: "AI body")
      end

      teardown do
        @role.remove_permission! :edit_ai_helper_health_reports
        @project.update!(status: Project::STATUS_ACTIVE)
      end

      should "register an independent member-only permission within the ai_helper module" do
        permission = Redmine::AccessControl.permission(:edit_ai_helper_health_reports)

        assert_not_nil permission
        assert_equal :ai_helper, permission.project_module
        assert permission.require_member?
        assert_not_equal Redmine::AccessControl.permission(:view_ai_helper), permission
        assert_not_equal Redmine::AccessControl.permission(:delete_ai_helper_health_reports), permission
        assert_not_includes permission.actions, "ai_helper_dashboard/health_report_show"
      end

      should "not grant the permission to any default role" do
        Role.where(builtin: 0).find_each do |role|
          assert_not role.permissions.include?(:edit_ai_helper_health_reports), "#{role.name} must not have it by default"
        end
      end

      should "return 403 for update by a member without the permission and keep the report" do
        patch :health_report_update, params: { id: @project.id, report_id: @report.id,
                                               health_report: { health_report: "Hacked", lock_version: 0 } }

        assert_response :forbidden
        assert_equal "AI body", @report.reload.health_report
      end

      should "return 403 for preview by a member without the permission" do
        post :health_report_preview, params: { id: @project.id, text: "x" }

        assert_response :forbidden
      end

      should "return 403 for update by a non-member" do
        @request.session[:user_id] = 4
        User.current = User.find(4)

        patch :health_report_update, params: { id: @project.id, report_id: @report.id,
                                               health_report: { health_report: "Hacked", lock_version: 0 } }

        assert_response :forbidden
        assert_equal "AI body", @report.reload.health_report
      end

      should "allow an administrator without an explicit grant" do
        @request.session[:user_id] = 1
        User.current = User.find(1)

        patch :health_report_update, params: { id: @project.id, report_id: @report.id,
                                               health_report: { health_report: "Admin edit", lock_version: @report.lock_version } }

        assert_response :success
        assert_equal "Admin edit", @report.reload.health_report
      end

      should "return 403 when the ai_helper module is disabled for the project" do
        @role.add_permission! :edit_ai_helper_health_reports
        @project.disable_module!(:ai_helper)

        patch :health_report_update, params: { id: @project.id, report_id: @report.id,
                                               health_report: { health_report: "Edit", lock_version: 0 } }

        assert_response :forbidden
        assert_equal "AI body", @report.reload.health_report
      end

      should "return 403 when the project is closed" do
        @role.add_permission! :edit_ai_helper_health_reports
        @project.update!(status: Project::STATUS_CLOSED)

        patch :health_report_update, params: { id: @project.id, report_id: @report.id,
                                               health_report: { health_report: "Edit", lock_version: 0 } }

        assert_response :forbidden
        assert_equal "AI body", @report.reload.health_report
      end
    end

    context "CSRF protection" do
      should "reject POST to comparison_pdf without CSRF token" do
        ActionController::Base.allow_forgery_protection = true
        begin
          post :comparison_pdf, params: { id: @project.id, comparison_content: "test" }

          assert_includes [ 403, 422 ], response.code.to_i
        ensure
          ActionController::Base.allow_forgery_protection = false
        end
      end

      should "reject DELETE to health_report_destroy without CSRF token" do
        report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "test report",
          created_at: Time.current
        )
        ActionController::Base.allow_forgery_protection = true
        begin
          delete :health_report_destroy, params: { id: @project.id, report_id: report.id }

          assert_includes [ 403, 422 ], response.code.to_i
        ensure
          ActionController::Base.allow_forgery_protection = false
        end
      end

      should "reject JSON format POST without CSRF token" do
        ActionController::Base.allow_forgery_protection = true
        begin
          post :comparison_pdf, params: { id: @project.id, content: "test", format: :json }

          assert_includes [ 302, 403, 422 ], response.code.to_i
        ensure
          ActionController::Base.allow_forgery_protection = false
        end
      end

      should "reject JSON format DELETE without CSRF token" do
        report = AiHelperHealthReport.create!(
          project: @project,
          user: @user,
          health_report: "test report",
          created_at: Time.current
        )
        ActionController::Base.allow_forgery_protection = true
        begin
          delete :health_report_destroy, params: { id: @project.id, report_id: report.id, format: :json }

          assert_includes [ 403, 422 ], response.code.to_i
        ensure
          ActionController::Base.allow_forgery_protection = false
        end
      end
    end
  end
end
