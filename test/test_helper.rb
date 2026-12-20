# Load the Redmine helper

require "simplecov"
require "simplecov-cobertura"

SimpleCov.formatter = SimpleCov::Formatter::MultiFormatter.new([
  SimpleCov::Formatter::CoberturaFormatter,
  SimpleCov::Formatter::HTMLFormatter
  # Coveralls::SimpleCov::Formatter
])

SimpleCov.start do
  root File.expand_path(File.dirname(__FILE__) + "/..")
  add_filter "/test/"
  add_filter "lib/tasks"

  add_group "Controllers", "app/controllers"
  add_group "Models", "app/models"
  add_group "Helpers", "app/helpers"

  add_group "Plugin Features", "lib/redmine_ai_helper"
end

require File.expand_path(File.dirname(__FILE__) + "/../../../test/test_helper")

ActiveSupport::TestCase.parallelize(workers: 1)

# Redmine 6.1-stable and older lack the locale-leak fix from redmine#44116, so
# a test that changes I18n.locale (e.g. a controller test exercising a
# Japanese-language user) can bleed into later tests run by the same worker.
# Reset it here so plugin test order stays independent of core's fix.
ActiveSupport::TestCase.setup do
  ::I18n.locale = ::I18n.default_locale # rubocop:disable Rails/I18nLocaleAssignment
end

if defined?(Rails::TestUnitReporter) && Rails::TestUnitReporter.respond_to?(:executable) && !Rails::TestUnitReporter.method_defined?(:executable)
  Rails::TestUnitReporter.class_eval do
    def format_rerun_snippet(result)
      location, line =
        if result.respond_to?(:source_location)
          result.source_location
        else
          result.method(result.name).source_location
        end

      "#{self.class.executable} #{relative_path_for(location)}:#{line}"
    end
  end
end

# max_tokens form inputs that both saving a profile and the connection test reject.
INVALID_MAX_TOKENS_INPUTS = [ "0", "-5", "1.9", "abc", "12abc" ].freeze

# Assertions shared by the LLM provider tests.
module ProviderTestAssertions
  # Asserts that the provider sends a split system prompt as one system message
  # with the two parts joined and no cache marker.
  # @param provider [RedmineAiHelper::LlmClient::BaseProvider] the provider under test
  def assert_single_uncached_system_message(provider)
    instructions = RedmineAiHelper::LlmClient::Instructions.new(fixed: "FIXED", variable: "VARIABLE")
    chat = provider.create_chat(instructions: instructions)
    system_messages = chat.messages.select { |m| m.role == :system }

    assert_equal 1, system_messages.size
    assert_equal "FIXED\n\nVARIABLE", system_messages.first.content
    assert_equal false, system_messages.first.cache_until_here?
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProviderTestAssertions }

# Stubs the chat creation of a provider for the provider tests.
module ProviderChatStubHelper
  # Makes the provider build a context that returns a mock chat.
  # @param provider [RedmineAiHelper::LlmClient::BaseProvider] the provider under test
  # @param chat_args [Hash] the arguments context.chat must receive
  # @return [Mocha::Mock] the mock chat
  def stub_provider_chat(provider, **chat_args)
    chat = mock("RubyLLM::Chat")
    context = mock("RubyLLM::Context")
    context.expects(:chat).with(**chat_args).returns(chat)
    provider.expects(:build_context).returns(context)
    chat
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProviderChatStubHelper }

# Captures the HTTP requests RubyLLM would send.
module ProviderRequestCapture
  # Raised to stop a request after its URL has been captured.
  class Stopped < StandardError; end

  # Captures the destination and body of every HTTP request the block makes.
  # Each request is stopped at Faraday::Connection#run_request, the outermost
  # HTTP boundary of a RubyLLM request, so no real HTTP call happens.
  # @param base_uri [String] the base URL the endpoint's connection is built
  #   from; request URLs are joined onto it the way Faraday does
  # @yield the code that makes the requests
  # @return [Array<Hash>] one { url:, body: } entry per request, in order;
  #   body is the request body as passed to Faraday (a Hash for JSON requests)
  def capture_http_requests(base_uri)
    requests = []
    joiner = Faraday::Connection.new(base_uri)
    Faraday::Connection.any_instance.stubs(:run_request).with do |_method, url, body, _headers|
      requests << { url: joiner.build_exclusive_url(url).to_s, body: body }
      raise Stopped
    end
    yield
    requests
  ensure
    Faraday::Connection.any_instance.unstub(:run_request)
  end

  # Returns the URLs of the HTTP requests a block makes. Every request is
  # stopped after capture, so the block is expected to raise Stopped.
  # @param base_uri [String] see capture_http_requests
  # @yield the code that makes the requests
  # @return [Array<String>] the captured request URLs, in order
  def captured_request_urls(base_uri, &block)
    capture_http_requests(base_uri) { assert_raise(Stopped, &block) }.map { |request| request[:url] }
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProviderRequestCapture }

