require File.expand_path("../../test_helper", __FILE__)

class AiHelperControllerWikiTest < Redmine::ControllerTest
  include RedmineAiHelper::TestSupport::ConnectionErrors
  include RedmineAiHelper::TestSupport::LangfuseSendFailures
  fixtures :projects, :users, :roles, :members, :member_roles, :wikis, :wiki_pages, :wiki_contents

  setup do
    @controller = AiHelperController.new
    @request = ActionController::TestRequest.create(@controller.class)
    @response = ActionDispatch::TestResponse.create

    @project = projects(:projects_001)
    @project.enable_module!(:ai_helper)
    @wiki_page = wiki_pages(:wiki_pages_001)

    @user = users(:users_002)
    @request.session[:user_id] = @user.id
    User.current = @user

    # Ensure user has necessary permissions
    role = @user.roles.first
    unless role.permissions.include?(:view_ai_helper)
      role.permissions << :view_ai_helper
      role.save!
    end
    unless role.permissions.include?(:edit_wiki_pages)
      role.permissions << :edit_wiki_pages
      role.save!
    end
  end

  test "suggest_wiki_completion should return success with valid data" do
    RedmineAiHelper::Llm.any_instance.stubs(:generate_wiki_completion).returns("completion text")

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({
           text: "This project documentation",
           cursor_position: 26
         })

    assert_response :success
    json = JSON.parse(response.body)

    assert_kind_of String, json["suggestion"]
  end

  test "suggest_wiki_completion should require JSON content type" do
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: "text=test"

    assert_response :unsupported_media_type
  end

  test "suggest_wiki_completion should validate JSON format" do
    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier }
    @request.env["RAW_POST_DATA"] = "invalid json"

    assert_response :bad_request
  end

  test "suggest_wiki_completion should require text parameter" do
    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({})

    assert_response :bad_request
  end

  test "suggest_wiki_completion should validate text length" do
    long_text = "x" * 10001
    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: long_text })

    assert_response :bad_request
  end

  test "suggest_wiki_completion should validate cursor position" do
    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({
           text: "test",
           cursor_position: 10
         })

    assert_response :bad_request
  end

  # AI Helper module enablement is handled outside the controller
  # test "suggest_wiki_completion should require ai_helper module enabled" do
  #   @project.disable_module!(:ai_helper)
  #
  #   @request.headers["Content-Type"] = "application/json"
  #   post :suggest_wiki_completion,
  #        params: { project_id: @project.identifier },
  #        body: JSON.generate({ text: "test" })
  #
  #   assert_response :forbidden
  # end

  test "suggest_wiki_completion should require view_ai_helper permission" do
    Role.find(1).remove_permission!(:view_ai_helper)

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: "test" })

    assert_response :forbidden
  end

  test "suggest_wiki_completion with page_name should find wiki page" do
    RedmineAiHelper::Llm.any_instance.stubs(:generate_wiki_completion).returns("page completion")

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: {
           id: @project.identifier,
           page_name: @wiki_page.title
         },
         body: JSON.generate({
           text: "Page content",
           cursor_position: 12
         })

    assert_response :success
    json = JSON.parse(response.body)

    assert_kind_of String, json["suggestion"]
  end

  test "suggest_wiki_completion should return an empty suggestion when the LLM request times out" do
    RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:chat)
      .raises(build_connection_error(:read_timeout))

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({
           text: "Timeout test",
           cursor_position: 12
         })

    assert_response :success
    json_response = JSON.parse(response.body)

    assert_equal "", json_response["suggestion"]
  end

  test "suggest_wiki_completion should return an empty suggestion when only the HTTP adapter times out" do
    # Stub only the transport so RubyLLM's ErrorMiddleware wraps the Faraday error.
    Faraday::Adapter::NetHttp.any_instance.expects(:call).at_least_once.raises(Faraday::TimeoutError.new("Net::ReadTimeout"))
    RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:ai_helper_logger).returns(logger = mock("ai_helper_logger"))
    logger.stubs(:debug)
    logger.stubs(:info)
    logger.expects(:warn).at_least_once
    logger.expects(:error).never

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: "Timeout test", cursor_position: 12 })

    assert_response :success
    assert_equal "", JSON.parse(response.body)["suggestion"]
  end

  test "suggest_wiki_completion should return an empty suggestion when only the HTTP adapter fails to connect in time" do
    Faraday::Adapter::NetHttp.any_instance.expects(:call).at_least_once
      .raises(Faraday::ConnectionFailed.new(Net::OpenTimeout.new("execution expired")))

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: "Timeout test", cursor_position: 12 })

    assert_response :success
    assert_equal "", JSON.parse(response.body)["suggestion"]
  end

  test "suggest_wiki_completion should surface a Faraday error that RubyLLM does not wrap" do
    # ErrorMiddleware wraps only ConnectionFailed, TimeoutError and SSLError (ADR-074).
    Faraday::Adapter::NetHttp.any_instance.expects(:call).at_least_once.raises(Faraday::ParsingError.new("unexpected token"))

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: "Parse test", cursor_position: 10 })

    assert_response :internal_server_error
  end

  test "suggest_wiki_completion should handle LLM errors gracefully" do
    RedmineAiHelper::Llm.any_instance.stubs(:generate_wiki_completion).raises(StandardError.new("Test error"))

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({
           text: "Error test",
           cursor_position: 10
         })

    assert_response :internal_server_error
  end

  test "suggest_wiki_completion should handle section edit correctly" do
    # Mock LLM to capture the parameters passed to it
    captured_params = nil
    RedmineAiHelper::Llm.any_instance.expects(:generate_wiki_completion).with do |params|
      captured_params = params
      true
    end.returns("section completion")

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: {
           id: @project.identifier,
           page_name: @wiki_page.title
         },
         body: JSON.generate({
           text: "Section content",
           cursor_position: 15,
           is_section_edit: true
         })

    assert_response :success
    json = JSON.parse(response.body)

    assert_kind_of String, json["suggestion"]

    # Verify that is_section_edit was passed correctly to the LLM
    assert_not_nil captured_params
    assert_equal true, captured_params[:is_section_edit]
  end

  test "suggest_wiki_completion should handle full page edit correctly" do
    # Mock LLM to capture the parameters passed to it
    captured_params = nil
    RedmineAiHelper::Llm.any_instance.stubs(:generate_wiki_completion).with do |**kwargs|
      captured_params = kwargs
      true
    end.returns("full page completion")

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: {
           id: @project.identifier,
           page_name: @wiki_page.title
         },
         body: JSON.generate({
           text: "Full page content",
           cursor_position: 17,
           is_section_edit: false
         })

    assert_response :success
    json = JSON.parse(response.body)

    assert_kind_of String, json["suggestion"]

    # Verify that is_section_edit was passed correctly to the LLM
    assert_not_nil captured_params
    assert_equal false, captured_params[:is_section_edit]
  end

  test "generate_wiki_summary should cache the summary when the Langfuse send fails" do
    log = enable_langfuse(response: :gone, batch_size: 100)
    RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:wiki_summary).returns("Summary despite Langfuse")

    post :generate_wiki_summary, params: { id: @wiki_page.id }

    assert_response :success
    assert_equal "Summary despite Langfuse", AiHelperSummaryCache.wiki_cache(wiki_page_id: @wiki_page.id)&.content
    assert_equal 1, log.errors.size
  ensure
    restore_langfuse
  end

  test "suggest_wiki_completion should return the suggestion when the Langfuse send fails" do
    log = enable_langfuse(response: :gone, batch_size: 100)
    RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:generate_wiki_completion).returns("Completion despite Langfuse")

    @request.headers["Content-Type"] = "application/json"
    post :suggest_wiki_completion,
         params: { id: @project.identifier },
         body: JSON.generate({ text: "This project documentation", cursor_position: 26 })

    assert_response :success
    assert_equal "Completion despite Langfuse", response.parsed_body["suggestion"]
    assert_equal 1, log.errors.size
  ensure
    restore_langfuse
  end
end
