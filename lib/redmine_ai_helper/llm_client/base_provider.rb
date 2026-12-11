# frozen_string_literal: true

require_relative "instructions"

module RedmineAiHelper
  # LLM provider implementations for different AI services.
  module LlmClient
    # BaseProvider is an abstract class that defines the interface for LLM providers.
    # Each subclass configures RubyLLM with the appropriate API keys and settings.
    class BaseProvider
      include RedmineAiHelper::Logger

      # Mutex used to prevent duplicate model fetches under concurrent requests.
      FETCH_MUTEX = Mutex.new

      # @param model_profile [AiHelperModelProfile, nil] Explicit profile to use.
      #   When nil, falls back to the current AiHelperSetting#model_profile.
      #   Pass an explicit profile when instantiating a provider for a non-default
      #   profile (e.g. the Think model profile).
      # @param request_options [Hash, nil] Per-context HTTP overrides applied on
      #   top of the RubyLLM global configuration. Recognised keys are
      #   +:request_timeout+ (seconds) and +:max_retries+. When nil, the global
      #   configuration is used unchanged.
      def initialize(model_profile: nil, request_options: nil)
        @model_profile = model_profile
        @request_options = request_options
      end

      # Returns the memoized RubyLLM::Context for this provider instance.
      # On first call, ensures the model is registered in the RubyLLM registry
      # before building the context.
      # @return [RubyLLM::Context] provider-specific configuration context
      def context
        @context ||= begin
          ensure_model_registered!
          apply_request_options(build_context)
        end
      end

      # Get the model name from the resolved model profile.
      # @return [String] model name
      def model_name
        profile = resolved_model_profile
        raise "Model Profile not found" unless profile
        profile.llm_model
      end

      # Get the temperature from the resolved model profile.
      # @return [Float, nil] temperature
      def temperature
        resolved_model_profile&.temperature
      end

      # Get the output token cap from the resolved model profile.
      # Values of 0 or less (saved before the model validated them) mean no cap
      # and are logged.
      # @return [Integer, nil] a positive integer, or nil when there is no cap
      def max_tokens
        profile = resolved_model_profile
        value = profile&.max_tokens
        return value if value.nil? || value.positive?

        ai_helper_logger.warn("Model profile id=#{profile.id} has max_tokens=#{value}; no output cap is set")
        nil
      end

      # Create a RubyLLM::Chat instance via the memoized context.
      # @param instructions [String, Instructions, nil] system prompt
      # @param tools [Array<Class>] tool classes to attach
      # @param schema [Hash, nil] native structured-output payload
      #   (`{ name:, schema:, strict: }`). When provided, `chat.with_schema` is
      #   applied to enforce the schema at the provider API level.
      # @return [RubyLLM::Chat]
      def create_chat(instructions: nil, tools: [], schema: nil)
        chat = context.chat(model: model_name)
        chat.with_schema(prepare_schema(schema)) if schema
        configure_chat(chat, instructions: instructions, tools: tools)
      end

      # Adjust the native structured-output payload for the provider's API
      # requirements. The base implementation returns it unchanged.
      # @param schema [Hash] payload (`{ name:, schema:, strict: }`)
      # @return [Hash] the payload to pass to `chat.with_schema`
      def prepare_schema(schema)
        schema
      end

      # Whether the configured model supports native structured output.
      #
      # Returns false when the provider slug is unknown (Azure OpenAI,
      # OpenAI-compatible) or the model is not registered. Otherwise returns
      # the model's `structured_output` capability.
      # @return [Boolean]
      def supports_structured_output?
        return false if ruby_llm_provider_slug.nil?
        model = RubyLLM.models.by_provider(ruby_llm_provider_slug).all.find { |m| m.id == model_name }
        model&.supports?(:structured_output) ? true : false
      end

      # Whether the configured model profile's provider supports web search.
      # @return [Boolean]
      # @raise [ArgumentError] when the profile's llm_type is unknown
      def supports_web_search?
        RedmineAiHelper::LlmProvider.web_search_supported?(resolved_model_profile.llm_type)
      end

      # Generate an embedding vector for the given text via the memoized context.
      # When ruby_llm_provider_class is nil (OpenAI-compatible providers such as Azure/OpenAI Compatible), the embedding
      # model may not exist in RubyLLM's static registry (e.g. Ollama models such as "nomic-embed-text:latest"),
      # so we explicitly bypass the registry check.
      # @param text [String] text to embed
      # @param embedding_model [String, nil] embedding model name. When omitted, the
      #   saved AiHelperSetting#embedding_model is used. An explicit nil or blank
      #   value uses the provider's default embedding model.
      # @return [Array<Float>] embedding vector
      def embed(text, embedding_model: AiHelperSetting.find_or_create.embedding_model)
        opts = {}
        if ruby_llm_provider_class.nil?
          opts[:provider] = embedding_provider_slug
          opts[:assume_model_exists] = true
        end
        if embedding_model.blank?
          context.embed(text, **opts).vectors
        else
          context.embed(text, model: embedding_model, **opts).vectors
        end
      end

      protected

      # Applies the settings every provider shares to a new chat.
      # @param chat [RubyLLM::Chat] the chat instance to configure
      # @param instructions [String, Instructions, nil] system prompt
      # @param tools [Array<Class>] tool classes to attach
      # @return [RubyLLM::Chat] the same chat instance
      def configure_chat(chat, instructions:, tools:)
        apply_instructions(chat, instructions)
        chat.with_tools(*tools) unless tools.empty?
        chat.with_temperature(temperature) if temperature
        apply_max_tokens(chat)
        apply_user_identifier(chat)
        chat
      end

      # Sets the profile's max_tokens as the output token cap of the chat.
      # Nothing is set when there is no cap, because some models reject the
      # field (Anthropic requests still carry RubyLLM's own max_tokens). The value is passed on as is, and RubyLLM names the request field
      # for each provider.
      # @param chat [RubyLLM::Chat] the chat instance to configure
      # @return [RubyLLM::Chat] the same chat instance
      def apply_max_tokens(chat)
        cap = max_tokens
        chat.with_max_output_tokens(cap) if cap
        chat
      end

      # Applies the system prompt to the chat as a single system message.
      # No cache markers are added, so providers with automatic caching
      # receive exactly the request they would without this feature.
      # Providers with explicit prompt caching override this method.
      # @param chat [RubyLLM::Chat] the chat instance to configure
      # @param instructions [String, Instructions, nil] system prompt
      # @return [void]
      # @raise [ArgumentError] when +instructions+ is of any other type
      def apply_instructions(chat, instructions)
        instructions = Instructions.coerce(instructions)
        chat.with_instructions(instructions.to_s) if instructions
      end

      # RubyLLM provider slug used for embedding requests when the provider has no
      # RubyLLM provider class of its own. Override when the endpoint is not OpenAI.
      # @return [Symbol]
      def embedding_provider_slug
        :openai
      end

      # Applies the current user's Redmine ID to the chat request if the
      # send_user_id_enabled setting is active and the provider supports the field.
      # The ID is sent as `safety_identifier` through provider options rather than
      # with_end_user, because RubyLLM's OpenAI Responses protocol drops the value
      # passed to with_end_user.
      # @param chat [RubyLLM::Chat] the chat instance to annotate
      # @return [RubyLLM::Chat] the same chat instance
      def apply_user_identifier(chat)
        return chat unless AiHelperSetting.send_user_id_enabled?
        return chat unless supports_user_identifier?

        chat.with_provider_options(safety_identifier: User.current.id.to_s)
        chat
      end

      # Returns whether this provider's API accepts the `safety_identifier` field.
      # Override to return false for providers that reject unknown top-level fields.
      # @return [Boolean]
      def supports_user_identifier?
        true
      end

      # Ensures the configured model exists in the RubyLLM registry.
      # If the provider class is nil (Azure / Compatible), skips fetch.
      # If the model is already registered, skips fetch.
      # Otherwise fetches the model list from the provider API and registers it.
      def ensure_model_registered!
        return if ruby_llm_provider_class.nil?
        return if model_in_registry?
        fetch_and_register_model!
      end

      # Returns the model profile to use for this provider instance.
      # Uses the explicit profile passed at construction time, or falls back
      # to the current AiHelperSetting#model_profile.
      # @return [AiHelperModelProfile, nil]
      def resolved_model_profile
        @model_profile || AiHelperSetting.find_or_create.model_profile
      end

      # Returns the RubyLLM provider class for this provider.
      # Override in subclasses that support automatic model fetching.
      # @return [Class, nil]
      def ruby_llm_provider_class
        nil
      end

      # Returns the RubyLLM provider slug string for registry lookups.
      # Override in subclasses that support automatic model fetching.
      # @return [String, nil]
      def ruby_llm_provider_slug
        nil
      end

      # Configures a RubyLLM::Configuration with this provider's API key.
      # No-op by default; override in subclasses that support model fetching.
      # @param config [RubyLLM::Configuration]
      def configure_provider_config(config)
        # no-op
      end

      # Configure HTTP proxy for the current profile if present.
      # @param config [RubyLLM::Configuration]
      def configure_http_proxy(config)
        proxy = resolved_model_profile&.http_proxy
        config.http_proxy = proxy if proxy.present? && config.respond_to?(:http_proxy=)
      end

      # Build a RubyLLM::Context with provider-specific configuration.
      # Must be implemented by subclasses.
      # @return [RubyLLM::Context] provider-specific configuration context
      def build_context
        raise NotImplementedError, "Subclasses must implement build_context"
      end

      # Applies the per-context HTTP overrides given at construction time.
      # RubyLLM.context duplicates the global configuration, so writing to
      # context.config affects this context only.
      # @param context [RubyLLM::Context] the context built by the subclass
      # @return [RubyLLM::Context] the same context
      def apply_request_options(context)
        return context unless @request_options

        apply_request_options_to_config(context.config)
        context
      end

      private

      # Writes the per-instance HTTP overrides (+:request_timeout+, +:max_retries+)
      # to the given configuration. No-op when request_options is nil.
      # @param config [RubyLLM::Configuration]
      def apply_request_options_to_config(config)
        return unless @request_options

        config.request_timeout = @request_options[:request_timeout] if @request_options.key?(:request_timeout)
        config.max_retries = @request_options[:max_retries] if @request_options.key?(:max_retries)
      end

      # Returns true if the configured model is already in the RubyLLM registry
      # for the correct provider, preventing cross-provider false positives.
      def model_in_registry?
        RubyLLM.models.by_provider(ruby_llm_provider_slug).any? { |m| m.id == model_name }
      end

      # Fetches the model list from the provider API using this profile's API key
      # and registers the target model in the RubyLLM registry.
      # Uses a class-level Mutex to prevent duplicate fetches under concurrency.
      def fetch_and_register_model!
        FETCH_MUTEX.synchronize do
          return if model_in_registry?
          config = RubyLLM::Configuration.new
          configure_provider_config(config)
          apply_request_options_to_config(config)
          provider_instance = ruby_llm_provider_class.new(config)
          fetched_models = provider_instance.list_models
          model_info = fetched_models.find { |m| m.id == model_name }
          raise "Model '#{model_name}' not found in provider's model list" unless model_info
          append_to_model_registry(model_info)
        end
      end

      # Appends a single model to the RubyLLM model registry.
      # RubyLLM does not expose a public API for adding individual models, so
      # this method accesses the internal @models array directly.  The array is
      # replaced rather than mutated because RubyLLM caches its id index keyed on
      # the array's identity; an in-place append would leave that index stale and
      # the new model would not be found by Chat creation.  It is isolated
      # here so that any future public API can be adopted in a single place.
      # @param model_info [RubyLLM::Model] model to register
      def append_to_model_registry(model_info)
        registry = RubyLLM.models
        registry.instance_variable_set(:@models, registry.instance_variable_get(:@models) + [ model_info ])
      end
    end
  end
end