# Renders LLM request payloads for the provider tests.
module ProviderPayloadHelper
  # Renders the request payload with the protocol the chat itself carries.
  # payload_for_chat uses provider.protocol_for(chat.model), which ignores the
  # per-chat protocol override, so this is needed to check OpenAI-compatible
  # requests whose protocol the profile chose.
  # @param chat [RubyLLM::Chat] the configured chat
  # @return [Hash] the request payload
  def rendered_payload(chat)
    chat.render
  end

  # Renders the request payload the chat's protocol would send.
  # Calls RubyLLM internals (protocol_for / render_payload) on purpose, to check
  # the actual wire format; update this helper when upgrading RubyLLM.
  # @param chat [RubyLLM::Chat] the configured chat
  # @return [Hash] the request payload
  def payload_for_chat(chat)
    chat.provider.protocol_for(chat.model).new(chat.provider, chat.model).send(
      :render_payload,
      chat.messages,
      tools: chat.tools,
      temperature: chat.temperature,
      model: chat.model,
      caching: chat.caching,
      schema: chat.schema,
      max_output_tokens: chat.max_output_tokens
    )
  end

  # Asserts that the payload carries no output token cap under any of the names
  # RubyLLM uses, including Gemini's nested generationConfig.
  # @param payload [Hash] a payload from #payload_for_chat
  def assert_no_output_cap(payload)
    assert_kind_of Hash, payload
    assert_predicate payload, :present?, "expected a rendered payload"
    [ payload, payload[:generationConfig] || payload["generationConfig"] || {} ].each do |hash|
      %w[max_tokens max_completion_tokens max_output_tokens maxOutputTokens].each do |field|
        assert_not hash.key?(field.to_sym), "unexpected #{field}"
        assert_not hash.key?(field), "unexpected #{field}"
      end
    end
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProviderPayloadHelper }

# Assertions for tools that return a user-caused failure as { error: message }.
module ToolResultAssertions
  # Runs the block and asserts that the tool returned an error result instead of raising.
  # @yield the tool call
  # @return [String] the error message
  def assert_tool_error
    result = yield
    assert_kind_of Hash, result
    assert_kind_of String, result[:error], "expected an error result, got #{result.inspect}"
    result[:error]
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ToolResultAssertions }

# Every permission of the ai_helper module. Written out by hand rather than read
# from Redmine::AccessControl, so tests do not mirror the implementation.
AI_HELPER_PERMISSIONS = %i[
  view_ai_helper settings_ai_helper delete_ai_helper_health_reports
  edit_ai_helper_health_reports manage_ai_helper_global_custom_commands
].freeze

