# frozen_string_literal: true

require_relative "../base_agent"

module RedmineAiHelper
  module Agents
    # VersionAgent is a specialized agent for handling Redmine version-related queries.
    class VersionAgent < RedmineAiHelper::BaseAgent
      # Get the agent's backstory
      # @return [String] The backstory prompt
      def backstory
        prompt = load_prompt("version_agent/backstory")
        content = prompt.format(root_path: root_path)
        content
      end

      # Get available RubyLLM::Tool subclasses for this agent
      # @return [Array<Class>] Array of RubyLLM::Tool subclasses
      def available_tool_providers
        [ RedmineAiHelper::Tools::VersionTools, RedmineAiHelper::Tools::VersionWriteTools ]
      end
    end
  end
end
