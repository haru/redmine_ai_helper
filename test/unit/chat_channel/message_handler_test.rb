# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)

class ChatChannelMessageHandlerTest < ActiveSupport::TestCase
  include FactoryBot::Syntax::Methods
  include RedmineAiHelper::TestSupport::LangfuseSendFailures

  fixtures :projects, :users, :enabled_modules

  # In-memory adapter driving the handler without any external service.
  class RecordingAdapter < RedmineAiHelper::ChatChannel::BaseAdapter
    attr_reader :sent_messages

    class << self
      def channel_type
        "handler_chat"
      end
    end

    def initialize
      super
      @sent_messages = []
    end

    def start; end

    def stop; end

    def send_message(channel_id:, thread_key:, text:)
      @sent_messages << { channel_id: channel_id, thread_key: thread_key, text: text }
    end
  end

  # Adapter that supports history retrieval, used for the context import tests.
  class HistoryRecordingAdapter < RecordingAdapter
    attr_reader :calls
    attr_accessor :thread_history, :channel_history

    class << self
      def channel_type
        "handler_history_chat"
      end
    end

    def initialize
      super
      @calls = []
      @thread_history = []
      @channel_history = []
    end

    def supports_history?
      true
    end

    def fetch_thread_history(channel_id:, thread_key:, after: nil)
      @calls << { source: :thread, channel_id: channel_id, thread_key: thread_key, after: after }
      @thread_history
    end

    def fetch_channel_history(channel_id:, before:, since:, limit:)
      @calls << { source: :channel, channel_id: channel_id, before: before, since: since, limit: limit }
      @channel_history
    end
  end

  # Adapter with progress support that logs every call, in call order, into
  # one list so the order of progress and reply calls can be asserted.
  class ProgressRecordingAdapter < RecordingAdapter
    attr_reader :events
    attr_accessor :send_error

    class << self
      def channel_type
        "handler_progress_chat"
      end
    end

    def initialize
      super
      @events = []
      @send_error = nil
    end

    def supports_progress?
      true
    end

    def max_message_length
      3900
    end

    def post_progress(channel_id:, thread_key:, text:) # rubocop:disable Lint/UnusedMethodArgument
      @events << [ :post_progress, text ]
      RedmineAiHelper::ChatChannel::ProgressReporter::Handle.new(channel_id: channel_id, message_id: "P1")
    end

    def mark_progress(handle:)
      @events << [ :mark_progress, handle.message_id ]
    end

    def update_progress(handle:, text:) # rubocop:disable Lint/UnusedMethodArgument
      @events << [ :update_progress, text ]
    end

    def delete_progress(handle:)
      @events << [ :delete_progress, handle.message_id ]
    end

    def send_message(channel_id:, thread_key:, text:)
      @events << [ :send_message, text ]
      if @send_error
        error = @send_error
        @send_error = nil
        raise error
      end
      super
    end
  end

  # Stands in for Net::HTTP: records every request and answers it through the
  # block (request, 0-based index) -> body hash, or nil for a 500 response.
  class FakeHttp
    Response = Struct.new(:code, :body)

    attr_reader :requests

    def initialize(&responder)
      @responder = responder
      @requests = []
    end

    def request(request)
      @requests << request
      body = @responder.call(request, @requests.size - 1)
      body ? Response.new("200", body.to_json) : Response.new("500", "{}")
    end
  end

  setup do
    @adapter = RecordingAdapter.new
    @handler = @adapter.handler
    @project = Project.find(1)
    @project.enable_module!("ai_helper")
    @service_account = User.find(2)
    @setting = create(:ai_helper_chat_adapter_setting,
                      channel_type: "handler_chat", redmine_user_id: @service_account.id)
    create(:ai_helper_channel_binding, channel_type: "handler_chat", channel_id: "CH1", project: @project)
  end

  def incoming(text: "What are the open issues?", channel_id: "CH1", thread_key: "CH1:1.000001", dm: false)
    RedmineAiHelper::ChatChannel::IncomingMessage.new(
      channel_type: "handler_chat", channel_id: channel_id, thread_key: thread_key,
      text: text, dm: dm
    )
  end

  def history_incoming(text: "what about this?", channel_id: "CH2", thread_key: "CH2:1.000001",
                       message_ts: "1.000900", in_thread: true, dm: false)
    RedmineAiHelper::ChatChannel::IncomingMessage.new(
      channel_type: "handler_history_chat", channel_id: channel_id, thread_key: thread_key,
      message_ts: message_ts, text: text, dm: dm, in_thread: in_thread
    )
  end

  def history_message(speaker, text)
    RedmineAiHelper::ChatChannel::HistoryMessage.new(speaker: speaker, text: text)
  end

  def error_text(key, user: @service_account)
    I18n.t("ai_helper.chat_channel.errors.#{key}",
           locale: user&.language.presence || Setting.default_language)
  end

  def answer_with(citations, content: "Answer body")
    message = assistant_message(content)
    message.web_citations = citations
    RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(message)
  end

  def source(url, title = nil)
    RedmineAiHelper::WebCitation.new(url: url, title: title)
  end

  def progress_incoming
    RedmineAiHelper::ChatChannel::IncomingMessage.new(
      channel_type: "handler_progress_chat", channel_id: "CH1", thread_key: "CH1:1.000001",
      text: "What are the open issues?"
    )
  end

  # Makes Llm#chat report the given lines to the progress proc it receives,
  # then raise +then_raise+ if given.
  def llm_reports(*lines, then_raise: nil)
    RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |_conversation, _proc, option|
      lines.each { |line| option[:progress_proc].call(line) }
      raise then_raise if then_raise

      true
    end.returns(assistant_message("final answer"))
  end

  # Creates the adapter setting and binding for +channel_type+ and returns the
  # adapter with a question message that arrived through it.
  def channel_setup(channel_type, adapter_class, thread_key:, message_ts:, **setting_attrs)
    create(:ai_helper_chat_adapter_setting, channel_type: channel_type, enabled: true,
                                            redmine_user_id: @service_account.id,
                                            default_project_id: @project.id, **setting_attrs)
    create(:ai_helper_channel_binding, channel_type: channel_type, channel_id: "CH1", project: @project)
    message = RedmineAiHelper::ChatChannel::IncomingMessage.new(
      channel_type: channel_type, channel_id: "CH1", thread_key: thread_key, text: "question", message_ts: message_ts
    )
    [ adapter_class.new, message ]
  end

  def slack_setup
    channel_setup("slack", RedmineAiHelper::ChatChannel::Adapters::SlackAdapter,
                  thread_key: "CH1:1.000001", message_ts: "1.000001", app_token: "xapp-secret", bot_token: "xoxb-secret")
  end

  def discord_setup
    channel_setup("discord", RedmineAiHelper::ChatChannel::Adapters::DiscordAdapter,
                  thread_key: "CH1:T1", message_ts: "M1", bot_token: "discord-secret")
  end

  # The form of every Slack write call (the history read is left out).
  def slack_forms(http)
    http.requests.reject { |request| request.path.include?("history") }
        .map { |request| [ request.path, URI.decode_www_form(request.body.to_s).to_h ] }
  end

  def stored_conversation(channel_type, thread_key)
    AiHelperChannelConversation.find_by!(channel_type: channel_type, thread_key: thread_key).conversation
  end

  def stored_answer(channel_type, thread_key)
    stored_conversation(channel_type, thread_key).messages.last.content
  end

  context "handle" do
    should "reply with guidance when no service account is configured" do
      @setting.update_column(:redmine_user_id, nil)

      @handler.handle(incoming)

      assert_equal 1, @adapter.sent_messages.size
      assert_equal error_text(:service_account_not_configured, user: nil),
                   @adapter.sent_messages.first[:text]
      assert_equal 0, AiHelperConversation.count
    end

    should "reply that the execution account is unavailable when it is locked" do
      @setting.update!(enabled: true, default_project_id: @project.id)
      @service_account.lock!

      @handler.handle(incoming)

      assert_equal error_text(:service_account_unavailable, user: nil),
                   @adapter.sent_messages.first[:text]
      assert_equal 0, AiHelperConversation.count
    end

    should "reply that the execution account is unavailable when it was deleted" do
      # Deleting a Redmine user nullifies redmine_user_id via the FK's
      # on_delete: :nullify. Because FR-1 forbids saving an enabled adapter
      # without an account, an enabled row with a blank account can only mean
      # the previously configured account was removed.
      @setting.update!(enabled: true, default_project_id: @project.id)
      @setting.update_column(:redmine_user_id, nil)

      @handler.handle(incoming)

      assert_equal error_text(:service_account_unavailable, user: nil),
                   @adapter.sent_messages.first[:text]
      assert_equal 0, AiHelperConversation.count
    end

    should "fall back to the default project for an unbound channel (B1)" do
      @setting.update!(default_project_id: @project.id)
      RedmineAiHelper::Llm.any_instance.expects(:chat).with do |_conversation, _proc, option|
        option[:project] == @project
      end.returns(assistant_message("default answer"))

      @handler.handle(incoming(channel_id: "UNBOUND", thread_key: "UNBOUND:1.000001"))

      assert_equal "default answer", @adapter.sent_messages.first[:text]
    end

    should "prefer the channel binding over the default project for a bound channel (B2)" do
      other_project = Project.find(2)
      other_project.enable_module!("ai_helper")
      @setting.update!(default_project_id: other_project.id)
      RedmineAiHelper::Llm.any_instance.expects(:chat).with do |_conversation, _proc, option|
        option[:project] == @project
      end.returns(assistant_message("bound answer"))

      @handler.handle(incoming(channel_id: "CH1", thread_key: "CH1:2.000001"))

      assert_equal "bound answer", @adapter.sent_messages.first[:text]
    end

    should "use the default project for direct messages (B3)" do
      @setting.update!(default_project_id: @project.id)
      RedmineAiHelper::Llm.any_instance.expects(:chat).with do |_conversation, _proc, option|
        option[:project] == @project
      end.returns(assistant_message("dm answer"))

      @handler.handle(incoming(dm: true, channel_id: "D123", thread_key: "D123:1.000001"))

      assert_equal "dm answer", @adapter.sent_messages.first[:text]
    end

    should "reply with guidance for an unbound channel when no default project exists (B5)" do
      message = incoming(channel_id: "UNBOUND", thread_key: "UNBOUND:1.000001")
      @handler.handle(message)

      assert_equal error_text(:default_project_not_configured), @adapter.sent_messages.first[:text]
    end

    should "reply with guidance for a DM when no default project exists (B5)" do
      message = incoming(dm: true, channel_id: "D123", thread_key: "D123:1.000001")
      @handler.handle(message)

      assert_equal error_text(:default_project_not_configured), @adapter.sent_messages.first[:text]
    end

    should "reply with guidance when the ai_helper module is disabled" do
      @project.disable_module!("ai_helper")
      message = incoming
      @handler.handle(message)

      assert_equal error_text(:module_disabled), @adapter.sent_messages.first[:text]
    end

    should "still reply with guidance when the ai_helper module is disabled even if all_projects_scope is ON (FR-011)" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(true)
      @project.disable_module!("ai_helper")
      message = incoming
      @handler.handle(message)

      assert_equal error_text(:module_disabled), @adapter.sent_messages.first[:text]
    end

    should "run the LLM as the service account and post the answer to the thread" do
      observed_user = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |conversation, proc, option|
        observed_user = User.current
        conversation.messages.last.content == "What are the open issues?" &&
          proc.respond_to?(:call) && option[:project] == Project.find(1)
      end.returns(assistant_message("Here are the issues"))

      message = incoming
      @handler.handle(message)

      assert_equal @service_account, observed_user
      assert_equal 1, @adapter.sent_messages.size
      sent = @adapter.sent_messages.first
      assert_equal "CH1", sent[:channel_id]
      assert_equal "CH1:1.000001", sent[:thread_key]
      assert_equal "Here are the issues", sent[:text]

      conversation = AiHelperConversation.first
      assert_equal @service_account, conversation.user
      assert_equal %w[user assistant], conversation.messages.order(:id).pluck(:role)
    end

    should "restore User.current to anonymous after handling" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("ok"))

      @handler.handle(incoming)

      assert_equal User.anonymous, User.current
    end

    should "set I18n.locale to the service account's language during processing" do
      @service_account.update!(language: "ja")

      observed_locale = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |_conversation, _proc, _option|
        observed_locale = I18n.locale
        true
      end.returns(assistant_message("ok"))

      @handler.handle(incoming)

      assert_equal :ja, observed_locale
    end

    should "restore the caller's I18n.locale after handling" do
      @service_account.update!(language: "ja")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("ok"))

      I18n.with_locale(:fr) do
        @handler.handle(incoming)

        assert_equal :fr, I18n.locale
      end
    end

    should "use Setting.default_language when service account language is blank" do
      @service_account.update!(language: "")
      observed_locale = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |_conversation, _proc, _option|
        observed_locale = I18n.locale
        true
      end.returns(assistant_message("ok"))

      @handler.handle(incoming)

      assert_equal Setting.default_language.to_sym, observed_locale
    end

    should "restore the caller's I18n.locale even when processing raises" do
      @service_account.update!(language: "ja")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")

      I18n.with_locale(:fr) do
        @handler.handle(incoming)

        assert_equal :fr, I18n.locale
      end
    end

    should "reply with an error notice and log when processing raises" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")

      @handler.handle(incoming)

      assert_equal error_text(:processing_failed), @adapter.sent_messages.first[:text]
      assert_equal User.anonymous, User.current
    end

    should "not raise when posting the error notice itself fails" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")
      @adapter.expects(:send_message).raises(RuntimeError, "slack is down")

      assert_nothing_raised { @handler.handle(incoming) }
      assert_equal User.anonymous, User.current
    end

    should "post the error notice without going through IssueLinkFormatter (S3)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")
      RedmineAiHelper::ChatChannel::IssueLinkFormatter.any_instance.expects(:format).never

      @handler.handle(incoming)

      assert_equal error_text(:processing_failed), @adapter.sent_messages.first[:text]
    end

    should "send the answer_delivery_failed notice when the answer's own link formatting failed" do
      Setting.stubs(:host_name).returns("")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("see #1549"))

      @handler.handle(incoming)

      assert_equal([ error_text(:answer_delivery_failed) ], @adapter.sent_messages.map { |m| m[:text] })
    end

    should "name the channel and thread when logging a processing failure" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")
      logged = []
      logger = stub_everything("logger")
      logger.stubs(:error).with { |line| logged << line; true }
      @handler.stubs(:ai_helper_logger).returns(logger)

      @handler.handle(incoming)

      assert_match(/processing failed on #{incoming.channel_type} thread #{Regexp.escape(incoming.thread_key)}: .*boom/m,
                   logged.first)
    end

    should "name the channel and thread when logging an answer delivery failure" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("answer"))
      @adapter.stubs(:send_message).raises(RuntimeError, "rejected")
      logged = []
      logger = stub_everything("logger")
      logger.stubs(:error).with { |line| logged << line; true }
      @handler.stubs(:ai_helper_logger).returns(logger)

      @handler.handle(incoming)

      assert_match(/failed to deliver the answer on #{incoming.channel_type} thread #{Regexp.escape(incoming.thread_key)}: .*rejected/m,
                   logged.first)
    end
  end

  context "reply markup removal" do
    should "strip the AIHELPER_OPTIONS markup from the posted answer (T-1)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Here are the issues.\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      assert_equal "Here are the issues.", @adapter.sent_messages.first[:text]
    end

    should "leave the posted answer unchanged when it has no markup (T-2)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("Here are the issues."))

      @handler.handle(incoming)

      assert_equal "Here are the issues.", @adapter.sent_messages.first[:text]
    end

    should "not leave a trailing blank line after stripping the markup (T-3)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Here are the issues.\n\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      assert_equal "Here are the issues.", @adapter.sent_messages.first[:text]
    end

    should "post the empty_answer guidance when the answer is only markup (T-4)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      assert_equal error_text(:empty_answer), @adapter.sent_messages.first[:text]
    end

    should "strip the markup and post the body without raising when the embedded JSON is malformed (T-5)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Here are the issues.\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a"-->))
      )

      assert_nothing_raised { @handler.handle(incoming) }

      assert_equal "Here are the issues.", @adapter.sent_messages.first[:text]
    end

    should "strip every markup block when the answer contains more than one (T-6)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Part one.<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->Part two.<!--AIHELPER_OPTIONS:{"choices":[{"label":"b","value":"b"}]}-->))
      )

      @handler.handle(incoming)

      text = @adapter.sent_messages.first[:text]
      assert_no_match(/AIHELPER_OPTIONS/, text)
      assert_match(/Part one\./, text)
      assert_match(/Part two\./, text)
    end

    should "strip a markup block in the middle of the answer and keep the surrounding text (T-7)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Before.<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->After.))
      )

      @handler.handle(incoming)

      text = @adapter.sent_messages.first[:text]
      assert_no_match(/AIHELPER_OPTIONS/, text)
      assert_match(/Before\./, text)
      assert_match(/After\./, text)
    end

    should "strip the markup even though the adapter implements no removal logic of its own (T-12)" do
      # RecordingAdapter#send_message (above) stores whatever text it is given
      # verbatim, so a clean result here proves the guarantee is structural to
      # MessageHandler and not something each adapter must implement (FR-003).
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Here are the issues.\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      assert_equal "Here are the issues.", @adapter.sent_messages.first[:text]
    end

    should "not save the markup in the conversation history (T-8)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(Here are the issues.\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      answer = AiHelperConversation.first.messages.order(:id).last
      assert_equal "Here are the issues.", answer.content
    end
  end

  context "thread continuation" do
    should "append follow-up questions to the existing conversation with full history" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message("first answer"), assistant_message("second answer")
      )
      @handler.handle(incoming(text: "first question", thread_key: "CH1:9.000001"))

      observed_history = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |conversation, _proc, _option|
        observed_history = conversation.messages.order(:id).pluck(:role, :content)
        true
      end.returns(assistant_message("second answer"))
      @handler.handle(incoming(text: "second question", thread_key: "CH1:9.000001"))

      assert_equal 1, AiHelperConversation.count
      assert_equal [
        [ "user", "first question" ],
        [ "assistant", "first answer" ],
        [ "user", "second question" ]
      ], observed_history
    end

    should "not hand the markup from a previous answer back to the LLM (T-9)" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(first answer\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )
      @handler.handle(incoming(text: "first question", thread_key: "CH1:9.000010"))

      observed_history = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |conversation, _proc, _option|
        observed_history = conversation.messages.order(:id).pluck(:role, :content)
        true
      end.returns(assistant_message("second answer"))
      @handler.handle(incoming(text: "second question", thread_key: "CH1:9.000010"))

      assert_equal [
        [ "user", "first question" ],
        [ "assistant", "first answer" ],
        [ "user", "second question" ]
      ], observed_history
    end

    should "process every question as the service account" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("answer"))
      @handler.handle(incoming(text: "starter question", thread_key: "CH1:9.000002"))

      observed_user = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |_conversation, _proc, _option|
        observed_user = User.current
        true
      end.returns(assistant_message("follow-up answer"))
      @handler.handle(incoming(text: "follow-up", thread_key: "CH1:9.000002"))

      assert_equal @service_account, observed_user
      assert_equal @service_account, AiHelperConversation.first.user
    end

    should "start a new conversation for a different thread" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("answer"))

      @handler.handle(incoming(thread_key: "CH1:9.000003"))
      @handler.handle(incoming(thread_key: "CH1:9.000004"))

      assert_equal 2, AiHelperConversation.count
    end

    should "set the conversation title from the head of the first question" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("answer"))
      long_question = "Q" * 80

      @handler.handle(incoming(text: long_question, thread_key: "CH1:9.000005"))

      title = AiHelperConversation.first.title
      assert_equal long_question.truncate(50), title
      assert_operator title.length, :<=, 50
    end
  end

  context "issue link rendering" do
    setup do
      Setting.stubs(:protocol).returns("https")
      Setting.stubs(:host_name).returns("r.example.com")
    end

    should "V-12: post text with PLAIN link format for an adapter that does not declare one" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("See #1549 for details."))

      @handler.handle(incoming)

      assert_match(/#1549 \(https:\/\/r\.example\.com\/issues\/1549\)/, @adapter.sent_messages.first[:text])
    end

    should "V-13: strip UI control markup before converting issue links" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(See #1549.\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @handler.handle(incoming)

      text = @adapter.sent_messages.first[:text]
      assert_no_match(/AIHELPER_OPTIONS/, text, "markup must be stripped first")
      assert_match(/#1549 \(https:\/\/r\.example\.com\/issues\/1549\)/, text, "links rendered after stripping")
    end

    should "V-16: not change guidance text that has no issue references" do
      @setting.update_column(:redmine_user_id, nil)

      @handler.handle(incoming)

      text = @adapter.sent_messages.first[:text]
      assert_equal error_text(:service_account_not_configured, user: nil), text
    end

    should "V-17: render links for DM, channel and thread routes" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("See #1549."))
      @setting.update!(default_project_id: @project.id)

      @handler.handle(incoming(dm: true, channel_id: "D1", thread_key: "D1:1.000001"))
      dm_text = @adapter.sent_messages.first[:text]
      assert_match(/#1549 \(https:\/\/r\.example\.com\/issues\/1549\)/, dm_text)

      @handler.handle(incoming(channel_id: "CH1", thread_key: "CH1:2.000001"))
      channel_text = @adapter.sent_messages.last[:text]
      assert_match(/#1549 \(https:\/\/r\.example\.com\/issues\/1549\)/, channel_text)

      @handler.handle(incoming(text: "another question", thread_key: "CH1:9.000001"))
      thread_text = @adapter.sent_messages.last[:text]
      assert_match(/#1549 \(https:\/\/r\.example\.com\/issues\/1549\)/, thread_text)
    end

    should "V-14: save the original #1549 without link syntax in conversation history" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("See #1549."))

      @handler.handle(incoming)

      answer = AiHelperConversation.first.messages.order(:id).last
      assert_equal "See #1549.", answer.content
      assert_no_match(/r\.example\.com/, answer.content, "link syntax must not leak into saved content")
    end

    should "V-15: not include link syntax in the context handed to the LLM on a follow-up" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("See #1549."))

      @handler.handle(incoming(text: "first question", thread_key: "CH1:9.000010"))

      observed_history = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |conversation, _proc, _option|
        observed_history = conversation.messages.order(:id).pluck(:role, :content)
        true
      end.returns(assistant_message("second answer"))
      @handler.handle(incoming(text: "follow-up", thread_key: "CH1:9.000010"))

      observed_history.each do |_role, content|
        assert_no_match(/r\.example\.com/, content, "link syntax must not reach the LLM as context")
      end
    end
  end

  context "context import" do
    setup do
      @history_adapter = HistoryRecordingAdapter.new
      @history_handler = @history_adapter.handler
      @history_setting = create(:ai_helper_chat_adapter_setting,
                                channel_type: "handler_history_chat", redmine_user_id: @service_account.id)
      create(:ai_helper_channel_binding,
             channel_type: "handler_history_chat", channel_id: "CH2", project: @project)
    end

    should "import the context before the question is appended to the conversation" do
      @history_adapter.thread_history = [ history_message("Yamada", "it crashes on save") ]
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming(text: "why does it crash?"))

      conversation = AiHelperConversation.first
      assert_equal [
        [ "context", "Yamada: it crashes on save" ],
        [ "user", "why does it crash?" ],
        [ "assistant", "the answer" ]
      ], conversation.messages.order(:id).pluck(:role, :content)
    end

    should "decide the conversation title before the context is imported" do
      @history_adapter.thread_history = [ history_message("Yamada", "it crashes on save") ]
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming(text: "why does it crash?"))

      assert_equal "why does it crash?", AiHelperConversation.first.title
    end

    should "log the failure and prepend the notice to the answer when the import fails" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))
      logger = mock("logger")
      logger.stubs(:info)
      logger.stubs(:warn)
      logger.stubs(:debug)
      logger.expects(:error).with(regexp_matches(/history scope missing/))
      @history_handler.stubs(:ai_helper_logger).returns(logger)

      @history_handler.handle(history_incoming)

      notice = error_text(:history_unavailable)
      assert @history_adapter.sent_messages.first[:text].start_with?(notice),
             "the posted answer must start with the notice"
      answer = AiHelperConversation.first.messages.order(:id).last
      assert answer.content.start_with?(notice), "the stored answer must contain the notice as well"
      assert_match(/the answer/, answer.content)
    end

    should "keep the history_unavailable notice while stripping trailing markup (T-11)" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(the answer\n<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @history_handler.handle(history_incoming)

      notice = error_text(:history_unavailable)
      posted = @history_adapter.sent_messages.first[:text]
      assert posted.start_with?(notice), "the posted answer must start with the notice"
      assert_no_match(/AIHELPER_OPTIONS/, posted)

      answer = AiHelperConversation.first.messages.order(:id).last
      assert answer.content.start_with?(notice), "the stored answer must contain the notice as well"
      assert_no_match(/AIHELPER_OPTIONS/, answer.content)
    end

    should "use the empty_answer guidance, not overridden by the history notice, when the body is markup-only and the import fails (T-13)" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(
        assistant_message(%(<!--AIHELPER_OPTIONS:{"choices":[{"label":"a","value":"a"}]}-->))
      )

      @history_handler.handle(history_incoming)

      history_notice = error_text(:history_unavailable)
      empty_notice = error_text(:empty_answer)
      posted = @history_adapter.sent_messages.first[:text]
      assert_equal "#{history_notice}\n\n#{empty_notice}", posted

      answer = AiHelperConversation.first.messages.order(:id).last
      assert_equal "#{history_notice}\n\n#{empty_notice}", answer.content
    end

    should "still answer when the import fails" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming)

      assert_equal 1, @history_adapter.sent_messages.size
      assert_match(/the answer/, @history_adapter.sent_messages.first[:text])
    end

    should "not keep the import cursor when the import failed" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming)

      assert_nil AiHelperConversation.first.channel_conversation.last_imported_message_key
    end

    should "leave only user and assistant messages in the conversation when the import fails" do
      @history_adapter.stubs(:fetch_thread_history).raises(RuntimeError, "history scope missing")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming)

      roles = AiHelperConversation.first.messages.order(:id).pluck(:role)
      assert_equal %w[user assistant], roles, "no orphaned context messages must remain"
    end

    should "not store the rolled back context messages when the import transaction fails" do
      @history_adapter.thread_history = [ history_message("Yamada", "it crashes on save") ]
      AiHelperChannelConversation.any_instance.stubs(:update!).raises(RuntimeError, "cursor update failed")
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming(text: "why does it crash?"))

      roles = AiHelperConversation.first.messages.order(:id).pluck(:role)
      assert_equal %w[user assistant], roles, "the rolled back context messages must not be saved again"
    end

    should "not hand the rolled back context messages to the LLM when the import transaction fails" do
      @history_adapter.thread_history = [ history_message("Yamada", "it crashes on save") ]
      AiHelperChannelConversation.any_instance.stubs(:update!).raises(RuntimeError, "cursor update failed")
      handover = nil
      RedmineAiHelper::Llm.any_instance.stubs(:chat).with do |conversation, _proc, _option|
        handover = conversation.messages_for_openai
        true
      end.returns(assistant_message("the answer"))

      @history_handler.handle(history_incoming(text: "why does it crash?"))

      assert_equal [ { role: "user", content: "why does it crash?" } ], handover,
                   "the notice says the history is unavailable, so no context may reach the LLM"
    end

    should "not fetch any history when no execution account is configured (FR-013)" do
      @history_setting.update_column(:redmine_user_id, nil)
      @history_adapter.expects(:fetch_thread_history).never
      @history_adapter.expects(:fetch_channel_history).never

      @history_handler.handle(history_incoming)

      assert_equal 0, AiHelperConversation.count
    end

    should "not fetch any history when the project cannot be resolved (FR-013)" do
      @history_adapter.expects(:fetch_thread_history).never
      @history_adapter.expects(:fetch_channel_history).never

      @history_handler.handle(history_incoming(channel_id: "UNBOUND", thread_key: "UNBOUND:1.000001"))

      assert_equal error_text(:default_project_not_configured), @history_adapter.sent_messages.first[:text]
    end

    should "not fetch any history when the ai_helper module is disabled (FR-013)" do
      @project.disable_module!("ai_helper")
      @history_adapter.expects(:fetch_thread_history).never
      @history_adapter.expects(:fetch_channel_history).never

      @history_handler.handle(history_incoming)

      assert_equal error_text(:module_disabled), @history_adapter.sent_messages.first[:text]
    end
  end

  context "web search sources" do
    should "append the sources as text after the body" do
      answer_with([ source("https://example.com/a", "Page A"), source("https://example.com/b") ])

      @handler.handle(incoming)

      heading = I18n.t(:label_ai_helper_citations, locale: @service_account.language.presence || Setting.default_language)
      expected = "Answer body\n\n#{heading}\n- Page A: https://example.com/a\n- https://example.com/b"
      assert_equal expected, @adapter.sent_messages.first[:text]
    end

    should "not convert issue references in titles into issue links" do
      answer_with([ source("https://example.com/a", "Fix #123 now") ])

      @handler.handle(incoming)

      text = @adapter.sent_messages.first[:text]
      assert_includes text, "- Fix #123 now: https://example.com/a"
      assert_no_match(/#123 \(/, text)
    end

    should "add nothing when there are no sources" do
      answer_with([])

      @handler.handle(incoming)

      assert_equal "Answer body", @adapter.sent_messages.first[:text]
    end

    should "not store the sources text in the saved answer content" do
      answer_with([ source("https://example.com/a", "Page A") ])

      @handler.handle(incoming)

      saved = AiHelperConversation.last.messages.where(role: "assistant").last
      assert_equal "Answer body", saved.content
      assert_equal [ source("https://example.com/a", "Page A") ], saved.web_citations
    end

    should "use the heading of the service account's language" do
      @service_account.update_column(:language, "ja")
      answer_with([ source("https://example.com/a") ])

      @handler.handle(incoming)

      assert_includes @adapter.sent_messages.first[:text], "\n出典\n"
    end

    should "list a source that is not http(s) as text" do
      answer_with([ source("javascript:alert(1)", "Evil") ])

      @handler.handle(incoming)

      assert_includes @adapter.sent_messages.first[:text], "- Evil: javascript:alert(1)"
    end
  end

  context "progress messages" do
    setup do
      @progress_adapter = ProgressRecordingAdapter.new
      @progress_handler = @progress_adapter.handler
      create(:ai_helper_chat_adapter_setting, channel_type: "handler_progress_chat",
                                              redmine_user_id: @service_account.id)
      create(:ai_helper_channel_binding, channel_type: "handler_progress_chat", channel_id: "CH1", project: @project)
    end

    should "pass a ProgressReporter to Llm#chat as progress_proc (US1)" do
      RedmineAiHelper::Llm.any_instance.expects(:chat).with do |_conversation, proc, option|
        proc.equal?(RedmineAiHelper::ChatChannel::MessageHandler::NOOP_PROC) &&
          option[:project] == @project &&
          option[:progress_proc].is_a?(RedmineAiHelper::ChatChannel::ProgressReporter)
      end.returns(assistant_message("final answer"))

      @progress_handler.handle(progress_incoming)
    end

    should "post once, rewrite, reply with the answer and then delete (US1, US2, FR-005)" do
      llm_reports("Planning\n", "- Step 1\n", "Final\n")

      @progress_handler.handle(progress_incoming)

      assert_equal [
        [ :post_progress, "Planning" ],
        [ :mark_progress, "P1" ],
        [ :update_progress, "Planning\n- Step 1" ],
        [ :update_progress, "Planning\n- Step 1\nFinal" ],
        [ :send_message, "final answer" ],
        [ :delete_progress, "P1" ]
      ], @progress_adapter.events
    end

    should "keep progress lines out of the stored conversation (FR-009)" do
      llm_reports("Planning\n", "- Step 1\n")

      @progress_handler.handle(progress_incoming)

      conversation = stored_conversation("handler_progress_chat", "CH1:1.000001")
      assert_equal [ "What are the open issues?", "final answer" ], conversation.messages.map(&:content)
    end

    should "delete the progress message after the error notice when processing raises (US2)" do
      llm_reports("Planning\n", then_raise: RuntimeError.new("boom"))

      @progress_handler.handle(progress_incoming)

      assert_equal [ :post_progress, :mark_progress, :send_message, :delete_progress ],
                   @progress_adapter.events.map(&:first)
      assert_equal error_text(:processing_failed), @progress_adapter.events[2].last
    end

    should "delete the progress message once when the reply itself fails" do
      llm_reports("Planning\n")
      @progress_adapter.send_error = RuntimeError.new("slack is down")

      @progress_handler.handle(progress_incoming)

      assert_equal [ :post_progress, :mark_progress, :send_message, :send_message, :delete_progress ],
                   @progress_adapter.events.map(&:first)
    end

    should "not touch the progress message when no service account is configured (FR-003)" do
      AiHelperChatAdapterSetting.for_channel("handler_progress_chat").update_column(:redmine_user_id, nil)

      @progress_handler.handle(progress_incoming)

      assert_equal [ :send_message ], @progress_adapter.events.map(&:first)
    end

    should "not touch the progress message when the project has no AI helper module (FR-003)" do
      @project.disable_module!("ai_helper")

      @progress_handler.handle(progress_incoming)

      assert_equal [ :send_message ], @progress_adapter.events.map(&:first)
    end

    should "not touch the progress message when no project resolves (FR-003)" do
      AiHelperChannelBinding.where(channel_type: "handler_progress_chat").delete_all

      @progress_handler.handle(progress_incoming)

      assert_equal [ :send_message ], @progress_adapter.events.map(&:first)
    end

    should "post no progress for an answer that needs no steps (FR-003)" do
      llm_reports

      @progress_handler.handle(progress_incoming)

      assert_equal [ [ :send_message, "final answer" ] ], @progress_adapter.events
    end
  end

  context "Slack markdown blocks and plain notices (074)" do
    setup do
      Setting.stubs(:protocol).returns("https")
      Setting.stubs(:host_name).returns("r.example.com")
    end

    should "C-7: send the processing_failed notice through send_plain_message, not send_message" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")
      @adapter.expects(:send_plain_message).with(channel_id: "CH1", thread_key: "CH1:1.000001",
                                                 text: error_text(:processing_failed))
      @adapter.expects(:send_message).never

      @handler.handle(incoming)
    end

    should "C-7: send guidance through send_message" do
      @setting.update_column(:redmine_user_id, nil)
      @adapter.expects(:send_plain_message).never

      @handler.handle(incoming)

      assert_equal([ error_text(:service_account_not_configured, user: nil) ], @adapter.sent_messages.map { |m| m[:text] })
    end

    should "CRF-010: render an answer from MessageHandler#handle to a markdown block with a markdown issue link" do
      AiHelperChatAdapterSetting.delete_all
      adapter, message = slack_setup
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("# Summary\n\n- see #154"))
      http = FakeHttp.new { |_request, _index| { "ok" => true, "ts" => "P1", "messages" => [] } }
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      path, form = slack_forms(http).find { |entry| entry.first == "/api/chat.postMessage" }
      assert_equal "/api/chat.postMessage", path
      expected = "# Summary\n\n- see [#154](https://r.example.com/issues/154)"
      assert_equal expected, form["text"]
      assert_equal [ { "type" => "markdown", "text" => expected } ], JSON.parse(form["blocks"])
      assert_no_match(/<https?:/, form["blocks"])
    end

    should "FR-010: still deliver the error notice, without blocks, when the answer post is rejected" do
      AiHelperChatAdapterSetting.delete_all
      adapter, message = slack_setup
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message("answer"))
      http = FakeHttp.new do |request, _index|
        form = URI.decode_www_form(request.body.to_s).to_h
        if request.path == "/api/chat.postMessage" && form.key?("blocks")
          { "ok" => false, "error" => "invalid_blocks" }
        else
          { "ok" => true, "messages" => [] }
        end
      end
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      posts = slack_forms(http).select { |entry| entry.first == "/api/chat.postMessage" }.map(&:last)
      assert_equal 2, posts.size
      assert posts.first.key?("blocks")
      assert_equal error_text(:answer_delivery_failed), posts.last["text"]
      assert_not posts.last.key?("blocks")
    end

    should "send the processing_failed notice, not answer_delivery_failed, when the answer was never generated" do
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")

      @handler.handle(incoming)

      assert_equal([ error_text(:processing_failed) ], @adapter.sent_messages.map { |m| m[:text] })
    end

    should "post the empty_answer guidance as a markdown block when the LLM answer is empty" do
      AiHelperChatAdapterSetting.delete_all
      adapter, message = slack_setup
      RedmineAiHelper::Llm.any_instance.stubs(:chat).returns(assistant_message(""))
      http = FakeHttp.new { |_request, _index| { "ok" => true, "ts" => "P1", "messages" => [] } }
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      posts = slack_forms(http).select { |entry| entry.first == "/api/chat.postMessage" }.map(&:last)
      assert_equal 1, posts.size
      assert_equal error_text(:empty_answer), posts.first["text"]
      assert_equal [ { "type" => "markdown", "text" => error_text(:empty_answer) } ], JSON.parse(posts.first["blocks"])
    end

    should "FR-009: post the Discord error notice as the message content" do
      AiHelperChatAdapterSetting.delete_all
      adapter, message = discord_setup
      RedmineAiHelper::Llm.any_instance.stubs(:chat).raises(RuntimeError, "boom")
      http = FakeHttp.new { |request, _index| request.is_a?(Net::HTTP::Get) ? [] : { "id" => "R1" } }
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      posts = http.requests.select { |request| request.is_a?(Net::HTTP::Post) }
      assert_equal 1, posts.size
      assert_equal error_text(:processing_failed), JSON.parse(posts.first.body)["content"]
    end
  end

  context "progress through the real adapters" do
    setup do
      AiHelperChatAdapterSetting.delete_all
      @locale = @service_account.language.presence || Setting.default_language
      @planning = I18n.t("ai_helper.chat.planning", locale: @locale)
      @final = I18n.t("ai_helper.chat.generating_final_response", locale: @locale)
      steps = [ { "agent" => "issue_read_agent", "step" => "Read the issue.",
                  "description_for_human" => "Reading the issue...", "use_think_model" => false,
                  "requires_write" => false } ]
      # Only the LLM calls are replaced; the leader's progress reporting runs for real.
      leader = RedmineAiHelper::Agents::LeaderAgent
      leader.any_instance.stubs(:generate_goal).returns({ "goal" => "g", "generate_steps_required" => true })
      leader.any_instance.stubs(:generate_steps).returns({ "steps" => steps })
      leader.any_instance.stubs(:chat).returns("final answer")
      chat_room = mock("chat_room")
      chat_room.stubs(:add_agent)
      chat_room.stubs(:share_goal)
      chat_room.stubs(:send_task)
      chat_room.stubs(:messages).returns([])
      chat_room.stubs(:execution_results_json).returns("[]")
      chat_room.stubs(:citations).returns([])
      RedmineAiHelper::ChatRoom.stubs(:new).returns(chat_room)
      read_agent = mock("issue_read_agent")
      read_agent.stubs(:can_write?).returns(true)
      RedmineAiHelper::AgentList.instance.stubs(:get_agent_instance).with("issue_read_agent", anything).returns(read_agent)
    end

    should "send the leader's progress to Slack's chat.postMessage, chat.update and chat.delete (SF-007)" do
      adapter, message = slack_setup
      http = FakeHttp.new { |_request, _index| { "ok" => true, "ts" => "P1", "messages" => [] } }
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      forms = slack_forms(http)
      assert_equal %w[/api/chat.postMessage /api/reactions.add /api/chat.update /api/chat.update /api/chat.postMessage
                      /api/chat.delete], forms.map(&:first)
      assert_equal @planning, forms[0].last["text"]
      assert_equal({ "channel" => "CH1", "timestamp" => "P1", "name" => "hourglass_flowing_sand" }, forms[1].last)
      assert_equal "#{@planning}\n- Reading the issue...", forms[2].last["text"]
      assert_equal "#{@planning}\n- Reading the issue...\n#{@final}", forms[3].last["text"]
      assert_equal "final answer", forms[4].last["text"]
      # FR-007: the progress post, both rewrites and the answer carry their text as a markdown block.
      [ 0, 2, 3, 4 ].each do |i|
        assert_equal [ { "type" => "markdown", "text" => forms[i].last["text"] } ], JSON.parse(forms[i].last["blocks"])
      end
      assert_equal({ "channel" => "CH1", "ts" => "P1" }, forms[5].last)
    end

    should "send the leader's progress to Discord's POST, PATCH and DELETE (SF-007)" do
      adapter, message = discord_setup
      http = FakeHttp.new { |request, _index| request.is_a?(Net::HTTP::Get) ? [] : { "id" => "P1" } }
      adapter.stubs(:build_http).returns(http)

      adapter.handler.handle(message)

      writes = http.requests.reject { |request| request.is_a?(Net::HTTP::Get) }
      assert_equal [ Net::HTTP::Post, Net::HTTP::Put, Net::HTTP::Patch, Net::HTTP::Patch, Net::HTTP::Post,
                     Net::HTTP::Delete ], writes.map(&:class)
      bodies = writes.map { |request| request.body && JSON.parse(request.body) }
      assert_equal @planning, bodies[0]["content"]
      assert_equal "/api/v10/channels/T1/messages/P1/reactions/%E2%8F%B3/@me", writes[1].path
      assert_equal "#{@planning}\n- Reading the issue...", bodies[2]["content"]
      assert_equal "#{@planning}\n- Reading the issue...\n#{@final}", bodies[3]["content"]
      assert_equal "final answer", bodies[4]["content"]
      assert_equal "/api/v10/channels/T1/messages/P1", writes.last.path
    end

    context "when the progress message cannot be shown (US3, FR-006)" do
      setup do
        RedmineAiHelper::ChatChannel::ProgressReporter.any_instance.stubs(:ai_helper_logger)
                                                      .returns(stub_everything("logger"))
      end

      # operation => the Slack API path that fails for the progress message
      { "post" => "/api/chat.postMessage", "reaction" => "/api/reactions.add", "update" => "/api/chat.update",
        "delete" => "/api/chat.delete" }.each do |name, path|
        should "Slack: deliver the final answer when the progress #{name} fails" do
          adapter, message = slack_setup
          posts = 0
          http = FakeHttp.new do |request, _index|
            posts += 1 if request.path == "/api/chat.postMessage"
            # The first postMessage is the progress post, the second is the answer.
            failing = request.path == path && (path != "/api/chat.postMessage" || posts == 1)
            failing ? { "ok" => false, "error" => "boom" } : { "ok" => true, "ts" => "P1", "messages" => [] }
          end
          adapter.stubs(:build_http).returns(http)

          adapter.handler.handle(message)

          assert_includes http.requests.map(&:path), path
          assert_includes slack_forms(http).map { |_path, form| form["text"] }, "final answer"
          assert_equal "final answer", stored_answer("slack", "CH1:1.000001")
        end
      end

      { "post" => [ Net::HTTP::Post, 1 ], "reaction" => [ Net::HTTP::Put, nil ], "update" => [ Net::HTTP::Patch, nil ],
        "delete" => [ Net::HTTP::Delete, nil ] }.each do |name, (klass, nth)|
        should "Discord: deliver the final answer when the progress #{name} fails" do
          adapter, message = discord_setup
          posts = 0
          http = FakeHttp.new do |request, _index|
            posts += 1 if request.is_a?(Net::HTTP::Post)
            failing = request.is_a?(klass) && (nth.nil? || posts == nth)
            if request.is_a?(Net::HTTP::Get)
              []
            else
              failing ? nil : { "id" => "P1" }
            end
          end
          adapter.stubs(:build_http).returns(http)

          adapter.handler.handle(message)

          assert(http.requests.any? { |request| request.is_a?(klass) })
          contents = http.requests.map { |request| request.body && JSON.parse(request.body)["content"] }
          assert_includes contents, "final answer"
          assert_equal "final answer", stored_answer("discord", "CH1:T1")
        end
      end
    end
  end

  context "with a failing Langfuse send" do
    setup do
      @log = enable_langfuse(response: :gone, batch_size: 100)
      RedmineAiHelper::Agents::LeaderAgent.any_instance.stubs(:perform_user_request).returns("the answer")
    end

    teardown do
      restore_langfuse
    end

    should "reply to the thread with the answer and no error text" do
      @handler.handle(incoming)

      assert_equal [ "the answer" ], @adapter.sent_messages.pluck(:text)
      assert_equal 1, @log.errors.size
    end
  end

  private

  def assistant_message(content)
    AiHelperMessage.new(role: "assistant", content: content)
  end
end