# Creates non-admin project members for the permission tests.
module ProjectMemberTestHelper
  # Creates a user who is a member of the project through a new role that has
  # the base AI Helper permissions plus the given ones.
  # @param permissions [Array<Symbol>] permissions added to the base ones
  # @param project [Project] the project the user joins
  # @param add_issue_tracker_ids [Array<Integer>, nil] limits add_issues to these
  #   trackers; nil leaves it unrestricted
  # @param issues_visibility [String, nil] the role's issues visibility ("all", "default",
  #   "own"); nil keeps Role's default
  # @param users_visibility [String, nil] the role's users visibility ("all",
  #   "members_of_visible_projects"); nil keeps Role's default
  # @param user [User, nil] the user to add; a new user when omitted
  # @return [Array(User, Role)] the new member and the role
  def create_project_member(permissions, project: Project.find(1), add_issue_tracker_ids: nil, issues_visibility: nil, users_visibility: nil, user: nil)
    role = Role.new(name: "Test role #{SecureRandom.hex(4)}", permissions: %i[view_ai_helper view_issues] + permissions)
    role.set_permission_trackers(:add_issues, add_issue_tracker_ids) if add_issue_tracker_ids
    role.issues_visibility = issues_visibility if issues_visibility
    role.users_visibility = users_visibility if users_visibility
    role.save!
    user ||= User.generate!
    Member.create!(principal: user, project: project, roles: [ role ])
    [ user, role ]
  end

  # Like {#create_project_member}, and also makes the member +User.current+. The user is loaded
  # again so that no permission cached on the created object is used.
  # @param permissions [Array<Symbol>] permissions added to the base ones
  # @param options [Hash] the keywords of {#create_project_member}
  # @return [Array(User, Role)] the new member and the role
  def login_as_project_member(permissions, **options)
    user, role = create_project_member(permissions, **options)
    User.current = User.find(user.id)
    [ user, role ]
  end

  # Makes a user a member of the project through a new role that holds exactly
  # the given permissions, with no stubbing of allowed_to?. Unlike
  # {#create_project_member} it adds no base permissions, so a test can show that
  # a check fails when one is missing.
  # @param permissions [Array<Symbol>] the permissions of the new role
  # @param project [Project] the project the user joins
  # @param user [User] the user to add; a new user by default
  # @return [Array(User, Role)] the member and the role
  def create_member_with_exact_permissions(permissions, project:, user: User.generate!)
    role = Role.create!(name: "Exact role #{SecureRandom.hex(4)}", permissions: permissions)
    Member.create!(principal: user, project: project, roles: [ role ])
    [ user, role ]
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProjectMemberTestHelper }

# Readers and assertions for the text layer of an rbpdf PDF, shared by the
# health report PDF export tests. rbpdf writes every drawn text run into a
# content stream as a "BT x y Td ... [(text)] TJ" operation, so the runs give
# the drawn text with its position. Plain text extraction alone cannot tell a
# drawn table cell from a Markdown table line printed as text — both reach the
# text layer — which is why the run-level view exists.
module PdfTextAssertions
  # The body shared by the PDF table export tests: a 3-column and a 2-column
  # Markdown table separated by a blank line.
  TWO_TABLES_BODY = "| a | b | c |\n|---|---|---|\n| 1 | 2 | 3 |\n\n| x | y |\n|---|---|\n| 4 | 5 |\n"

  # One drawn text run: x and y in PDF points and the unescaped run text.
  # rbpdf writes multibyte runs as UTF-16BE, whose NUL padding bytes
  # {PdfTextAssertions.streams} already removes.
  Run = Data.define(:x, :y, :text)

  # One text-showing operation: the x, y of its "BT x y Td" positioning and
  # the content of its first string literal — rbpdf writes the run as
  # "[(text)] TJ", so the pattern takes what sits between "[(" and ")]" and
  # may carry escaped parentheses.
  RUN_PATTERN = /BT\s+(-?[\d.]+)\s+(-?[\d.]+)\s+Td.*?\[\(((?:[^\]\\]|\\.)*)\)\]\s*TJ/m

  module_function

  # Inflate the content streams of a PDF and return their concatenated text.
  # @param pdf [String] the PDF byte string
  # @return [String]
  def streams(pdf)
    pdf.b.scan(/stream\r?\n(.*?)endstream/m).map do |(data)|
      begin
        Zlib::Inflate.inflate(data)
      rescue Zlib::Error
        data
      end
    end.join.delete("\x00")
  end

  # The plain text of a PDF, with the parenthesis escapes removed.
  # @param pdf [String] the PDF byte string
  # @return [String]
  def pdf_text(pdf)
    streams(pdf).gsub(/\\([()])/, '\1')
  end

  # The drawn text runs of a PDF, in stream order.
  # @param pdf [String] the PDF byte string
  # @return [Array<PdfTextAssertions::Run>]
  def pdf_text_runs(pdf)
    streams(pdf).scan(RUN_PATTERN).map do |x, y, raw|
      Run.new(x.to_f, y.to_f, raw.gsub(/\\([()\\])/, '\1'))
    end
  end
end

