# frozen_string_literal: true

require File.expand_path("../../test_helper", __FILE__)

# A failed Langfuse send must not change what an Llm entry method gives back
# (specs/103, FR-001). The wrapper and the Langfuse client are real; the send
# fails at Net::HTTP#request and only the agent method is stubbed.
class LlmLangfuseFailureTest < ActiveSupport::TestCase
  include RedmineAiHelper::TestSupport::LangfuseSendFailures

  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :wikis, :wiki_pages, :wiki_contents

  IssueReadAgent = RedmineAiHelper::Agents::IssueReadAgent
  WikiAgent = RedmineAiHelper::Agents::WikiAgent
  ProjectAgent = RedmineAiHelper::Agents::ProjectAgent
  DocumentationAgent = RedmineAiHelper::Agents::DocumentationAgent
  Report = Struct.new(:id)

  # One failure of each kind FR-002 names, as enable_langfuse keywords.
  FAILURES = {
    "410" => { response: :gone },
    "a response that is not JSON" => { response: "<html>" },
    "a read timeout" => { response: Net::ReadTimeout },
    "an invalid endpoint" => { response: :success, endpoint: "http://exa mple.com" }
  }.freeze

  # batch_size 1 fails while the processing runs (at the trace creation), 100
  # only at the final flush.
  FAILURE_POINTS = { "during the processing" => 1, "at the final flush" => 100 }.freeze

  # Every entry method but #chat: the agent method it calls, what that returns,
  # whether it streams, and how to call it.
  ENTRY_METHODS = {
    issue_summary: [ IssueReadAgent, :issue_summary, "summary", true,
                     ->(t, stream) { t.llm.issue_summary(issue: Issue.find(1), stream_proc: stream) } ],
    wiki_summary: [ WikiAgent, :wiki_summary, "summary", true,
                    ->(t, stream) { t.llm.wiki_summary(wiki_page: WikiPage.find(1), stream_proc: stream) } ],
    generate_issue_reply: [ IssueReadAgent, :generate_issue_reply, "reply", true,
                            ->(t, stream) { t.llm.generate_issue_reply(issue: Issue.find(1), instructions: "i", stream_proc: stream) } ],
    generate_sub_issues: [ IssueReadAgent, :generate_sub_issues_draft, [ "draft" ], false,
                           ->(t, _) { t.llm.generate_sub_issues(issue: Issue.find(1), instructions: "i") } ],
    find_similar_issues: [ IssueReadAgent, :find_similar_issues, [ { id: 2 } ], false,
                           ->(t, _) { t.llm.find_similar_issues(issue: Issue.find(1)) } ],
    find_similar_issues_by_content: [ IssueReadAgent, :find_similar_issues_by_content, [ { id: 2 } ], false,
                                      ->(t, _) { t.llm.find_similar_issues_by_content(subject: "s", description: "d", project: Project.find(1)) } ],
    project_health_report: [ ProjectAgent, :project_health_report, "report", true,
                             ->(t, stream) { t.llm.project_health_report(project: Project.find(1), stream_proc: stream) } ],
    compare_health_reports: [ ProjectAgent, :health_report_comparison, "comparison", true,
                              ->(t, stream) { t.llm.compare_health_reports(old_report: Report.new(1), new_report: Report.new(2), project: Project.find(1), stream_proc: stream) } ],
    generate_wiki_completion: [ WikiAgent, :generate_wiki_completion, "completion", false,
                                ->(t, _) { t.llm.generate_wiki_completion(text: "text", project: Project.find(1)) } ],
    generate_text_completion: [ IssueReadAgent, :generate_text_completion, "completion", false,
                                ->(t, _) { t.llm.generate_text_completion(text: "text", context_type: "description", project: Project.find(1)) } ],
    check_typos: [ DocumentationAgent, :check_typos, [ { "original" => "teh", "corrected" => "the" } ], false,
                   ->(t, _) { t.llm.check_typos(text: "teh", project: Project.find(1)) } ],
    suggest_assignees_by_instructions: [ IssueReadAgent, :suggest_assignees_by_instructions, { "suggestions" => [ { "user_id" => 2 } ] }, false,
                                         ->(t, _) { t.llm.suggest_assignees_by_instructions(project: Project.find(1), assignable_users: [], instructions: "i", subject: "s", description: "d") } ],
    stuff_todo: [ IssueReadAgent, :suggest_stuff_todo, "todo", true,
                  ->(t, stream) { t.llm.stuff_todo(project: Project.find(1), stream_proc: stream) } ]
  }.freeze

  attr_reader :llm

  setup do
    @llm = RedmineAiHelper::Llm.new
    @project = Project.find(1)
    @log = enable_langfuse(response: :success)
  end

  teardown do
    restore_langfuse
  end

  context "#chat" do
    setup do
      @conversation = AiHelperConversation.new(title: "t", user: User.find(1))
      @conversation.messages << AiHelperMessage.new(role: "user", content: "question")
      @citations = [ RedmineAiHelper::WebCitation.new(url: "https://example.com/a", title: "A") ]
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:perform_user_request).returns("the answer")
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:citations).returns(@citations)
    end

    should "keep the answer and the citations when sending succeeds" do
      assert_chat_answer
      assert_empty @log.errors
    end

    # batch_size 1 fails the trace creation, 2 the span creation, 100 the flush.
    { "410" => :gone, "a connect timeout" => Net::OpenTimeout }.each do |label, response|
      { 1 => "trace_create", 2 => "span_create", 100 => "flush" }.each do |batch_size, operation|
        should "keep the answer and the citations with #{label} at #{operation}" do
          @log = enable_langfuse(response: response, batch_size: batch_size)

          assert_chat_answer

          assert_equal 1, langfuse_requests.size
          assert_equal 1, @log.errors.size
          assert_includes @log.errors.first, "Langfuse #{operation} failed"
        end
      end
    end
  end

  ENTRY_METHODS.each do |name, (agent, agent_method, value, streams, call)|
    context "##{name}" do
      setup do
        stubbed = agent.any_instance.stubs(agent_method)
        stubbed = stubbed.with { |**options| options.fetch(:stream_proc).call("chunk") || true } if streams
        stubbed.returns(value)
      end

      FAILURES.each do |label, failure|
        FAILURE_POINTS.each do |point, batch_size|
          should "give the same result with #{label} #{point}" do
            expected = run_entry_method(call)
            assert_equal [ value, streams ? [ "chunk" ] : [] ], expected
            assert_empty @log.errors

            @log = enable_langfuse(batch_size: batch_size, **failure)

            assert_equal expected, run_entry_method(call)
            assert_equal 1, @log.errors.size
          end
        end
      end
    end
  end

  context "errors other than a send failure" do
    setup do
      @conversation = AiHelperConversation.new(title: "t", user: User.find(1))
      @conversation.messages << AiHelperMessage.new(role: "user", content: "question")
    end

    should "become the chat answer when the agent raises and sending succeeds" do
      stub_failing_leader_agent

      assert_equal "LLM unavailable", @llm.chat(@conversation, proc { }).content
      assert_empty @log.errors
    end

    should "stay the chat answer when the sending fails too" do
      stub_failing_leader_agent
      @log = enable_langfuse(response: :gone)

      assert_equal "LLM unavailable", @llm.chat(@conversation, proc { }).content
      assert_equal 1, @log.errors.size
    end

    should "propagate an ArgumentError of the send from #issue_summary" do
      @log = enable_langfuse(response: ArgumentError.new("broken send"))

      error = assert_raise(ArgumentError) { @llm.issue_summary(issue: Issue.find(1)) }

      assert_equal "broken send", error.message
      assert_empty @log.errors
    end

    should "show an ArgumentError of the send as the chat answer" do
      @log = enable_langfuse(response: ArgumentError.new("broken send"))

      assert_equal "broken send", @llm.chat(@conversation, proc { }).content
      assert_empty @log.errors
    end

    should "not rescue an endpoint without a scheme" do
      @log = enable_langfuse(response: :success, endpoint: "localhost:3000")

      error = assert_raise(ArgumentError) { @llm.issue_summary(issue: Issue.find(1)) }

      assert_equal "no HTTP request path given", error.message
      assert_empty @log.errors
    end
  end

  private

  def stub_failing_leader_agent
    RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:perform_user_request)
        .raises(StandardError, "LLM unavailable")
  end

  # @return [Array] the return value of the entry method and the streamed chunks
  def run_entry_method(call)
    chunks = []
    [ call.call(self, ->(chunk) { chunks << chunk }), chunks ]
  end

  def assert_chat_answer
    message = @llm.chat(@conversation, proc { })

    assert_equal "the answer", message.content
    assert_equal @citations, message.web_citations
  end
end
