require File.expand_path("../../test_helper", __FILE__)
require "redmine_ai_helper/llm"

class RedmineAiHelper::LlmTest < ActiveSupport::TestCase
  include RedmineAiHelper::TestSupport::ConnectionErrors
  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :issue_categories, :versions, :custom_fields, :custom_values, :groups_users, :members, :member_roles, :roles, :user_preferences, :wikis, :wiki_pages, :wiki_contents, :journals

  context "RedmineAiHelper::Llm" do
    setup do
      AiHelperConversation.delete_all
      @params = {
        access_token: "test_access_token",
        uri_base: "http://example.com",
        organization_id: "test_org_id"
      }
      @llm = RedmineAiHelper::Llm.new(@params)
      @conversation = AiHelperConversation.new(title: "test task")
      message = AiHelperMessage.new(content: "test task", role: "user")
      @conversation.messages << message
    end

    should "respond with assistant role on chat success" do
      message = AiHelperMessage.new(content: "hello", role: "user")
      @conversation.messages << message
      response = @llm.chat(@conversation, nil, { controller_name: "issues", action_name: "show", content_id: 1 })

      assert_equal "assistant", response.role
    end

    context "issue summary" do
      setup do
        @issue = Issue.find(1)
        @llm = RedmineAiHelper::Llm.new(@params)
      end

      should "deny access for non-visible issue" do
        @issue.stubs(:visible?).returns(false)
        summary = @llm.issue_summary(issue: @issue)

        assert_equal "Permission denied", summary
      end

      should "raise an error when the agent returns an empty summary" do
        RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:issue_summary).returns("")

        error = assert_raises(RuntimeError) do
          @llm.issue_summary(issue: @issue)
        end

        assert_equal I18n.t("ai_helper.error_empty_issue_summary"), error.message
      end
    end

    context "generate_issue_reply" do
      setup do
        @issue = Issue.find(1)
        @llm = RedmineAiHelper::Llm.new(@params)
      end

      should "deny access for non-visible issue" do
        @issue.stubs(:visible?).returns(false)
        reply = @llm.generate_issue_reply(issue: @issue, instructions: "test instructions")

        assert_equal "Permission denied", reply
      end

      should "generate reply for visible issue" do
        @issue.stubs(:visible?).returns(true)
        RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_issue_reply).returns("Generated reply")
        reply = @llm.generate_issue_reply(issue: @issue, instructions: "test instructions")

        assert_equal "Generated reply", reply
      end
    end

    context "generate_sub_issues" do
      setup do
        @issue = Issue.find(1)
        @llm = RedmineAiHelper::Llm.new(@params)
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(DummyIssueReadAgent.new)
      end

      should "deny access for non-visible issue" do
        @issue.stubs(:visible?).returns(false)
        sub_issues = @llm.generate_sub_issues(issue: @issue, instructions: "test instructions")

        assert_equal "Permission denied", sub_issues
      end

      should "generate sub issues for visible issue" do
        @issue.stubs(:visible?).returns(true)
        RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_sub_issues).returns([ Issue.new(subject: "Sub issue 1"), Issue.new(subject: "Sub issue 2") ])
        sub_issues = @llm.generate_sub_issues(issue: @issue, instructions: "test instructions")

        assert_equal 2, sub_issues.length
        assert_equal "Sub issue 1", sub_issues[0].subject
      end

      should "propagate the original exception when sub issue generation fails" do
        @issue.stubs(:visible?).returns(true)
        failing_agent = DummyIssueReadAgent.new
        failing_agent.stubs(:generate_sub_issues_draft).raises(RuntimeError.new("agent failure"))
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(failing_agent)

        error = assert_raises(RuntimeError) do
          @llm.generate_sub_issues(issue: @issue, instructions: "test instructions")
        end

        assert_instance_of RuntimeError, error
        assert_equal "agent failure", error.message
      end
    end

    context "wiki_summary" do
      setup do
        @wiki = Wiki.find(1)
        @wiki_page = @wiki.pages.first
        @llm = RedmineAiHelper::Llm.new(@params)
        RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:chat).returns("test answer")
      end

      should "generate summary for wiki page" do
        summary = @llm.wiki_summary(wiki_page: @wiki_page)

        assert_equal "test answer", summary
      end

      should "generate summary for visible wiki page" do
        @wiki_page.stubs(:visible?).returns(true)
        summary = @llm.wiki_summary(wiki_page: @wiki_page)

        assert_equal "test answer", summary
      end
    end

    context "find_similar_issues" do
      setup do
        @issue = Issue.find(1)
        @llm = RedmineAiHelper::Llm.new(@params)
      end

      should "deny access for non-visible issue" do
        @issue.stubs(:visible?).returns(false)
        result = @llm.find_similar_issues(issue: @issue)

        assert_equal [], result
      end

      should "return empty array when no similar issues found" do
        @issue.stubs(:visible?).returns(true)
        result = @llm.find_similar_issues(issue: @issue)

        assert_equal [], result
      end
    end

    context "find_similar_issues_by_content" do
      setup do
        @project = Project.find(1)
        @llm = RedmineAiHelper::Llm.new(@params)
      end

      should "call IssueReadAgent with correct parameters" do
        mock_agent = mock("IssueReadAgent")
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

        expected_results = [ { id: 2, subject: "Similar issue", similarity_score: 85.0 } ]
        mock_agent.expects(:find_similar_issues_by_content)
                  .with(subject: "Test subject", description: "Test description")
                  .returns(expected_results)

        result = @llm.find_similar_issues_by_content(
          subject: "Test subject",
          description: "Test description",
          project: @project
        )

        assert_equal expected_results, result
      end

      should "return similar issues when found" do
        mock_agent = mock("IssueReadAgent")
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

        expected_results = [
          { id: 2, subject: "Similar issue 1", similarity_score: 85.0 },
          { id: 3, subject: "Similar issue 2", similarity_score: 72.0 }
        ]
        mock_agent.stubs(:find_similar_issues_by_content).returns(expected_results)

        result = @llm.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          project: @project
        )

        assert_equal 2, result.length
        assert_in_delta(85.0, result.first[:similarity_score])
      end

      should "handle errors gracefully" do
        mock_agent = mock("IssueReadAgent")
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)
        mock_agent.stubs(:find_similar_issues_by_content)
                  .raises(StandardError.new("Vector search failed"))

        assert_raises(StandardError) do
          @llm.find_similar_issues_by_content(
            subject: "Test",
            description: "Test",
            project: @project
          )
        end
      end
    end

    context "error handling" do
      should "handle basic chat functionality" do
        message = AiHelperMessage.new(content: "test", role: "user")
        @conversation.messages << message

        result = @llm.chat(@conversation, nil, { controller_name: "issues", action_name: "show", content_id: 1 })

        assert_equal "assistant", result.role
        assert_not_nil result.content
      end
    end

    context "permission checks" do
      setup do
        @issue = Issue.find(1)
        @wiki_page = WikiPage.first
        @llm = RedmineAiHelper::Llm.new(@params)
      end

      should "check issue visibility for issue_summary" do
        @issue.expects(:visible?).returns(false)

        result = @llm.issue_summary(issue: @issue)

        assert_equal "Permission denied", result
      end

      should "check issue visibility for generate_issue_reply" do
        @issue.expects(:visible?).returns(false)

        result = @llm.generate_issue_reply(issue: @issue, instructions: "test")

        assert_equal "Permission denied", result
      end

      should "check issue visibility for generate_sub_issues" do
        @issue.expects(:visible?).returns(false)

        result = @llm.generate_sub_issues(issue: @issue, instructions: "test")

        assert_equal "Permission denied", result
      end

      should "generate wiki summary successfully" do
        RedmineAiHelper::Agents::WikiAgent.any_instance.stubs(:chat).returns("test answer")
        result = @llm.wiki_summary(wiki_page: @wiki_page)

        assert_equal "test answer", result
      end
    end
  end

  private

  def chat_answer_generator(message)
    { choices: [ { message: { content: message } } ] }
  end

  context "wiki summary" do
    setup do
      @wiki = wikis(:wikis_001)
      @wiki_page = wiki_pages(:wiki_pages_001)
      @llm = RedmineAiHelper::Llm.new(@params)

      # Create a mock wiki content
      @wiki_content = WikiContent.new(
        page: @wiki_page,
        text: "This is test wiki content for summarization testing.",
        author: User.find(1),
        version: 1
      )
      @wiki_page.stubs(:content).returns(@wiki_content)
    end

    should "generate wiki summary successfully" do
      # Mock the WikiAgent and its wiki_summary method
      mock_agent = mock("wiki_agent")
      mock_agent.stubs(:wiki_summary).returns("Test wiki summary content")
      RedmineAiHelper::Agents::WikiAgent.stubs(:new).returns(mock_agent)

      summary = @llm.wiki_summary(wiki_page: @wiki_page)

      assert_not_nil summary
      assert_equal "Test wiki summary content", summary
    end

    should "re-raise errors during wiki summary generation instead of returning the message" do
      RedmineAiHelper::Agents::WikiAgent.stubs(:new).raises(StandardError.new("Test error"))

      error = assert_raises(StandardError) { @llm.wiki_summary(wiki_page: @wiki_page) }

      assert_equal "Test error", error.message
    end

    should "not stream the error message of a failed wiki summary" do
      RedmineAiHelper::Agents::WikiAgent.stubs(:new).raises(ArgumentError.new("Missing prompt variables: wiki_data"))
      streamed = []

      assert_raises(ArgumentError) do
        @llm.wiki_summary(wiki_page: @wiki_page, stream_proc: proc { |c| streamed << c })
      end
      assert_empty streamed
    end

    should "re-raise errors during project health report generation" do
      RedmineAiHelper::Agents::ProjectAgent.any_instance.stubs(:project_health_report)
        .raises(ArgumentError.new("Missing prompt variables: project_name"))
      streamed = []

      error = assert_raises(ArgumentError) do
        @llm.project_health_report(project: Project.find(1), stream_proc: proc { |c| streamed << c })
      end
      assert_equal "Missing prompt variables: project_name", error.message
      assert_empty streamed
    end

    should "create langfuse trace for wiki summary" do
      # Mock langfuse wrapper
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock WikiAgent
      mock_agent = mock("wiki_agent")
      mock_agent.stubs(:wiki_summary).returns("Summary with langfuse")
      RedmineAiHelper::Agents::WikiAgent.stubs(:new).returns(mock_agent)

      summary = @llm.wiki_summary(wiki_page: @wiki_page)

      assert_equal "Summary with langfuse", summary
    end

    should "pass correct parameters to WikiAgent" do
      # Verify WikiAgent is created with correct project
      RedmineAiHelper::Agents::WikiAgent.expects(:new).with(
        project: @wiki_page.wiki.project,
        langfuse: anything
      ).returns(mock("agent").tap do |agent|
        agent.stubs(:wiki_summary).with(wiki_page: @wiki_page, stream_proc: nil).returns("Summary")
      end)

      @llm.wiki_summary(wiki_page: @wiki_page)
    end

    should "log summary result" do
      mock_agent = mock("wiki_agent")
      mock_agent.stubs(:wiki_summary).returns("Logged summary")
      RedmineAiHelper::Agents::WikiAgent.stubs(:new).returns(mock_agent)

      # Expect logging
      @llm.expects(:ai_helper_logger).returns(mock("logger").tap do |logger|
        logger.expects(:info).with("answer: Logged summary")
      end)

      @llm.wiki_summary(wiki_page: @wiki_page)
    end
  end

  context "find_similar_issues" do
    setup do
      @issue = Issue.find(1)
      @llm = RedmineAiHelper::Llm.new(@params)
    end

    should "find similar issues successfully" do
      # Mock langfuse wrapper
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock IssueReadAgent
      similar_issues_data = [
        { id: 2, subject: "Similar issue", similarity_score: 85.0 }
      ]
      mock_agent = mock("issue_read_agent")
      mock_agent.stubs(:find_similar_issues).with(issue: @issue, scope: "with_subprojects", project: @issue.project).returns(similar_issues_data)
      RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

      result = @llm.find_similar_issues(issue: @issue)

      assert_equal similar_issues_data, result
    end

    should "handle errors during similar issues search" do
      # Mock IssueReadAgent to raise an error
      RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).raises(StandardError.new("Vector search failed"))

      assert_raises(StandardError, "Vector search failed") do
        @llm.find_similar_issues(issue: @issue)
      end
    end

    should "create langfuse trace for similar issues search" do
      # Mock langfuse wrapper with expectations
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.expects(:create_span).with(name: "find_similar_issues", input: "issue_id: #{@issue.id}, scope: with_subprojects")
      mock_langfuse.expects(:finish_current_span).with(anything)
      mock_langfuse.expects(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).with(input: "find similar issues for #{@issue.id}").returns(mock_langfuse)

      # Mock IssueReadAgent
      similar_issues_data = []
      mock_agent = mock("issue_read_agent")
      mock_agent.stubs(:find_similar_issues).returns(similar_issues_data)
      RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

      result = @llm.find_similar_issues(issue: @issue)

      assert_equal similar_issues_data, result
    end

    should "pass correct parameters to IssueReadAgent" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Verify IssueReadAgent is created with correct project and langfuse
      RedmineAiHelper::Agents::IssueReadAgent.expects(:new).with(
        project: @issue.project,
        langfuse: mock_langfuse
      ).returns(mock("agent").tap do |agent|
        agent.stubs(:find_similar_issues).with(issue: @issue, scope: "with_subprojects", project: @issue.project).returns([])
      end)

      @llm.find_similar_issues(issue: @issue)
    end

    should "log errors and re-raise them" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock IssueReadAgent to raise an error
      mock_agent = mock("issue_read_agent")
      mock_agent.stubs(:find_similar_issues).raises(StandardError.new("Test error"))
      RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

      # Expect error logging
      @llm.expects(:ai_helper_logger).returns(mock("logger").tap do |logger|
        logger.expects(:error).with(regexp_matches(/error:/))
      end)

      assert_raises(StandardError, "Test error") do
        @llm.find_similar_issues(issue: @issue)
      end
    end
  end

  context "generate_text_completion" do
    setup do
      @project = Project.find(1)
      @issue = Issue.find(1)
      @llm = RedmineAiHelper::Llm.new(@params)
    end

    should "generate text completion successfully" do
      RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_text_completion).returns("This is a completion.")

      result = @llm.generate_text_completion(
        text: "Login page has error",
        context_type: "description",
        cursor_position: 18,
        project: @project,
        issue: @issue
      )

      assert_equal "This is a completion.", result
    end

    should "handle agent error gracefully" do
      RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_text_completion).raises(build_connection_error(:refused))

      result = @llm.generate_text_completion(
        text: "Login page has error",
        context_type: "description",
        cursor_position: 18,
        project: @project,
        issue: @issue
      )

      assert_equal "", result
    end

    should "not rescue a Faraday error that RubyLLM 2.2 never lets through" do
      RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_text_completion).raises(Faraday::ConnectionFailed, "raw")

      assert_raises(Faraday::ConnectionFailed) do
        @llm.generate_text_completion(
          text: "Login page has error",
          context_type: "description",
          cursor_position: 18,
          project: @project,
          issue: @issue
        )
      end
    end

    should "not swallow a programming error raised by the agent" do
      RedmineAiHelper::Agents::IssueReadAgent.any_instance.stubs(:generate_text_completion).raises(ArgumentError, "defect")

      assert_raises(ArgumentError) do
        @llm.generate_text_completion(
          text: "Login page has error",
          context_type: "description",
          cursor_position: 18,
          project: @project,
          issue: @issue
        )
      end
    end

    should "parse single suggestion correctly" do
      # This functionality has been moved to IssueReadAgent#parse_completion_response
      # Create an IssueReadAgent instance for testing
      agent = RedmineAiHelper::Agents::IssueReadAgent.new

      # Test with normal text
      result = agent.send(:parse_completion_response, "This is a suggestion.")

      assert_equal "This is a suggestion.", result

      # Test with markdown formatting
      result = agent.send(:parse_completion_response, "**Bold** and *italic* text.")

      assert_equal "Bold and italic text.", result

      # Test with too many sentences
      long_text = "First sentence. Second sentence. Third sentence. Fourth sentence."
      result = agent.send(:parse_completion_response, long_text)

      assert_equal "First sentence. Second sentence. Third sentence.", result

      # Test with empty/nil
      assert_equal "", agent.send(:parse_completion_response, "")
      assert_equal "", agent.send(:parse_completion_response, nil)
    end

    # Tests for refactored generate_text_completion method
    context "generate_text_completion (refactored)" do
      should "delegate to IssueReadAgent properly" do
        # Mock LangfuseWrapper
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

        # Mock IssueReadAgent
        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.expects(:generate_text_completion).with(
          text: "Test text",
          cursor_position: 4,
          context_type: "description",
          project: @project,
          issue: @issue,
          journal: nil
        ).returns("Completed text")

        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: "Test text",
          context_type: "description",
          cursor_position: 4,
          project: @project,
          issue: @issue
        )

        assert_equal "Completed text", result
      end

      should "handle agent errors gracefully" do
        # Mock LangfuseWrapper
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

        # Mock IssueReadAgent to raise an error
        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.expects(:generate_text_completion).raises(build_connection_error(:refused))

        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: "Test text",
          context_type: "description",
          cursor_position: 4,
          project: @project,
          issue: @issue
        )

        assert_equal "", result
      end

      should "pass correct options to IssueReadAgent" do
        # Mock LangfuseWrapper
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

        # Verify correct options are passed to IssueReadAgent
        expected_options = { langfuse: mock_langfuse, project: @project }

        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.expects(:generate_text_completion).returns("Result")

        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).with(expected_options).returns(mock_agent)

        @llm.generate_text_completion(
          text: "Test text",
          context_type: "note",
          project: @project,
          issue: @issue
        )
      end

      should "create proper Langfuse spans" do
        test_text = "Test input"
        test_output = "Test output"

        # Mock LangfuseWrapper to verify proper span handling
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.expects(:create_span).with(name: "text_completion", input: test_text)
        mock_langfuse.expects(:finish_current_span).with(output: test_output)
        mock_langfuse.expects(:flush)

        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.expects(:new).with(input: test_text).returns(mock_langfuse)

        # Mock IssueReadAgent
        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.stubs(:generate_text_completion).returns(test_output)
        RedmineAiHelper::Agents::IssueReadAgent.stubs(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: test_text,
          context_type: "description",
          project: @project
        )

        assert_equal test_output, result
      end
    end

    # Completion requests must run with a bounded timeout and no retries so a
    # slow backend cannot occupy an application worker for minutes (ADR-018).
    context "generate_text_completion request options" do
      setup do
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)
      end

      should "build the request options from the configured autocompletion timeout" do
        RedmineAiHelper::Util::ConfigFile.stubs(:autocompletion_settings).returns({ timeout: 12 })
        completion_provider = mock("completion_provider")
        RedmineAiHelper::LlmProvider.expects(:get_llm_provider)
          .with(request_options: { request_timeout: 12, max_retries: 0 })
          .returns(completion_provider)

        mock_agent = mock("IssueReadAgent")
        mock_agent.expects(:llm_provider=).with(completion_provider)
        mock_agent.expects(:generate_text_completion).returns("Completed")
        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: "Test text",
          context_type: "description",
          cursor_position: 4,
          project: @project
        )

        assert_equal "Completed", result
      end

      should "use the default timeout when the configuration does not set one" do
        # No stub on autocompletion_settings: the real validation has to be the
        # thing that produces the default, or this test proves nothing.
        File.stubs(:exist?).with(Rails.root.join("config/ai_helper/config.yml")).returns(false)
        completion_provider = mock("completion_provider")
        RedmineAiHelper::LlmProvider.expects(:get_llm_provider)
          .with(request_options: {
            request_timeout: RedmineAiHelper::Util::ConfigFile::AUTOCOMPLETION_DEFAULT_TIMEOUT,
            max_retries: 0
          })
          .returns(completion_provider)

        mock_agent = mock("IssueReadAgent")
        mock_agent.expects(:llm_provider=).with(completion_provider)
        mock_agent.expects(:generate_text_completion).returns("Completed")
        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        @llm.generate_text_completion(
          text: "Test text",
          context_type: "description",
          project: @project
        )
      end
    end
  end

  class DummyIssueReadAgent
    def generate_sub_issues_draft(args = {})
      return "Permission denied" unless args[:issue].visible?
      [
        Issue.new(subject: "Sub issue 1", tracker_id: 1, project_id: 1),
        Issue.new(subject: "Sub issue 2", tracker_id: 1, project_id: 1)
      ]
    end
  end

  context "compare_health_reports" do
    setup do
      @project = Project.find(1)
      @user = User.find(1)
      @llm = RedmineAiHelper::Llm.new(@params)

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
    end

    should "compare health reports successfully" do
      # Mock langfuse wrapper
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent
      comparison_result = "# Comparison Analysis\n\nThe project health has improved."
      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).with(
        old_report: @old_report,
        new_report: @new_report,
        stream_proc: nil
      ).returns(comparison_result)
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      result = @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project
      )

      assert_equal comparison_result, result
    end

    should "handle streaming comparison" do
      # Mock langfuse wrapper
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent with streaming
      comparison_result = "Streaming comparison result"
      streamed_content = []
      stream_proc = Proc.new { |content| streamed_content << content }

      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).with(
        old_report: @old_report,
        new_report: @new_report,
        stream_proc: stream_proc
      ).returns(comparison_result)
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      result = @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project,
        stream_proc: stream_proc
      )

      assert_equal comparison_result, result
    end

    should "create langfuse trace for comparison" do
      # Mock langfuse wrapper with expectations
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.expects(:create_span).with(
        name: "compare_health_reports",
        input: "compare_health_reports: #{@old_report.id} vs #{@new_report.id}"
      )
      mock_langfuse.expects(:finish_current_span).with(anything)
      mock_langfuse.expects(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent
      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).returns("Comparison result")
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project
      )
    end

    should "pass correct parameters to ProjectAgent" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Verify ProjectAgent is created with correct options
      # Use hash argument format (not keyword arguments) to match the actual implementation
      mock_agent = mock("agent")
      mock_agent.stubs(:health_report_comparison).returns("Result")
      RedmineAiHelper::Agents::ProjectAgent.expects(:new).with({
        langfuse: mock_langfuse,
        project_id: @project.id
      }).returns(mock_agent)

      @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project
      )
    end

    should "handle errors during comparison" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent to raise an error
      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).raises(StandardError.new("Comparison failed"))
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      result = @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project
      )

      assert_match(/Error comparing health reports/, result)
    end

    should "call stream_proc with error message on failure" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent to raise an error
      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).raises(StandardError.new("Test error"))
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      # Capture stream_proc calls
      streamed_content = []
      stream_proc = Proc.new { |content| streamed_content << content }

      result = @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project,
        stream_proc: stream_proc
      )

      assert_match(/Error comparing health reports/, result)
      assert_equal 1, streamed_content.length
      assert_match(/Error comparing health reports/, streamed_content.first)
    end

    should "log errors when comparison fails" do
      # Mock langfuse
      mock_langfuse = mock("langfuse_wrapper")
      mock_langfuse.stubs(:create_span)
      mock_langfuse.stubs(:finish_current_span)
      mock_langfuse.stubs(:flush)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

      # Mock ProjectAgent to raise an error
      mock_agent = mock("project_agent")
      mock_agent.stubs(:health_report_comparison).raises(StandardError.new("Test error"))
      RedmineAiHelper::Agents::ProjectAgent.stubs(:new).returns(mock_agent)

      # Expect error logging
      @llm.expects(:ai_helper_logger).returns(mock("logger").tap do |logger|
        logger.expects(:error).with(regexp_matches(/Health report comparison error:/))
      end).at_least_once

      @llm.compare_health_reports(
        old_report: @old_report,
        new_report: @new_report,
        project: @project
      )
    end
  end

  context "custom command expansion" do
    setup do
      AiHelperConversation.delete_all
      @params = {
        access_token: "test_access_token",
        uri_base: "http://example.com",
        organization_id: "test_org_id"
      }
      @llm = RedmineAiHelper::Llm.new(@params)

      @project = Project.find(1)
      @user = User.find(2)
      User.stubs(:current).returns(@user)

      @conversation = AiHelperConversation.create!(title: "test task", user: @user)
      @conversation.messages.create!(content: "test task", role: "user")

      # Create a custom command
      @custom_command = AiHelperCustomCommand.create!(
        name: "summarize",
        prompt: "Please summarize: {input}",
        command_type: :global,
        user: @user
      )
    end

    should "expand custom command before calling LeaderAgent" do
      message = AiHelperMessage.new(content: "/summarize issue #123", role: "user")
      @conversation.messages << message

      # Verify CustomCommandExpander#expand is called
      expander_mock = mock("expander")
      expander_mock.expects(:expand).with("/summarize issue #123").returns({
        expanded: true,
        message: "Please summarize: issue #123",
        command: @custom_command
      })
      RedmineAiHelper::CustomCommandExpander.expects(:new).with(
        user: @user,
        project: nil
      ).returns(expander_mock)

      # Verify LeaderAgent receives the expanded message
      leader_agent_mock = mock("leader_agent")
      leader_agent_mock.stubs(:citations).returns([])
      leader_agent_mock.expects(:perform_user_request).with(
        includes({ role: "user", content: "Please summarize: issue #123" }),
        anything,
        anything
      ).returns("test answer")
      RedmineAiHelper::Agents::LeaderAgent.expects(:new).returns(leader_agent_mock)

      result = @llm.chat(@conversation, nil, { controller_name: "issues", action_name: "show", content_id: 1 })

      assert_equal "assistant", result.role
    end

    should "not expand when message is not a command" do
      message = AiHelperMessage.new(content: "regular message", role: "user")
      @conversation.messages << message

      # Verify CustomCommandExpander#expand is called
      expander_mock = mock("expander")
      expander_mock.expects(:expand).with("regular message").returns({
        expanded: false,
        message: "regular message"
      })
      RedmineAiHelper::CustomCommandExpander.expects(:new).returns(expander_mock)

      # Verify LeaderAgent receives the original message
      leader_agent_mock = mock("leader_agent")
      leader_agent_mock.stubs(:citations).returns([])
      leader_agent_mock.expects(:perform_user_request).with(
        includes({ role: "user", content: "regular message" }),
        anything,
        anything
      ).returns("test answer")
      RedmineAiHelper::Agents::LeaderAgent.expects(:new).returns(leader_agent_mock)

      result = @llm.chat(@conversation, nil, { controller_name: "issues", action_name: "show", content_id: 1 })

      assert_equal "assistant", result.role
    end

    should "expand command with project context" do
      message = AiHelperMessage.new(content: "/review code changes", role: "user")
      @conversation.messages << message

      # Verify CustomCommandExpander is created with project context
      expander_mock = mock("expander")
      expander_mock.expects(:expand).returns({
        expanded: true,
        message: "Review the code changes in Project 1",
        command: @custom_command
      })
      RedmineAiHelper::CustomCommandExpander.expects(:new).with(
        user: @user,
        project: @project
      ).returns(expander_mock)

      leader_agent_mock = mock("leader_agent")

      leader_agent_mock.stubs(:citations).returns([])
      leader_agent_mock.stubs(:perform_user_request).returns("test answer")
      RedmineAiHelper::Agents::LeaderAgent.stubs(:new).returns(leader_agent_mock)

      result = @llm.chat(@conversation, nil, {
        controller_name: "issues",
        action_name: "show",
        content_id: 1,
        project: @project
      })

      assert_equal "assistant", result.role
    end

    should "log custom command expansion" do
      message = AiHelperMessage.new(content: "/summarize issue #123", role: "user")
      @conversation.messages << message

      expander_mock = mock("expander")
      expander_mock.stubs(:expand).returns({
        expanded: true,
        message: "Please summarize: issue #123",
        command: @custom_command
      })
      RedmineAiHelper::CustomCommandExpander.stubs(:new).returns(expander_mock)

      leader_agent_mock = mock("leader_agent")

      leader_agent_mock.stubs(:citations).returns([])
      leader_agent_mock.stubs(:perform_user_request).returns("test answer")
      RedmineAiHelper::Agents::LeaderAgent.stubs(:new).returns(leader_agent_mock)

      # Verify logging is called
      @llm.expects(:ai_helper_logger).returns(mock("logger").tap do |logger|
        logger.stubs(:debug)
        logger.stubs(:info)
        logger.expects(:info).with("Custom command expanded: summarize")
      end).at_least_once

      @llm.chat(@conversation, nil, { controller_name: "issues", action_name: "show", content_id: 1 })
    end
  end

  # Select a model profile of the given type as the main profile.
  def use_profile(llm_type, enabled)
    profile = AiHelperModelProfile.create!(
      name: "p-#{llm_type}", llm_type: llm_type, llm_model: "gpt-4o", access_key: "k",
      base_uri: ("http://localhost:11434/v1" if llm_type == "OpenAICompatible")
    )
    AiHelperSetting.find_or_create.update!(model_profile_id: profile.id, web_search_enabled: enabled)
  end

  # The tools section of the request body RubyLLM would build from a captured Provider#complete call.
  def rendered_request(request)
    provider = RedmineAiHelper::LlmProvider.get_llm_provider
    chat = provider.context.chat(model: provider.model_name)
    payload = chat.provider.render(
      request[:messages], **request[:kwargs].slice(:tools, :temperature, :model, :provider_tools, :schema, :caching)
    )
    JSON.generate(payload[:tools] || [])
  end

  context "web search end to end" do
    setup do
      AiHelperConversation.delete_all
      @llm = RedmineAiHelper::Llm.new({})
      @conversation = AiHelperConversation.new(title: "t", user: User.find(1))
      @conversation.messages << AiHelperMessage.new(content: "What is the latest Redmine release?", role: "user")
      @step = {
        "agent" => "web_search_agent", "step" => "Look up the latest Redmine release",
        "description_for_human" => "Searching...", "use_think_model" => false, "requires_write" => false
      }
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:generate_goal).returns({ "goal" => "GOAL-TEXT", "generate_steps_required" => true })
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:generate_steps).returns({ "steps" => [ @step ] })
      @requests = []
      requests = @requests
      RubyLLM::Provider.any_instance.stubs(:complete).with do |messages, **kwargs|
        requests << { messages: messages, kwargs: kwargs }
        true
      end.returns(RubyLLM::Message.new(
        role: :assistant, content: "answer",
        citations: [ { url: "https://example.com/a", title: "A" } ]
      ))
    end

    should "send a web search tool only on the web search agent request and store the citations" do
      use_profile("OpenAI", true)

      message = @llm.chat(@conversation, nil, {})

      web_requests = @requests.select { |r| r[:kwargs][:provider_tools].present? }
      assert_equal 1, web_requests.size
      assert_match(/web_search/, rendered_request(web_requests.first))
      other = @requests - web_requests
      assert_not_empty other
      other.each { |r| assert_no_match(/web_search/, rendered_request(r)) }
      assert_equal [ RedmineAiHelper::WebCitation.new(url: "https://example.com/a", title: "A") ], message.web_citations
    end

    should "send only the system prompt and the task on the web search request (FR-003c)" do
      use_profile("OpenAI", true)

      @llm.chat(@conversation, nil, {})

      web_request = @requests.find { |r| r[:kwargs][:provider_tools].present? }
      assert_equal [ :system, :user ], web_request[:messages].map(&:role)
      user_text = web_request[:messages].last.content.to_s
      assert_match "Look up the latest Redmine release", user_text
      assert_no_match(/What is the latest Redmine release\?/, user_text)
      assert_no_match(/GOAL-TEXT/, user_text)
    end

    should "use web search in read-only mode (FR-008)" do
      use_profile("OpenAI", true)
      AiHelperSetting.find_or_create.update!(read_only_mode: true)

      message = @llm.chat(@conversation, nil, {})

      assert_equal(1, @requests.count { |r| r[:kwargs][:provider_tools].present? })
      assert_equal [ RedmineAiHelper::WebCitation.new(url: "https://example.com/a", title: "A") ], message.web_citations
    end

    should "stream progress and still store the citations" do
      use_profile("OpenAI", true)
      chunks = []

      message = @llm.chat(@conversation, ->(chunk) { chunks << chunk }, {})

      assert_not_empty chunks
      assert_equal [ RedmineAiHelper::WebCitation.new(url: "https://example.com/a", title: "A") ], message.web_citations
    end

    should "send no web search tool at all when web search is disabled" do
      use_profile("OpenAI", false)
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:generate_steps).returns({ "steps" => [] })

      message = @llm.chat(@conversation, nil, {})

      assert_not_empty @requests
      @requests.each do |r|
        assert_empty Array(r[:kwargs][:provider_tools])
        assert_no_match(/web_search/, rendered_request(r))
      end
      assert_equal [], message.web_citations
    end

    should "send no web search tool on a profile without support even when enabled" do
      use_profile("OpenAICompatible", true)
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:generate_steps).returns({ "steps" => [] })

      @llm.chat(@conversation, nil, {})

      assert_not_empty @requests
      @requests.each { |r| assert_empty Array(r[:kwargs][:provider_tools]) }
    end

    [ [ "OpenAI", false, "disabled" ], [ "OpenAICompatible", true, "enabled on a profile without support" ] ].each do |llm_type, enabled, label|
      should "refuse a web_search_agent step and send no request when web search is #{label}" do
        use_profile(llm_type, enabled)

        message = @llm.chat(@conversation, nil, {})

        assert_equal "Agent is disabled: web_search_agent", message.content
        @requests.each { |r| assert_empty Array(r[:kwargs][:provider_tools]) }
        assert_equal [], message.web_citations
      end
    end

    should "keep the completed answer and citations when Langfuse rejects the upload" do
      use_profile("OpenAI", true)
      RedmineAiHelper::LangfuseUtil::LangfuseWrapper.any_instance.stubs(:enabled?).returns(true)
      Langfuse.expects(:flush).raises(RuntimeError, "API error: 410 Gone")

      message = @llm.chat(@conversation, nil, {})

      assert_equal "answer", message.content
      assert_equal [ RedmineAiHelper::WebCitation.new(url: "https://example.com/a", title: "A") ], message.web_citations
    end

    should "not set citations when the request fails" do
      use_profile("OpenAI", true)
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:perform_user_request).raises(RuntimeError, "boom")

      message = @llm.chat(@conversation, nil, {})

      assert_equal "boom", message.content
      assert_equal [], message.web_citations
    end
  end
    # Tests for the journal pass-through (085 US2)
    context "generate_text_completion with a journal being edited" do
      setup do
        @llm = RedmineAiHelper::Llm.new({})
        @project = Project.find(1)
        @issue = Issue.find(1)
        @journal = Journal.find(1)
      end

      should "pass the journal to the agent" do
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.expects(:generate_text_completion).with(
          text: "Test text",
          cursor_position: nil,
          context_type: "note",
          project: @project,
          issue: @issue,
          journal: @journal
        ).returns("Completed text")

        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: "Test text",
          context_type: "note",
          project: @project,
          issue: @issue,
          journal: @journal
        )

        assert_equal "Completed text", result
      end

      should "default journal to nil for a new comment" do
        mock_langfuse = mock("LangfuseWrapper")
        mock_langfuse.stubs(:create_span)
        mock_langfuse.stubs(:finish_current_span)
        mock_langfuse.stubs(:flush)
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.stubs(:new).returns(mock_langfuse)

        mock_agent = mock("IssueReadAgent")
        mock_agent.stubs(:llm_provider=)
        mock_agent.expects(:generate_text_completion).with(
          text: "Test text",
          cursor_position: nil,
          context_type: "note",
          project: @project,
          issue: @issue,
          journal: nil
        ).returns("Completed text")

        RedmineAiHelper::Agents::IssueReadAgent.expects(:new).returns(mock_agent)

        result = @llm.generate_text_completion(
          text: "Test text",
          context_type: "note",
          project: @project,
          issue: @issue
        )

        assert_equal "Completed text", result
      end
    end
end