module PdfTableAssertions
  # Assert that the PDF draws {PdfTextAssertions::TWO_TABLES_BODY} as two real
  # tables: every cell is in the text layer, each table's header cells share
  # one row, the two tables are drawn as two (a merged 5-column table would
  # put all five header cells on one row), the column boundaries differ, and
  # no Markdown table line reached the text layer (the pre-079 bug printed
  # "| a | b | c |" as plain text).
  # @param pdf [String] the PDF byte string
  # @return [void]
  def assert_pdf_draws_two_tables(pdf)
    runs = PdfTextAssertions.pdf_text_runs(pdf)
    assert_operator runs.size, :>=, 10, "the ten table cells must be in the PDF text layer"

    pipe_runs = runs.select { |run| run.text.start_with?("|") || run.text.include?("|---") }
    assert_empty pipe_runs, "a Markdown table line reached the text layer"

    missing = %w[a b c x y 1 2 3 4 5] - runs.map(&:text)
    assert_empty missing, "table cells missing from the PDF text layer"

    first_header_y = header_row_y(runs, %w[a b c])
    second_header_y = header_row_y(runs, %w[x y])
    assert_not_equal first_header_y, second_header_y, "the two tables must be drawn as two tables"

    x_of_three_column = runs.find { |run| run.text == "b" }.x
    x_of_two_column = runs.find { |run| run.text == "y" }.x
    assert_not_in_delta x_of_three_column, x_of_two_column, 0.5,
                        "the 3-column and the 2-column table must have different column boundaries"
  end

  private

  # The one y coordinate shared by the given header cells.
  # @param runs [Array<PdfTextAssertions::Run>]
  # @param texts [Array<String>] the header cell texts of one table
  # @return [Float]
  def header_row_y(runs, texts)
    ys = runs.select { |run| texts.include?(run.text) }.map(&:y).uniq
    assert_equal 1, ys.size, "the header cells #{texts.inspect} must share one row"
    ys.first
  end
end

ActiveSupport.on_load(:active_support_test_case) do
  include PdfTextAssertions
  include PdfTableAssertions
end

# Calls list_project_activities through the MCP entry point.
module ProjectActivitiesMcpTestHelper
  # Enables the ai_helper module on a project.
  # @param project_id [Integer] the project
  # @return [EnabledModule] the created module record
  def enable_ai_helper_module(project_id = 1)
    EnabledModule.create!(project_id: project_id, name: "ai_helper")
  end

  # Lists the time entry activities of project 1 for 2007 through the MCP adapter.
  # @return [Hash] the raw MCP tool result
  def call_list_project_activities_via_mcp
    klass = RedmineAiHelper::Tools::ProjectTools.tool_classes.find { |c| c.name.end_with?("::ListProjectActivities") }
    RedmineAiHelper::Mcp::ToolAdapter.call_ruby_tool(
      klass, { project_id: 1, event_types: [ "time_entries" ], start_date: "2007-01-01", end_date: "2008-01-01" }
    )
  end

  # Like {#call_list_project_activities_via_mcp}, but asserts success and parses the result.
  # @return [Array<Hash>] the activities of the JSON payload
  def list_project_activities_via_mcp
    result = call_list_project_activities_via_mcp

    assert_equal false, result[:isError], result[:content][0][:text]
    JSON.parse(result[:content][0][:text])["value"]["activities"]
  end
end
ActiveSupport.on_load(:active_support_test_case) { include ProjectActivitiesMcpTestHelper }

require File.expand_path(File.dirname(__FILE__) + "/model_factory")

# Load model_factory.rb from the same folder as this file
require_relative "./model_factory"

AiHelperModelProfile.delete_all
profile = AiHelperModelProfile.create!(
  name: "Test Profile",
  llm_type: "OpenAI",
  llm_model: "gpt-3.5-turbo",
  access_key: "test_key",
  organization_id: "test_org_id",
  base_uri: "https://api.openai.com/v1"
)

setting = AiHelperSetting.find_or_create
setting.model_profile_id = profile.id
setting.additional_instructions = "This is a test system prompt."
setting.save!

require_relative "support/connection_errors"

