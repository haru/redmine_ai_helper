# frozen_string_literal: true

require "json"

module RedmineAiHelper
  module Vector
    # Analyzes issue content using an LLM to extract summary and keywords
    # for improved vector search embedding.
    class IssueContentAnalyzer
      include RedmineAiHelper::Logger
      include RedmineAiHelper::Util::AttachmentFileHelper

      # JSON schema for the output structure
      JSON_SCHEMA = {
        type: "object",
        properties: {
          summary: {
            type: "string",
            description: "A concise summary including the problem, background, cause, and solution (if any). Maximum 200 characters."
          },
          keywords: {
            type: "array",
            items: { type: "string" },
            description: "Array of 5-10 important keywords (technical terms, error messages, feature names, component names)"
          }
        },
        required: [ "summary", "keywords" ],
        additionalProperties: false
      }.freeze

      # Initialize the analyzer with an optional LLM provider.
      # @param llm_provider [Object] Optional LLM provider. If not provided, creates default from LlmProvider.
      def initialize(llm_provider: nil)
        @llm_provider = llm_provider || RedmineAiHelper::LlmProvider.get_llm_provider
      end

      # Analyze an issue and extract summary and keywords.
      # LLM API and network errors give an empty result; other errors, such as an
      # attachment that cannot be read, are raised.
      # @param issue [Issue] The issue to analyze.
      # @param viewer [User, nil] Whose view of the journal notes is analyzed. A User sees the
      #   notes Redmine shows that user; nil means no particular viewer (vector data creation)
      #   and drops every private note.
      # @return [Hash] A hash containing :summary (String) and :keywords (Array<String>).
      # @raise [EncodingError] if an Office attachment's converted text is not valid UTF-8.
      # @raise [ArgumentError] if viewer is neither a User nor nil.
      def analyze(issue, viewer:)
        native = @llm_provider.supports_structured_output?
        format_instructions = native ? "" : RedmineAiHelper::Util::StructuredOutputHelper.get_format_instructions(JSON_SCHEMA)
        prompt = build_prompt(issue, format_instructions, viewer: viewer)
        messages = [ { role: "user", content: prompt } ]
        file_paths = supported_attachment_paths(issue)
        schema_payload = native ? RedmineAiHelper::Util::StructuredOutputHelper.native_schema_payload(JSON_SCHEMA) : nil
        begin
          response = call_llm(messages, with: file_paths.presence, schema: schema_payload)
        rescue RubyLLM::Error => e
          ai_helper_logger.warn("Failed to analyze issue content of issue ##{issue.id}: #{e.class}: #{e.message}")
          return empty_result
        end
        parse_response(response, messages, with: file_paths.presence)
      end

      private

      # Select the journals whose notes the viewer may see, oldest first
      # (created_on, then id, the order of Issue#visible_journals_with_index;
      # has_many :journals defines no order).
      # @param issue [Issue] The issue whose journals are selected.
      # @param viewer [User, nil] A User sees what Redmine shows that user; nil drops every private note.
      # @return [Array<Journal>] The journals.
      def journals_for_viewer(issue, viewer)
        case viewer
        when User
          issue.visible_journals_with_index(viewer)
        when nil
          issue.journals.reorder(:created_on, :id).reject(&:private_notes?)
        else
          raise ArgumentError, "viewer must be a User or nil, got #{viewer.class}"
        end
      end

      # Build the prompt for the LLM from the issue data.
      # @param issue [Issue] The issue to build a prompt for.
      # @param format_instructions [String] The format instructions for the output.
      # @param viewer [User, nil] Whose view of the journal notes is used.
      # @return [String] The formatted prompt string.
      def build_prompt(issue, format_instructions, viewer:)
        issue_data = {
          subject: issue.subject,
          description: issue.description || "",
          journals: journals_for_viewer(issue, viewer).map { |j| j.notes.to_s }.compact_blank
        }

        template = RedmineAiHelper::Util::PromptLoader.load_template("vector/issue_content_analysis")
        template.format(
          issue: issue_data.to_json,
          format_instructions: format_instructions
        )
      end

      # Call the LLM with the given messages.
      # @param messages [Array<Hash>] The messages to send to the LLM.
      # @return [String] The text response from the LLM.
      def call_llm(messages, with: nil, schema: nil)
        chat_instance = if schema
          @llm_provider.create_chat(schema: schema)
        else
          @llm_provider.create_chat
        end

        # Add message history (all except the last message)
        messages[0..-2].each do |msg|
          chat_instance.add_message(role: msg[:role].to_sym, content: msg[:content])
        end

        # Ask with the last message, optionally passing file attachments
        last_message = messages.last
        ask_options = {}
        ask_options[:with] = with if with.present?
        response = chat_instance.ask(last_message[:content], **ask_options)
        response.content
      end

      # Parse the LLM response using StructuredOutputHelper.
      # Retries keep the original file attachments but not the native schema:
      # the retry prompt embeds the schema textually instead.
      # @param response [String] The raw response text from the LLM.
      # @param messages [Array<Hash>] The original messages for retry context.
      # @param with [Array<String>, nil] File paths attached to the original request.
      # @return [Hash] A hash containing :summary (String) and :keywords (Array<String>).
      def parse_response(response, messages, with: nil)
        return empty_result if response.nil? || (response.is_a?(String) && response.strip.empty?)

        result = RedmineAiHelper::Util::StructuredOutputHelper.parse(
          response: response,
          json_schema: JSON_SCHEMA,
          chat_method: ->(retry_messages) { call_llm(retry_messages, with: with) },
          messages: messages
        )

        {
          summary: result["summary"].to_s,
          keywords: result["keywords"].is_a?(Array) ? result["keywords"] : []
        }
      rescue StandardError => e
        ai_helper_logger.warn("Failed to parse LLM response: #{e.message}")
        empty_result
      end

      # Return an empty result structure.
      # @return [Hash] A hash with empty summary and keywords.
      def empty_result
        { summary: "", keywords: [] }
      end
    end
  end
end
