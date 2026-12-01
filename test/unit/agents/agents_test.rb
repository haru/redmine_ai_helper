require File.expand_path("../../../test_helper", __FILE__)

class AgentsTest < ActiveSupport::TestCase
  context "BoardAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::BoardAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::BoardTools, RedmineAiHelper::Tools::FileTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      expected = RedmineAiHelper::Tools::BoardTools.tool_classes +
                 RedmineAiHelper::Tools::FileTools.tool_classes

      assert_equal expected, @agent.available_tool_classes
    end
  end

  context "IssueReadAgent" do
    setup do
      # The backstory reads the project's issue properties, which requires the
      # ai_helper module on that project.
      Project.find(1).enable_module!(:ai_helper)
      @previous_user = User.current
      User.current = User.find(1)
      @agent = RedmineAiHelper::Agents::IssueReadAgent.new({ project: Project.find(1) })
    end

    teardown do
      User.current = @previous_user
    end

    should "return correct tool providers" do
      expected = [
        RedmineAiHelper::Tools::IssueTools,
        RedmineAiHelper::Tools::ProjectTools,
        RedmineAiHelper::Tools::UserTools,
        RedmineAiHelper::Tools::IssueSearchTools,
        RedmineAiHelper::Tools::FileTools
      ]

      assert_equal expected, @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      expected = RedmineAiHelper::Tools::IssueTools.tool_classes +
                 RedmineAiHelper::Tools::ProjectTools.tool_classes +
                 RedmineAiHelper::Tools::UserTools.tool_classes +
                 RedmineAiHelper::Tools::IssueSearchTools.tool_classes +
                 RedmineAiHelper::Tools::FileTools.tool_classes

      assert_equal expected, @agent.available_tool_classes
    end

    should "return correct backstory" do
      assert_includes @agent.backstory, "You are a read-only issue agent for the RedmineAIHelper plugin"
    end
  end

  context "IssueWriteAgent" do
    setup do
      # The backstory reads the project's issue properties, which requires the
      # ai_helper module on that project.
      Project.find(1).enable_module!(:ai_helper)
      @previous_user = User.current
      User.current = User.find(1)
      @agent = RedmineAiHelper::Agents::IssueWriteAgent.new({ project: Project.find(1) })
    end

    teardown do
      User.current = @previous_user
    end

    should "return correct tool providers" do
      expected = [
        RedmineAiHelper::Tools::IssueTools,
        RedmineAiHelper::Tools::IssueUpdateTools,
        RedmineAiHelper::Tools::ProjectTools,
        RedmineAiHelper::Tools::UserTools
      ]

      assert_equal expected, @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      expected = RedmineAiHelper::Tools::IssueTools.tool_classes +
                 RedmineAiHelper::Tools::IssueUpdateTools.tool_classes +
                 RedmineAiHelper::Tools::ProjectTools.tool_classes +
                 RedmineAiHelper::Tools::UserTools.tool_classes

      assert_equal expected, @agent.available_tool_classes
    end

    should "return correct backstory" do
      assert_includes @agent.backstory, "You are the issue update agent of the RedmineAIHelper plugin"
    end
  end

  context "RepositoryAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::RepositoryAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::RepositoryTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      assert_equal RedmineAiHelper::Tools::RepositoryTools.tool_classes, @agent.available_tool_classes
    end
  end

  context "SystemAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::SystemAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::SystemTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      assert_equal RedmineAiHelper::Tools::SystemTools.tool_classes, @agent.available_tool_classes
    end
  end

  context "UserAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::UserAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::UserTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      assert_equal RedmineAiHelper::Tools::UserTools.tool_classes, @agent.available_tool_classes
    end
  end

  context "ProjectAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::ProjectAgent.new
    end

    should "return correct tool providers" do
      expected = [
        RedmineAiHelper::Tools::ProjectTools, RedmineAiHelper::Tools::ProjectWriteTools,
        RedmineAiHelper::Tools::MemberTools, RedmineAiHelper::Tools::CategoryTools,
        RedmineAiHelper::Tools::TimeEntryTools
      ]
      assert_equal expected, @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      assert_equal @agent.available_tool_providers.flat_map(&:tool_classes), @agent.available_tool_classes
    end
  end

  context "WikiAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::WikiAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::WikiTools, RedmineAiHelper::Tools::WikiWriteTools, RedmineAiHelper::Tools::FileTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      expected = RedmineAiHelper::Tools::WikiTools.tool_classes +
                 RedmineAiHelper::Tools::WikiWriteTools.tool_classes +
                 RedmineAiHelper::Tools::FileTools.tool_classes

      assert_equal expected, @agent.available_tool_classes
    end
  end

  context "VersionAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::VersionAgent.new
    end

    should "return correct tool providers" do
      assert_equal [ RedmineAiHelper::Tools::VersionTools, RedmineAiHelper::Tools::VersionWriteTools ], @agent.available_tool_providers
    end

    should "return correct tool classes derived from providers" do
      expected = RedmineAiHelper::Tools::VersionTools.tool_classes + RedmineAiHelper::Tools::VersionWriteTools.tool_classes
      assert_equal expected, @agent.available_tool_classes
    end

    should "mention the version write tools in the backstory" do
      backstory = @agent.backstory

      assert_includes backstory, "create_version"
      assert_includes backstory, "capable_version_props"
      assert_includes backstory, "update_version"
      assert_includes backstory, "delete_version"
    end

    should "exclude the version write tools in read-only mode" do
      AiHelperSetting.stubs(:read_only_mode?).returns(true)
      names = @agent.available_tool_classes.map { |c| c.name.split("::").last.underscore }

      %w[create_version update_version delete_version].each { |n| assert_not_includes names, n }
      %w[list_versions version_info capable_version_props].each { |n| assert_includes names, n }
    end
  end

  context "McpAgent" do
    setup do
      @agent = RedmineAiHelper::Agents::McpAgent.new
    end

    should "return correct role" do
      assert_equal "mcp_agent", @agent.role
    end

    should "return backstory" do
      backstory = @agent.backstory

      assert_not_nil backstory
      assert_kind_of String, backstory
    end

    should "be disabled by default" do
      assert_equal false, @agent.enabled?
    end
  end

  context "edge cases" do
    should "handle tool schema with missing name or description" do
      # Create a test class with incomplete tool schemas
      test_class = Class.new(RedmineAiHelper::BaseAgent) do
        define_method :available_tools do
          [
            { function: { name: "tool_without_desc" } },
            { function: { description: "Description without name" } },
            { function: {} }
          ]
        end

        define_method :backstory do
          tools_list = available_tools
          tools_info = ""

          if tools_list.is_a?(Array) && !tools_list.empty?
            tools_list.each do |tool|
              if tool.is_a?(Hash) && tool.dig(:function, :name) && tool.dig(:function, :description)
                function_name = tool.dig(:function, :name)
                description = tool.dig(:function, :description)
                tools_info += "- **#{function_name}**: #{description}\n"
              end
            end
          else
            tools_info = "- No tools available\n"
          end

          if tools_info.empty?
            tools_info = "- No valid tools found\n"
          end

          "I am an AI agent specialized in using the test_server MCP server.\n" \
          "I have access to the following tools:\n" \
          "#{tools_info}\n" \
          "I can help you with tasks that require interaction with test_server services."
        end
      end

      agent = test_class.new
      backstory = agent.backstory

      # Should still generate backstory without crashing
      assert_includes backstory, "I am an AI agent specialized in using the test_server MCP server"
      assert_includes backstory, "I have access to the following tools:"
      # Should handle missing data gracefully
      assert_includes backstory, "- No valid tools found"
    end
  end
end