module RedmineAiHelper
  module TestSupport
    # Makes a real Langfuse client fail (or succeed) at the HTTP boundary, so
    # the gem's own send path runs (specs/103 research.md R-008).
    module LangfuseSendFailures
      # Every Langfuse.configuration field a test can change, directly or
      # through LangfuseWrapper#initialize.
      LANGFUSE_CONFIG_FIELDS = %i[public_key secret_key host debug batch_size].freeze

      # Registers #restore_langfuse as a teardown of the including test case.
      # @param base [Class] the test case class
      def self.included(base)
        base.teardown(:restore_langfuse)
      end

      # Stands in for the plugin logger of LangfuseWrapper and keeps the error lines.
      class ErrorLog
        attr_reader :errors

        def initialize
          @errors = []
        end

        def error(message)
          errors << message
        end
      end

      # The requests the Langfuse client sent since the last stub_langfuse_http.
      attr_reader :langfuse_requests

      # Configures Langfuse, turns the wrapper on (it is off in the test
      # environment), stops the client's periodic flush thread (it would drain
      # the queue at any moment) and stubs the HTTP request of the client.
      # @param response [Symbol, String, Exception, Class] see #stub_langfuse_http
      # @param batch_size [Integer] the number of queued events that triggers a send
      # @param endpoint [String] the configured Langfuse endpoint
      # @return [ErrorLog] receives the wrapper's error lines
      def enable_langfuse(response: :gone, batch_size: 1, endpoint: "http://langfuse.test")
        @saved_langfuse_config ||= LANGFUSE_CONFIG_FIELDS.index_with { |field| Langfuse.configuration.public_send(field) }
        Langfuse::Client.instance.flush_thread&.kill&.join
        Langfuse::Client.instance.events.clear
        RedmineAiHelper::Util::ConfigFile.stubs(:load_config).returns(
          { langfuse: { public_key: "pk-test", secret_key: "sk-test", endpoint: endpoint } }
        )
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.any_instance.stubs(:enabled?).returns(true)
        log = ErrorLog.new
        RedmineAiHelper::LangfuseUtil::LangfuseWrapper.any_instance.stubs(:ai_helper_logger).returns(log)
        Langfuse.configuration.batch_size = batch_size
        stub_langfuse_http(response)
        log
      end

      # Sets how the Langfuse server answers from now on and restarts the
      # request count.
      # @param response [Symbol, String, Exception, Class] :gone (410),
      #   :success (200), a String (200 with that body) or an exception to raise
      def stub_langfuse_http(response)
        requests = (@langfuse_requests = [])
        expectation = Net::HTTP.any_instance.stubs(:request).with do |request|
          requests << request
          true
        end
        case response
        when :gone then expectation.returns(Net::HTTPGone.new("1.1", "410", "Gone"))
        when :success then expectation.returns(langfuse_ok_response("{}"))
        when String then expectation.returns(langfuse_ok_response(response))
        when Exception then expectation.raises(response)
        when Class
          raise ArgumentError, "not an exception class: #{response}" unless response <= Exception

          expectation.raises(response)
        else raise ArgumentError, "unknown Langfuse response: #{response.inspect}"
        end
      end

      # Restores the Langfuse configuration and drops the queued events. Runs as
      # a teardown of every including test case (see .included).
      def restore_langfuse
        return unless @saved_langfuse_config

        @saved_langfuse_config.each { |field, value| Langfuse.configuration.public_send("#{field}=", value) }
        Langfuse::Client.instance.events.clear
        @saved_langfuse_config = nil
      end

      private

      def langfuse_ok_response(body)
        response = Net::HTTPOK.new("1.1", "200", "OK")
        response.stubs(:body).returns(body)
        response
      end
    end
  end
end

# Helpers for the issue content analysis (journal note order) tests.
module IssueContentAnalysisHelper
  # Creates a journal with a note on an issue.
  # @param issue [Issue] the issue to add the journal to
  # @param notes [String] the note text
  # @param created_on [Time] the creation time
  # @return [Journal] the created journal
  def create_journal_note(issue, notes, created_on)
    Journal.create!(journalized: issue, user: User.find(1), notes: notes, created_on: created_on)
  end

  # Stubs the LLM call of the analyzer and captures the prompt it receives.
  # @return [Hash] a hash whose :prompt key holds the captured prompt after the call
  def capture_issue_content_analysis_prompt
    captured = {}
    valid_response = { "summary" => "Order check summary.", "keywords" => [] }.to_json
    RedmineAiHelper::Vector::IssueContentAnalyzer.any_instance.stubs(:call_llm).with { |messages, **_opts|
      captured[:prompt] = messages.first[:content]
      true
    }.returns(valid_response)
    captured
  end
