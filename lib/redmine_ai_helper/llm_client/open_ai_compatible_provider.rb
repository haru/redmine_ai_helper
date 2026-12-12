# frozen_string_literal: true

require_relative "base_provider"

module RedmineAiHelper
  module LlmClient
    # OpenAiCompatibleProvider configures RubyLLM for OpenAI-compatible LLM endpoints.
    class OpenAiCompatibleProvider < RedmineAiHelper::LlmClient::BaseProvider
      # Create a RubyLLM::Chat instance for OpenAI-compatible endpoints.
      # Overrides base class to use provider: :openai and assume_model_exists: true.
      # @param instructions [String, Instructions, nil] system prompt
      # @param tools [Array<Class>] tool classes to attach
      # @param schema [Hash, nil] Unused: OpenAI-compatible providers have no
      #   provider slug, so native structured output is never selected (the
      #   keyword is accepted only for signature compatibility).
      # @return [RubyLLM::Chat]
      def create_chat(instructions: nil, tools: [], schema: nil) # rubocop:disable Lint/UnusedMethodArgument
        chat = context.chat(
          model: model_name,
          provider: :openai,
          protocol: ruby_llm_protocol,
          assume_model_exists: true
        )
        configure_chat(chat, instructions: instructions, tools: tools)
      end

      protected

      # Build a RubyLLM::Context with custom API base URL and key.
      # @return [RubyLLM::Context]
      def build_context
        profile = resolved_model_profile
        raise "Model Profile not found" unless profile
        raise "Base URI not found" unless profile.base_uri
        RubyLLM.context do |config|
          config.openai_api_key = profile.access_key
          config.openai_api_base = profile.base_uri
          config.openai_use_system_role = true
          configure_http_proxy(config)
        end
      end

      private

      # Converts the API type stored in the model profile into the protocol
      # symbol RubyLLM expects. Responses is passed explicitly, so RubyLLM's
      # automatic protocol selection never changes the endpoint.
      # @return [Symbol] the protocol for the profile's API type
      # @raise [ArgumentError] when the stored value is neither of the two
      #   API types (the profile id and the value are named in the message)
      def ruby_llm_protocol
        profile = resolved_model_profile
        case profile.api_protocol
        when AiHelperModelProfile::API_PROTOCOL_CHAT_COMPLETIONS
          :chat_completions
        when AiHelperModelProfile::API_PROTOCOL_RESPONSES
          :responses
        else
          raise ArgumentError, "Model profile #{profile.id || "(unsaved)"} has an unknown api_protocol: #{profile.api_protocol.inspect}"
        end
      end
    end
  end
end
