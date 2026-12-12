# frozen_string_literal: true

# AiHelperModelProfile model for managing AI Helper model profiles
class AiHelperModelProfile < ApplicationRecord
  include Redmine::SafeAttributes
  # Use the Chat Completions API (/chat/completions) on an OpenAI-compatible endpoint
  API_PROTOCOL_CHAT_COMPLETIONS = "chat_completions"
  # Use the Responses API (/responses) on an OpenAI-compatible endpoint
  API_PROTOCOL_RESPONSES = "responses"
  # The API types an OpenAI-compatible profile can choose, in display order
  API_PROTOCOLS = [ API_PROTOCOL_CHAT_COMPLETIONS, API_PROTOCOL_RESPONSES ].freeze

  # The attributes the connection test validates without saving, in message order
  CONNECTION_TEST_ATTRIBUTES = %i[max_tokens api_protocol].freeze

  validates :name, presence: true, uniqueness: true
  validates :llm_type, presence: true
  validates :access_key, presence: true, if: :access_key_required?
  validates :llm_model, presence: true
  validates :base_uri, presence: true, if: :base_uri_required?
  validates :base_uri, format: { with: URI::DEFAULT_PARSER.make_regexp(%w[http https]), message: l("ai_helper.model_profiles.messages.must_be_valid_url") }, if: :base_uri_required?
  validates :http_proxy, format: { with: URI::DEFAULT_PARSER.make_regexp(%w[http https]), message: l("ai_helper.model_profiles.messages.must_be_valid_url") }, allow_blank: true
  validates :temperature, numericality: { greater_than_or_equal_to: 0.0 }, allow_nil: true
  validates :max_tokens, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :api_protocol, inclusion: { in: API_PROTOCOLS }

  safe_attributes "name", "llm_type", "access_key", "organization_id", "base_uri", "http_proxy", "version", "llm_model", "temperature", "max_tokens", "prompt_caching_enabled", "api_protocol"

  before_validation :handle_gpt5_temperature

  # Runs only the max_tokens and api_protocol validators, so the connection
  # test rejects the same values with the same messages as saving does. valid?
  # is not used because it also rewrites temperature and checks the other
  # attributes. Earlier errors are cleared first, so calling it twice never
  # repeats a message.
  # @return [Array<String>] the full error messages, empty when both values are accepted
  def connection_test_errors
    errors.clear
    CONNECTION_TEST_ATTRIBUTES.each do |attribute|
      self.class.validators_on(attribute).each { |validator| validator.validate(self) }
    end
    CONNECTION_TEST_ATTRIBUTES.flat_map { |attribute| errors.full_messages_for(attribute) }
  end

  # Returns true when the API type applies to this profile. Only OpenAI-compatible
  # profiles use it; the value is stored but ignored for every other type.
  # The JavaScript in assets/javascripts/settings/ai_helper_model_profile.js
  # (handleLlmTypeChange) applies the same rule to the form.
  # @return [Boolean]
  def api_protocol_applicable?
    llm_type == RedmineAiHelper::LlmProvider::LLM_OPENAI_COMPATIBLE
  end

  # Returns the display label of an API type.
  # @param protocol [String] one of API_PROTOCOLS
  # @return [String] the localized label
  # @raise [ArgumentError] when protocol is neither of the two known values
  def self.api_protocol_label(protocol)
    case protocol
    when API_PROTOCOL_CHAT_COMPLETIONS
      l("ai_helper.model_profiles.api_protocols.chat_completions")
    when API_PROTOCOL_RESPONSES
      l("ai_helper.model_profiles.api_protocols.responses")
    else
      raise ArgumentError, "Unknown api_protocol: #{protocol.inspect}"
    end
  end

  # Returns the display label of the API type chosen on the profile.
  # @return [String] the localized label of the chosen option
  # @raise [ArgumentError] when api_protocol holds neither of the two known values
  def display_api_protocol
    self.class.api_protocol_label(api_protocol)
  end

  # Replace all characters after the 4th with *
  def masked_access_key
    return access_key if access_key.blank? || access_key.length <= 4
    masked_key = access_key.dup
    masked_key[4..-1] = "*" * (masked_key.length - 4)
    masked_key
  end

  # Returns the String which is displayed in the select box
  def display_name
    "#{name} (#{llm_type}: #{llm_model})"
  end

  # Returns true if explicit prompt caching applies to this profile.
  # Only Anthropic uses the prompt_caching_enabled setting; other providers ignore it.
  # @return [Boolean]
  def prompt_caching_active?
    llm_type == RedmineAiHelper::LlmProvider::LLM_ANTHROPIC && prompt_caching_enabled
  end

  # returns true if base_uri is required.
  def base_uri_required?
    # Check if the llm_type is OpenAICompatible
    llm_type == RedmineAiHelper::LlmProvider::LLM_OPENAI_COMPATIBLE ||
      llm_type == RedmineAiHelper::LlmProvider::LLM_AZURE_OPENAI
  end

  # returns true if access_key is required.
  def access_key_required?
    llm_type != RedmineAiHelper::LlmProvider::LLM_OPENAI_COMPATIBLE
  end

  # Returns the LLM type name for display
  def display_llm_type
    names = RedmineAiHelper::LlmProvider.option_for_select
    name = names.find { |n| n[1] == llm_type }
    name ? name[0] : ""
  end

  private

  # Handle GPT-5 series models that don't support temperature parameter
  # Automatically set temperature to 1 for these models before validation
  def handle_gpt5_temperature
    if gpt5_model_requiring_fixed_temperature?
      self.temperature = 1.0
    end
  end

  # Check if the model is a GPT-5 series model that requires temperature=1
  # Returns true for:
  # - Model name is exactly "gpt-5"
  # - Model name starts with "gpt-5-" but does not contain "chat"
  def gpt5_model_requiring_fixed_temperature?
    return false if llm_model.blank?

    model_name = llm_model.downcase.strip

    # Exact match for "gpt-5"
    return true if model_name == "gpt-5"

    # Starts with "gpt-5-" but doesn't contain "chat"
    if model_name.start_with?("gpt-5-")
      return model_name.exclude?("chat")
    end

    false
  end
end
