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

  # Where the send fails, as the batch_size that triggers it, and the operation
  # named in the log line. Every entry method creates the trace and a span
  # before it calls the agent and flushes at the end.
  FAILURE_POINTS = {
    "at the trace creation" => [ 1, "trace_create" ],
    "at the span creation" => [ 2, "span_create" ],
    "at the final flush" => [ 100, "flush" ]
  }.freeze

  # An Llm entry method other than #chat: the agent method it calls, what that
  # returns, whether it streams, and how to call it. +call+ runs in the test
  # instance with the stream proc as its argument.
  EntryMethod = Struct.new(:agent, :agent_method, :value, :streams, :call, keyword_init: true)

  ENTRY_METHODS = {
    issue_summary: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :issue_summary, value: "summary", streams: true,
      call: ->(stream) { @llm.issue_summary(issue: Issue.find(1), stream_proc: stream) }
    ),
    wiki_summary: EntryMethod.new(
      agent: WikiAgent, agent_method: :wiki_summary, value: "summary", streams: true,
      call: ->(stream) { @llm.wiki_summary(wiki_page: WikiPage.find(1), stream_proc: stream) }
    ),
    generate_issue_reply: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :generate_issue_reply, value: "reply", streams: true,
      call: ->(stream) { @llm.generate_issue_reply(issue: Issue.find(1), instructions: "i", stream_proc: stream) }
    ),
    generate_sub_issues: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :generate_sub_issues_draft, value: [ "draft" ], streams: false,
      call: ->(_stream) { @llm.generate_sub_issues(issue: Issue.find(1), instructions: "i") }
    ),
    find_similar_issues: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :find_similar_issues, value: [ { id: 2 } ], streams: false,
      call: ->(_stream) { @llm.find_similar_issues(issue: Issue.find(1)) }
    ),
    find_similar_issues_by_content: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :find_similar_issues_by_content, value: [ { id: 2 } ], streams: false,
      call: ->(_stream) { @llm.find_similar_issues_by_content(subject: "s", description: "d", project: Project.find(1)) }
    ),
    project_health_report: EntryMethod.new(
      agent: ProjectAgent, agent_method: :project_health_report, value: "report", streams: true,
      call: ->(stream) { @llm.project_health_report(project: Project.find(1), stream_proc: stream) }
    ),
    compare_health_reports: EntryMethod.new(
      agent: ProjectAgent, agent_method: :health_report_comparison, value: "comparison", streams: true,
      call: ->(stream) { @llm.compare_health_reports(old_report: Report.new(1), new_report: Report.new(2), project: Project.find(1), stream_proc: stream) }
    ),
    generate_wiki_completion: EntryMethod.new(
      agent: WikiAgent, agent_method: :generate_wiki_completion, value: "completion", streams: false,
      call: ->(_stream) { @llm.generate_wiki_completion(text: "text", project: Project.find(1)) }
    ),
    generate_text_completion: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :generate_text_completion, value: "completion", streams: false,
      call: ->(_stream) { @llm.generate_text_completion(text: "text", context_type: "description", project: Project.find(1)) }
    ),
    check_typos: EntryMethod.new(
      agent: DocumentationAgent, agent_method: :check_typos, value: [ { "original" => "teh", "corrected" => "the" } ], streams: false,
      call: ->(_stream) { @llm.check_typos(text: "teh", project: Project.find(1)) }
    ),
    suggest_assignees_by_instructions: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :suggest_assignees_by_instructions, value: { "suggestions" => [ { "user_id" => 2 } ] }, streams: false,
      call: ->(_stream) { @llm.suggest_assignees_by_instructions(project: Project.find(1), assignable_users: [], instructions: "i", subject: "s", description: "d") }
    ),
    stuff_todo: EntryMethod.new(
      agent: IssueReadAgent, agent_method: :suggest_stuff_todo, value: "todo", streams: true,
      call: ->(stream) { @llm.stuff_todo(project: Project.find(1), stream_proc: stream) }
    )
  }.freeze

  setup do
    @llm = RedmineAiHelper::Llm.new
    @project = Project.find(1)
    @log = enable_langfuse(response: :success)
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

    FAILURES.each do |label, failure|
      FAILURE_POINTS.each do |point, (batch_size, operation)|
        should "keep the answer and the citations with #{label} #{point}" do
          @log = enable_langfuse(batch_size: batch_size, **failure)

          assert_chat_answer

          # An invalid endpoint fails before the request is made.
          assert_equal failure.key?(:endpoint) ? 0 : 1, langfuse_requests.size
          assert_equal 1, @log.errors.size
          assert_includes @log.errors.first, "Langfuse #{operation} failed"
        end
      end
    end
  end

  ENTRY_METHODS.each do |name, entry|
    context "##{name}" do
      setup do
        stubbed = entry.agent.any_instance.stubs(entry.agent_method)
        # The matcher block streams one chunk, as the agent would, and matches.
        stubbed = stubbed.with { |**options| options.fetch(:stream_proc).call("chunk") || true } if entry.streams
        stubbed.returns(entry.value)
      end

      FAILURES.each do |label, failure|
        FAILURE_POINTS.each do |point, (batch_size, operation)|
          should "give the same result with #{label} #{point}" do
            expected = run_entry_method(entry.call)
            assert_equal [ entry.value, entry.streams ? [ "chunk" ] : [] ], expected
            assert_empty @log.errors

            @log = enable_langfuse(batch_size: batch_size, **failure)

            assert_equal expected, run_entry_method(entry.call)
            assert_equal 1, @log.errors.size
            assert_includes @log.errors.first, "Langfuse #{operation} failed"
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
    [ instance_exec(->(chunk) { chunks << chunk }, &call), chunks ]
  end

  def assert_chat_answer
    message = @llm.chat(@conversation, proc { })

    assert_equal "the answer", message.content
    assert_equal @citations, message.web_citations
  end
end
