require File.expand_path("../../../test_helper", __FILE__)

# Tests for RubyLLM callback-based Langfuse generation tracking.
# This replaces the old provider-specific Langfuse wrapper tests
# (open_ai_test.rb, anthropic_test.rb, gemini_test.rb, azure_open_ai_test.rb).
class LangfuseCallbackTest < ActiveSupport::TestCase
  include RedmineAiHelper
  include RedmineAiHelper::TestSupport::LangfuseSendFailures

  def setup
    @project = Project.find(1)

    # Stub LLM provider
    @mock_provider = mock("llm_provider")
    @mock_provider.stubs(:model_name).returns("gpt-4")
    @mock_provider.stubs(:temperature).returns(0.7)
    @mock_provider.stubs(:max_tokens).returns(4096)
    @mock_provider.stubs(:create_chat).returns(mock_assistant_chat)
    RedmineAiHelper::LlmProvider.stubs(:get_llm_provider).returns(@mock_provider)
    RedmineAiHelper::LlmProvider.stubs(:type).returns("OpenAI")
  end

  context "setup_langfuse_callbacks" do
    should "create generation with input messages and usage data on assistant message" do
      mock_langfuse = create_mock_langfuse
      mock_span = mock_langfuse.current_span
      mock_generation = mock("generation")

      # Simulate messages in the chat instance (including the response as last element)
      user_msg = create_mock_message(role: :user, content: "What can you do?")
      assistant_msg = create_mock_message(role: :assistant, content: "Hello, how can I help?", tokens: tokens_of(10, 20))

      # Expect generation to be created with actual input messages (excluding the response)
      mock_span.expects(:create_generation).with(
        name: "chat",
        messages: [ { role: "user", content: "What can you do?" } ],
        model: "gpt-4",
        temperature: 0.7,
        max_tokens: 4096
      ).returns(mock_generation)

      mock_generation.expects(:finish).with(
        output: "Hello, how can I help?",
        usage: {
          prompt_tokens: 10,
          completion_tokens: 20,
          total_tokens: 30
        }
      )

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new([ user_msg, assistant_msg ])
      agent.send(:setup_langfuse_callbacks, chat_instance)

      # Simulate after_message callback with assistant message
      chat_instance.fire_end_message(assistant_msg)
    end

    context "cache token usage" do
      should "report the total input including cache read and write, with a breakdown" do
        usage = run_with_tokens(RubyLLM::Tokens.new(input: 120, output: 80, cache_read: 5200, cache_write: 300))

        assert_equal(
          { prompt_tokens: 5620, completion_tokens: 80, total_tokens: 5700, cache_read_tokens: 5200, cache_write_tokens: 300 },
          usage
        )
      end

      should "omit cache keys when the provider returned none" do
        usage = run_with_tokens(RubyLLM::Tokens.new(input: 10, output: 20))

        assert_equal({ prompt_tokens: 10, completion_tokens: 20, total_tokens: 30 }, usage)
      end

      should "keep zero cache values" do
        usage = run_with_tokens(RubyLLM::Tokens.new(input: 10, output: 20, cache_read: 0, cache_write: 0))

        assert_equal 0, usage[:cache_read_tokens]
        assert_equal 0, usage[:cache_write_tokens]
        assert_equal 10, usage[:prompt_tokens]
      end

      should "report empty usage when input tokens are nil" do
        usage = run_with_tokens(RubyLLM::Tokens.new)

        assert_equal({}, usage)
      end
    end

    should "use tool_calls as output when content is empty" do
      mock_langfuse = create_mock_langfuse
      mock_span = mock_langfuse.current_span
      mock_generation = mock("generation")

      user_msg = create_mock_message(role: :user, content: "Get issue #1")
      tool_call = mock("tool_call")
      tool_call.stubs(:to_h).returns({ id: "call_1", name: "get_issue", arguments: { issue_id: 1 } })
      # RubyLLM tool_calls is a Hash { call_id => ToolCall }
      assistant_msg = create_mock_message(
        role: :assistant, content: "", tokens: tokens_of(15, 10),
        tool_calls: { "call_1" => tool_call }
      )

      mock_span.expects(:create_generation).with(
        name: "chat",
        messages: [ { role: "user", content: "Get issue #1" } ],
        model: "gpt-4",
        temperature: 0.7,
        max_tokens: 4096
      ).returns(mock_generation)

      mock_generation.expects(:finish).with(
        output: [ { id: "call_1", name: "get_issue", arguments: { issue_id: 1 } } ].to_json,
        usage: {
          prompt_tokens: 15,
          completion_tokens: 10,
          total_tokens: 25
        }
      )

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new([ user_msg, assistant_msg ])
      agent.send(:setup_langfuse_callbacks, chat_instance)

      chat_instance.fire_end_message(assistant_msg)
    end

    should "skip generation for non-assistant messages" do
      mock_langfuse = create_mock_langfuse
      mock_span = mock_langfuse.current_span

      # Generation should NOT be created for tool messages
      mock_span.expects(:create_generation).never

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new
      agent.send(:setup_langfuse_callbacks, chat_instance)

      # Simulate after_message callback with tool message
      message = create_mock_message(role: :tool, content: "tool result")
      chat_instance.fire_end_message(message)
    end

    should "build input messages from all messages before the response as role/content pairs" do
      mock_langfuse = create_mock_langfuse
      mock_span = mock_langfuse.current_span
      mock_generation = mock("generation")

      system_msg = create_mock_message(role: :system, content: "You are helpful")
      user_msg = create_mock_message(role: :user, content: "hi")
      assistant_msg = create_mock_message(role: :assistant, content: "hello", tokens: tokens_of(1, 2))

      mock_span.expects(:create_generation).with(
        name: "chat",
        messages: [ { role: "system", content: "You are helpful" }, { role: "user", content: "hi" } ],
        model: "gpt-4",
        temperature: 0.7,
        max_tokens: 4096
      ).returns(mock_generation)
      mock_generation.expects(:finish).with(output: "hello", usage: { prompt_tokens: 1, completion_tokens: 2, total_tokens: 3 })

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new([ system_msg, user_msg, assistant_msg ])
      agent.send(:setup_langfuse_callbacks, chat_instance)

      chat_instance.fire_end_message(assistant_msg)
    end

    should "not register callback when langfuse is nil" do
      agent = create_agent_with_langfuse(nil)
      chat_instance = CallbackCapture.new
      agent.send(:setup_langfuse_callbacks, chat_instance)

      # Callback should not be set
      assert_nil chat_instance.end_message_callback
    end

    should "skip generation when no current span" do
      mock_langfuse = create_mock_langfuse
      mock_langfuse.stubs(:current_span).returns(nil)

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new
      agent.send(:setup_langfuse_callbacks, chat_instance)

      # Simulate after_message callback - should not raise
      message = create_mock_message(role: :assistant, content: "response")
      assert_nothing_raised do
        chat_instance.fire_end_message(message)
      end
    end

    should "handle message without token info" do
      mock_langfuse = create_mock_langfuse
      mock_span = mock_langfuse.current_span
      mock_generation = mock("generation")

      user_msg = create_mock_message(role: :user, content: "hello")
      assistant_msg = create_mock_message(role: :assistant, content: "response without tokens", tokens: RubyLLM::Tokens.new)

      mock_span.expects(:create_generation).returns(mock_generation)
      mock_generation.expects(:finish).with(
        output: "response without tokens",
        usage: {}
      )

      agent = create_agent_with_langfuse(mock_langfuse)
      chat_instance = CallbackCapture.new([ user_msg, assistant_msg ])
      agent.send(:setup_langfuse_callbacks, chat_instance)

      chat_instance.fire_end_message(assistant_msg)
    end
  end

  context "max_tokens recorded from a real provider" do
    { "a positive value" => [ 1024, 1024 ], "no value" => [ nil, nil ], "zero" => [ 0, nil ], "a negative value" => [ -5, nil ] }.each do |label, (stored, recorded)|
      should "record #{recorded.inspect} for #{label}" do
        profile = AiHelperModelProfile.create!(name: "lf", llm_type: "OpenAI", llm_model: "gpt-4o", access_key: "k")
        profile.update_column(:max_tokens, stored)
        provider = RedmineAiHelper::LlmProvider.provider_for_profile(profile)
        mock_langfuse = create_mock_langfuse
        generation = mock("generation")
        generation.stubs(:finish)
        mock_langfuse.current_span.expects(:create_generation).with { |args| args.fetch(:max_tokens) == recorded }.returns(generation)
        user_msg = create_mock_message(role: :user, content: "q")
        assistant_msg = create_mock_message(role: :assistant, content: "a")

        chat_instance = CallbackCapture.new([ user_msg, assistant_msg ])
        create_agent_with_langfuse(mock_langfuse).send(:setup_langfuse_callbacks, chat_instance, provider: provider)
        chat_instance.fire_end_message(assistant_msg)
      end
    end
  end

  context "setup_langfuse_callbacks with a failing send" do
    setup do
      @log = enable_langfuse(response: :success, batch_size: 100)
      @wrapper = RedmineAiHelper::LangfuseUtil::LangfuseWrapper.new(input: "q")
      @wrapper.create_span(name: "user_request", input: "q")
      Langfuse::Client.instance.events.clear
      user_msg = create_mock_message(role: :user, content: "q")
      @assistant_msg = create_mock_message(role: :assistant, content: "a")
      @chat = CallbackCapture.new([ user_msg, @assistant_msg ])
      create_agent_with_langfuse(@wrapper).send(:setup_langfuse_callbacks, @chat)
    end

    teardown do
      restore_langfuse
    end

    # batch_size 1 fails the generation creation, 2 the generation update.
    { "generation_create" => 1, "generation_update" => 2 }.each do |operation, batch_size|
      should "not raise out of after_message when the #{operation} send fails, and stop sending" do
        Langfuse.configuration.batch_size = batch_size
        stub_langfuse_http(:gone)

        assert_nothing_raised { @chat.fire_end_message(@assistant_msg) }
        assert_nothing_raised { @chat.fire_end_message(@assistant_msg) }

        assert_equal 1, langfuse_requests.size
        assert_equal 1, @log.errors.size
        assert_includes @log.errors.first, "Langfuse #{operation} failed"
        assert_empty Langfuse::Client.instance.events
      end
    end
  end

  private

  # Simple object that captures RubyLLM-style after_message callback
  class CallbackCapture
    attr_reader :end_message_callback, :messages

    def initialize(messages = [])
      @messages = messages
    end

    def after_message(&block)
      @end_message_callback = block
      self
    end

    def fire_end_message(message)
      @end_message_callback&.call(message)
    end
  end

  def create_mock_langfuse
    mock_span = mock("span")
    mock_span.stubs(:create_generation).returns(nil)

    mock_langfuse = mock("langfuse")
    mock_langfuse.stubs(:current_span).returns(mock_span)
    mock_langfuse.stubs(:create_span)
    mock_langfuse.stubs(:finish_current_span)
    mock_langfuse
  end

  def create_agent_with_langfuse(langfuse)
    RedmineAiHelper::BaseAgent.new(project: @project, langfuse: langfuse)
  end

  def run_with_tokens(tokens)
    mock_langfuse = create_mock_langfuse
    mock_generation = mock("generation")
    user_msg = create_mock_message(role: :user, content: "q")
    assistant_msg = create_mock_message(role: :assistant, content: "a", tokens: tokens)
    mock_langfuse.current_span.stubs(:create_generation).returns(mock_generation)
    captured = nil
    mock_generation.expects(:finish).with { |args| captured = args[:usage] }

    agent = create_agent_with_langfuse(mock_langfuse)
    chat_instance = CallbackCapture.new([ user_msg, assistant_msg ])
    agent.send(:setup_langfuse_callbacks, chat_instance)
    chat_instance.fire_end_message(assistant_msg)
    captured
  end

  # RubyLLM 2.x exposes token usage as message.tokens (input / output)
  def tokens_of(input, output)
    RubyLLM::Tokens.new(input: input, output: output)
  end

  def create_mock_message(role:, content:, tokens: RubyLLM::Tokens.new, tool_calls: nil)
    msg = mock("message")
    msg.stubs(:role).returns(role)
    msg.stubs(:content).returns(content)
    msg.stubs(:tokens).returns(tokens)
    msg.stubs(:tool_calls).returns(tool_calls)
    msg
  end

  def mock_assistant_chat
    chat = mock("chat")
    chat.stubs(:with_instructions).returns(chat)
    chat.stubs(:with_tools).returns(chat)
    chat.stubs(:with_temperature).returns(chat)
    chat.stubs(:after_message).returns(chat)
    chat.stubs(:messages).returns([])
    chat
  end
end
