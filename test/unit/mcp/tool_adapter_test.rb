# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/base_tools"
require "redmine_ai_helper/mcp/tool_adapter"
require "redmine_ai_helper/tools/project_tools"

class MCPToolAdapterTest < ActiveSupport::TestCase
  fixtures :projects, :enabled_modules, :users, :trackers, :projects_trackers, :issues, :issue_statuses,
           :enumerations, :time_entries

  def setup
    @simple_tools_class = Class.new(RedmineAiHelper::BaseTools) do
      define_function :search_widgets, description: "Search for widgets by name" do
        property :name, type: "string", description: "Widget name to search", required: true
        property :limit, type: "integer", description: "Maximum results", required: false
      end

      def search_widgets(name:, limit: 10) # rubocop:disable Lint/UnusedMethodArgument
        [ { id: 1, name: name } ]
      end
    end

    @ruby_tool_class = @simple_tools_class.tool_classes.first
  end

  context "MCPToolAdapter.adapt" do
    should "return an MCP::Tool subclass" do
      mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(@ruby_tool_class)

      assert_operator mcp_tool, :<, MCP::Tool
    end

    should "map the tool name correctly" do
      mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(@ruby_tool_class)

      assert_equal "search_widgets", mcp_tool.name_value
    end

    should "map the tool description correctly" do
      mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(@ruby_tool_class)

      assert_equal "Search for widgets by name", mcp_tool.description_value
    end

    should "map the input_schema with required properties" do
      mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(@ruby_tool_class)
      schema = mcp_tool.input_schema_value.to_h

      assert_equal "object", schema[:type].to_s
      assert schema[:properties].key?(:name) || schema[:properties].key?("name"),
             "input schema should contain 'name' property"
    end

    context "call wrapping" do
      setup do
        @mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(@ruby_tool_class)
      end

      should "return isError false on success" do
        result = @mcp_tool.call(name: "gizmo")

        assert_equal false, result[:isError]
      end

      should "return content array with type text on success" do
        result = @mcp_tool.call(name: "gizmo")

        assert_kind_of Array, result[:content]
        assert_equal "text", result[:content].first[:type]
      end

      should "return JSON-encoded result in text content" do
        result = @mcp_tool.call(name: "gizmo")
        parsed = JSON.parse(result[:content].first[:text])

        assert_kind_of Array, parsed
        assert_equal "gizmo", parsed.first["name"]
      end

      should "return isError true when tool raises an exception" do
        error_tools_class = Class.new(RedmineAiHelper::BaseTools) do
          define_function :explode, description: "Always raises" do
            property :dummy, type: "string", description: "Dummy", required: false
          end

          def explode(dummy: nil) # rubocop:disable Lint/UnusedMethodArgument
            raise "Something went wrong"
          end
        end

        error_tool = error_tools_class.tool_classes.first
        mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(error_tool)
        result = mcp_tool.call

        assert_equal true, result[:isError]
        assert_includes result[:content].first[:text], "Something went wrong"
      end

      should "log the exception when tool raises" do
        error_tools_class = Class.new(RedmineAiHelper::BaseTools) do
          define_function :explode, description: "Always raises" do
            property :dummy, type: "string", description: "Dummy", required: false
          end

          def explode(dummy: nil) # rubocop:disable Lint/UnusedMethodArgument
            raise "Database is down"
          end
        end

        logger = mock("logger")
        logged = sequence("logged")
        logger.expects(:error).with { |message| message.include?("RuntimeError: Database is down") }.in_sequence(logged)
        logger.expects(:error).with { |message| message.include?("tool_adapter_test.rb") }.in_sequence(logged)
        RedmineAiHelper::Mcp::ToolAdapter.stubs(:ai_helper_logger).returns(logger)

        mcp_tool = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(error_tools_class.tool_classes.first)
        result = mcp_tool.call

        assert_equal true, result[:isError]
      end

      should "not log an error result returned by the tool" do
        error_tools_class = Class.new(RedmineAiHelper::BaseTools) do
          define_function :refuse, description: "Returns an error result" do
            property :dummy, type: "string", description: "Dummy", required: false
          end

          def refuse(dummy: nil) # rubocop:disable Lint/UnusedMethodArgument
            { error: "Permission denied" }
          end
        end

        logger = mock("logger")
        logger.expects(:error).never
        RedmineAiHelper::Mcp::ToolAdapter.stubs(:ai_helper_logger).returns(logger)

        result = RedmineAiHelper::Mcp::MCPToolAdapter.adapt(error_tools_class.tool_classes.first).call

        assert_equal true, result[:isError]
        assert_equal "Permission denied", result[:content].first[:text]
      end
    end
  end

  # Replaces the url option of TimeEntry events, as a plugin could, for the block.
  def with_time_entry_event_url(url)
    options = TimeEntry.event_options
    TimeEntry.event_options = options.merge(url: url)
    yield
  ensure
    TimeEntry.event_options = options
  end

  context "list_project_activities through the MCP entry point" do
    setup do
      enable_ai_helper_module
      User.current = User.find(1)
    end

    teardown do
      User.current = nil
    end

    should "return the time entry event_url as a path" do
      activity = list_project_activities_via_mcp.find { |a| a["id"] == 1 }

      assert_not_nil activity, "time entry 1 is not listed"
      assert_equal "/projects/ecookbook/time_entries?issue_id=1", activity["event_url"]
    end

    should "report an unusable event_url as a failed tool call" do
      with_time_entry_event_url(123) do
        result = call_list_project_activities_via_mcp

        assert_equal true, result[:isError]
        assert_includes result[:content][0][:text], "Unsupported event_url of TimeEntry"
      end
    end

    should "not expose record columns when no route matches an event_url" do
      description = Issue.find(1).description
      assert_predicate description, :present?

      with_time_entry_event_url(Proc.new { |o| { controller: "nonexistent", action: "x", issue: o.issue || Issue.find(1) } }) do
        result = call_list_project_activities_via_mcp

        assert_equal true, result[:isError]
        assert_includes result[:content][0][:text], "No route for event_url of TimeEntry"
        assert_not_includes result[:content][0][:text], description
      end
    end
  end
end
