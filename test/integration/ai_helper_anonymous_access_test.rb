# frozen_string_literal: true

require_relative "../test_helper"

# The anonymous user cannot use AI Helper, whichever role grants it the
# permissions: all visitors who are not logged in are one user in Redmine.
class AiHelperAnonymousAccessTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :user_preferences, :roles, :members, :member_roles,
           :enabled_modules, :trackers, :projects_trackers, :issue_statuses, :enumerations, :issues,
           :wikis, :wiki_pages, :wiki_contents

  AI_PERMISSIONS = %i[
    view_ai_helper settings_ai_helper delete_ai_helper_health_reports
    edit_ai_helper_health_reports manage_ai_helper_global_custom_commands
  ].freeze

  SECRET = "A secret question"
  SECRET_REPORT = "SECRET REPORT"

  # The AI Helper permissions plus the core ones that make Redmine render the
  # issue and wiki forms (the fixture wiki page is protected), so that only the AI Helper guards can hide the UI.
  PAGE_PERMISSIONS = (AI_PERMISSIONS + %i[
    view_issues add_issues edit_issues add_issue_notes manage_subtasks view_wiki_pages edit_wiki_pages
    protect_wiki_pages
  ]).freeze

  # page => the AI Helper elements it renders for a user with the permissions.
  PAGES = {
    "/projects/ecookbook" => [ ".ai-helper-project-health" ],
    "/issues/1" => [
      "#ai-helper-summary-fields", "#ai-helper-reply-fields", "#ai-helper-subissuer-generator-menu",
      "#ai-helper-description-checkbox-container", "#ai-helper-notes-checkbox-container"
    ],
    "/projects/ecookbook/issues/new" => [ "#ai-helper-description-checkbox-container" ],
    "/projects/ecookbook/wiki" => [ "#ai-helper-wiki-summary-fields" ],
    "/projects/ecookbook/wiki/CookBook_documentation/edit" => [ "#ai-helper-wiki-textarea-overlay" ]
  }.freeze

  COMMON_ELEMENTS = [
    "#aihelper-sidebar", "#ai-helper-stuff-todo-modal", "#main-menu a.ai-helper-dashboard",
    "script[src*=\"ai_helper_chat\"]"
  ].freeze

  setup do
    EnabledModule.create!(project_id: 1, name: "ai_helper")
    @conversation = FactoryBot.create(:ai_helper_conversation, user: User.anonymous)
    @conversation.messages << AiHelperMessage.new(role: "user", content: SECRET)
  end

  def use_model_profile
    setting = AiHelperSetting.find_or_create
    setting.model_profile = AiHelperModelProfile.create!(
      name: "Anonymous access profile", access_key: "test_key", llm_type: "OpenAI", llm_model: "gpt-3.5-turbo"
    )
    setting.save!
  end

  def grant_through_anonymous_group(permissions)
    create_member_with_exact_permissions(permissions, project: Project.find(1), user: Group.anonymous)
  end

  # "controller/action" => [ HTTP method, path, request options ]
  def action_requests(report)
    project = "/projects/ecookbook"
    helper = "#{project}/ai_helper"
    issue = "/ai_helper/issue/1"
    wiki = "/ai_helper/wiki/#{WikiPage.find(1).id}"
    reports = "#{helper}/health_reports"
    conversation = "#{helper}/conversation/#{@conversation.id}"
    {
      "ai_helper/chat" => [ :post, "#{helper}/chat", { params: { ai_helper_message: { content: "hello" } } } ],
      "ai_helper/chat_form" => [ :get, "#{helper}/chat_form" ],
      "ai_helper/reload" => [ :get, "#{helper}/reload" ],
      "ai_helper/clear" => [ :get, "#{helper}/clear" ],
      "ai_helper/call_llm" => [ :post, "#{helper}/call_llm" ],
      "ai_helper/history" => [ :get, "#{helper}/history" ],
      "ai_helper/conversation" => [ :delete, conversation ],
      "ai_helper/issue_summary" => [ :get, "#{issue}/summary" ],
      "ai_helper/generate_issue_summary" => [ :post, "#{issue}/generate_summary" ],
      "ai_helper/wiki_summary" => [ :get, "#{wiki}/summary" ],
      "ai_helper/generate_wiki_summary" => [ :post, "#{wiki}/generate_summary" ],
      "ai_helper/generate_issue_reply" => [ :post, "#{issue}/generate_reply" ],
      "ai_helper/generate_sub_issues" => [ :post, "#{issue}/subissue_gen" ],
      "ai_helper/add_sub_issues" => [ :post, "#{issue}/add_sub_issues" ],
      "ai_helper/similar_issues" => [ :get, "#{issue}/similar_issues" ],
      "ai_helper/check_duplicates" => [ :post, "#{helper}/check_duplicates" ],
      "ai_helper/project_health" => [ :get, "#{helper}/project_health" ],
      "ai_helper/generate_project_health" => [ :get, "#{helper}/generate_project_health" ],
      "ai_helper/project_health_pdf" => [ :post, "#{helper}/project_health_pdf" ],
      "ai_helper/project_health_markdown" => [ :post, "#{helper}/project_health_markdown" ],
      "ai_helper/project_health_metadata" => [ :get, "#{helper}/project_health_metadata" ],
      "ai_helper/suggest_completion" => [ :post, "#{helper}/issue/1/suggest_completion" ],
      "ai_helper/suggest_wiki_completion" => [ :post, "#{helper}/wiki/suggest_completion" ],
      "ai_helper/check_typos" => [ :post, "#{helper}/check_typos" ],
      "ai_helper/api_create_health_report" => [ :post, "#{helper}/health_report.json" ],
      "ai_helper/suggest_assignees" => [ :post, "#{helper}/issue/1/suggest_assignees" ],
      "ai_helper/stuff_todo" => [ :get, "#{helper}/stuff_todo" ],
      "ai_helper/assignable_users_for_tracker" => [ :get, "#{helper}/assignable_users" ],
      "ai_helper_dashboard/index" => [ :get, "#{helper}/dashboard" ],
      "ai_helper_dashboard/health_report_history" => [ :get, reports ],
      "ai_helper_dashboard/health_report_show" => [ :get, "#{reports}/#{report.id}" ],
      "ai_helper_dashboard/compare_health_reports" => [ :get, "#{reports}/compare" ],
      "ai_helper_dashboard/comparison_pdf" => [ :post, "#{reports}/compare/pdf" ],
      "ai_helper_dashboard/comparison_markdown" => [ :post, "#{reports}/compare/markdown" ],
      "ai_helper_dashboard/health_report_markdown" => [ :get, "#{reports}/#{report.id}/markdown" ],
      "ai_helper_dashboard/health_report_content" => [ :get, "#{reports}/#{report.id}/content" ],
      "ai_helper_dashboard/health_report_destroy" => [ :delete, "#{reports}/#{report.id}" ],
      "ai_helper_dashboard/health_report_update" => [ :patch, "#{reports}/#{report.id}", { params: { health_report: "changed" } } ],
      "ai_helper_dashboard/health_report_preview" => [ :post, "#{reports}/preview" ],
      "ai_helper_project_settings/update" => [ :patch, "#{project}/ai_helper_project_settings" ]
    }
  end

  def assert_refused
    assert_response :unauthorized
    assert_not_includes response.body, SECRET
    assert_not_includes response.body, @conversation.title
  end

  def assert_permission_checkbox(role, permission, count)
    get "/roles/#{role.id}/edit"

    assert_response :success
    assert_select "input[name=?][value=?]", "role[permissions][]", permission, count: count
  end

  def self.should_refuse_conversation_access
    should "refuse to show, delete, list and post conversations" do
      RedmineAiHelper::Llm.expects(:new).never
      base = "/projects/ecookbook/ai_helper"

      assert_no_difference [ "AiHelperConversation.count", "AiHelperMessage.count" ] do
        get "#{base}/conversation/#{@conversation.id}", xhr: true
        assert_refused
        delete "#{base}/conversation/#{@conversation.id}", xhr: true
        assert_refused
        get "#{base}/history", xhr: true
        assert_refused
        post "#{base}/chat", params: { ai_helper_message: { content: "hello" } }, xhr: true
        assert_refused
        post "#{base}/call_llm", xhr: true
        assert_refused
      end
    end

    should "redirect a page request to the sign-in page" do
      get "/projects/ecookbook/ai_helper/conversation/#{@conversation.id}"

      assert_response :redirect
      assert_match %r{/login}, response.location
    end
  end

  # QueriesController#filter passes UserQuery's nil view_permission to allowed_to?.
  should "leave a core permission check without a permission name unchanged" do
    get "/queries/filter", params: { type: "UserQuery", name: "status" }, xhr: true

    assert_response :unauthorized
  end

  context "with the Anonymous role granting view_ai_helper" do
    setup { Role.anonymous.add_permission!(:view_ai_helper) }

    should_refuse_conversation_access
  end

  context "with a role through the anonymous group" do
    setup do
      create_member_with_exact_permissions(AI_PERMISSIONS + [ :view_issues ], project: Project.find(1), user: Group.anonymous)
    end

    should_refuse_conversation_access
  end

  context "every AI Helper action" do
    setup do
      grant_through_anonymous_group(AI_PERMISSIONS + [ :view_issues, :view_wiki_pages ])
      @report = AiHelperHealthReport.create!(project: Project.find(1), user: User.find(2), health_report: SECRET_REPORT)
    end

    should "refuse each action without calling the LLM or touching data" do
      requests = action_requests(@report)
      granted = Redmine::AccessControl.permissions.select { |p| p.project_module == :ai_helper }.flat_map(&:actions)
      # ai_helper_project_settings/show has a permission but no route.
      assert_equal (granted - [ "ai_helper_project_settings/show" ]).sort, requests.keys.sort
      RedmineAiHelper::Llm.expects(:new).never

      # With the REST API disabled Redmine answers API requests with 403 instead.
      with_settings rest_api_enabled: "1" do
        assert_no_difference [
          "AiHelperConversation.count", "AiHelperMessage.count", "AiHelperHealthReport.count",
          "AiHelperSummaryCache.count", "AiHelperProjectSetting.count", "Issue.count"
        ] do
          requests.each do |name, (method, path, options)|
            # The API endpoint is called as an API client without a key.
            xhr = name != "ai_helper/api_create_health_report"
            process method, path, **(options || {}), xhr: xhr

            assert_equal 401, response.status, name
            assert_not_includes response.body, SECRET_REPORT, name
          end
        end
      end
      assert_equal SECRET_REPORT, @report.reload.health_report
    end

    should "redirect page and file requests to the sign-in page" do
      [ "/projects/ecookbook/ai_helper/dashboard",
        "/projects/ecookbook/ai_helper/health_reports/#{@report.id}.pdf" ].each do |path|
        get path

        assert_response :redirect
        assert_match %r{/login}, response.location
      end
    end
  end

  context "role settings screen" do
    setup { log_user("admin", "admin") }

    should "not offer view_ai_helper for the Anonymous role" do
      assert_permission_checkbox(Role.anonymous, "view_ai_helper", 0)
      assert_permission_checkbox(Role.anonymous, "view_issues", 1)
    end

    should "offer view_ai_helper for the Non member role and ordinary roles" do
      assert_permission_checkbox(Role.non_member, "view_ai_helper", 1)
      assert_permission_checkbox(Role.find(1), "view_ai_helper", 1)
    end
  end

  context "project pages" do
    setup { use_model_profile }

    should "render the AI Helper elements for a logged-in member with the permissions" do
      user = User.find_by(login: "rhill")
      create_member_with_exact_permissions(PAGE_PERMISSIONS, project: Project.find(1), user: user)
      log_user("rhill", "foo")

      PAGES.each do |path, selectors|
        get path

        assert_response :success, path
        (selectors + COMMON_ELEMENTS).each do |selector|
          assert_select selector, { minimum: 1 }, "#{selector} is missing on #{path}"
        end
      end
    end

    should "render no AI Helper element for the anonymous user" do
      grant_through_anonymous_group(PAGE_PERMISSIONS)

      PAGES.each do |path, selectors|
        get path

        assert_response :success, path
        assert_select "#content"
        (selectors + COMMON_ELEMENTS).each do |selector|
          assert_select selector, { count: 0 }, "#{selector} is shown on #{path}"
        end
      end
    end
  end
end