end
ActiveSupport.on_load(:active_support_test_case) { include IssueContentAnalysisHelper }

# Fixtures for the issue data visibility tests: private notes, role-restricted
# custom fields, time entries and revisions.
module IssueVisibilityTestHelper
  # Creates a journal with a note, optionally private.
  # @param issue [Issue] the issue to add the journal to
  # @param notes [String] the note text
  # @param user [User] the journal author
  # @param private_notes [Boolean] whether the note is private
  # @return [Journal] the created journal
  def create_issue_note(issue, notes, user: User.find(1), private_notes: false)
    Journal.create!(journalized: issue, user: user, notes: notes, private_notes: private_notes, created_on: Time.current)
  end

  # Creates one private note by another user and one by the viewer on an issue.
  # @param issue [Issue] the issue to add the notes to
  # @param viewer [User] the author of the "own" note
  # @param prefix [String] a marker that starts both note texts ("<prefix> foreign", "<prefix> own")
  # @param author [User] the author of the "foreign" note
  # @return [Array(Journal, Journal)] the foreign and the own journal
  def create_private_note_pair(issue, viewer, prefix, author: User.find(2))
    [ create_issue_note(issue, "#{prefix} foreign", user: author, private_notes: true),
      create_issue_note(issue, "#{prefix} own", user: viewer, private_notes: true) ]
  end

  # Creates an issue custom field visible only to the given roles.
  # @param roles [Array<Role>] the roles that can see the field
  # @param project [Project] the project the field is enabled for
  # @param tracker [Tracker] the tracker the field is enabled for
  # @return [IssueCustomField] the created field
  def create_role_restricted_issue_custom_field(roles, project: Project.find(1), tracker: Tracker.find(1))
    IssueCustomField.create!(
      name: "Restricted #{SecureRandom.hex(4)}", field_format: "string", is_for_all: false,
      visible: false, role_ids: roles.map(&:id), project_ids: [ project.id ], tracker_ids: [ tracker.id ]
    )
  end

  # Creates a time entry on an issue.
  # @param issue [Issue] the issue the time is spent on
  # @param hours [Numeric] the spent hours
  # @return [TimeEntry] the created entry
  def create_issue_time_entry(issue, hours: 2.5)
    TimeEntry.create!(project: issue.project, issue: issue, user: User.find(2), hours: hours,
                      spent_on: Time.zone.today, activity: TimeEntryActivity.first!)
  end
end
ActiveSupport.on_load(:active_support_test_case) { include IssueVisibilityTestHelper }

# Runs a block as if Redmine were deployed under a subdirectory such as
# "/redmine": it sets both Redmine::Utils.relative_url_root and the route
# helpers' script_name, and puts both back exactly as they were (a nil root
# stays nil, an absent script_name key stays absent) when the block ends,
# even on error. The script_name is restored even if restoring the root raises.
module RelativeUrlRootTestHelper
  # @param prefix [String] the subdirectory prefix; must start with "/" and not end with "/"
  # @yield the code to run under the prefix
  # @return [Object] the block's value
  # @raise [ArgumentError] when prefix is not such a String
  def with_relative_url_root(prefix)
    unless prefix.is_a?(String) && prefix.start_with?("/") && !prefix.end_with?("/")
      raise ArgumentError, "prefix must be a String starting with '/' and not ending with '/', got #{prefix.inspect}"
    end

    route_options = Rails.application.routes.default_url_options
    original_root = ActionController::Base.relative_url_root
    had_script_name = route_options.key?(:script_name)
    original_script_name = route_options[:script_name]
    begin
      Redmine::Utils.relative_url_root = prefix
      route_options[:script_name] = prefix
      yield
    ensure
      begin
        Redmine::Utils.relative_url_root = original_root
      ensure
        had_script_name ? route_options[:script_name] = original_script_name : route_options.delete(:script_name)
      end
    end
  end
end
ActiveSupport.on_load(:active_support_test_case) { include RelativeUrlRootTestHelper }
