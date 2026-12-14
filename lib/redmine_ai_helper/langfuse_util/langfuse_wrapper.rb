require "json"
require "langfuse"
require "net/http"
require "openssl"
require "socket"
require "uri"
require "zlib"
require "redmine_ai_helper/logger"
require "redmine_ai_helper/util/config_file"

module RedmineAiHelper
  # Langfuse observability utilities for LLM call tracking and monitoring.
  module LangfuseUtil
    # Wrapper for Langfuse.
    #
    # One instance covers one AI processing. A send failure (SEND_FAILURES or
    # the gem's non-2xx error) is logged and stops recording for that
    # instance, so it does not change the result of the AI processing (see
    # #record and ADR-086). Other errors of the gem call still propagate.
    class LangfuseWrapper
      include RedmineAiHelper::Logger

      # Exceptions of the gem's synchronous send that count as a send failure,
      # besides its non-2xx error (see API_ERROR_PREFIX). Net::HTTPBadResponse,
      # Net::HTTPHeaderSyntaxError and Zlib::Error come from Net::HTTP parsing
      # the response and are not Net::ProtocolError subclasses.
      SEND_FAILURES = [
        Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout,
        SocketError, SystemCallError, OpenSSL::SSL::SSLError, IOError,
        Net::ProtocolError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError,
        Zlib::Error, JSON::ParserError, URI::InvalidURIError
      ].freeze

      # Message prefix of the bare RuntimeError Langfuse::ApiClient#ingest
      # raises for a non-2xx response (checked against langfuse 0.1.1; check it
      # again when the gem is upgraded).
      API_ERROR_PREFIX = "API error: "

      # The gem calls that #record accepts; each is named in the failure log line.
      OPERATIONS = %i[
        trace_create trace_update span_create span_update
        generation_create generation_update flush
      ].freeze

      # @param input [String] The input string to be processed.
      def initialize(input:)
        config_yml = RedmineAiHelper::Util::ConfigFile.load_config[:langfuse]
        @enabled = false
        @failed = false
        if config_yml
          Langfuse.configure do |config|
            config.public_key = config_yml[:public_key]
            config.secret_key = config_yml[:secret_key]
            config.host = config_yml[:endpoint] || "https://us.cloud.langfuse.com"
            config.debug = config_yml[:debug] || false
          end
          attributes = {
            name: "ai_helper",
            user_id: User.current.login,
            input: input,
            metadata: { source: "#{Setting.protocol}:#{Setting.host_name}" }
          }
          @trace = record(:trace_create) { Langfuse.trace(attributes) }
          @enabled = true
        end
      end

      # @return [Boolean] Whether Langfuse is enabled or not.
      def enabled?
        return false if ENV["RAILS_ENV"] == "test"
        @enabled
      end

      # Runs one Langfuse gem call. Any of them can send the queued events, so
      # each goes through here. After the first send failure no further block is
      # run. Internal to LangfuseUtil: the span and generation wrappers use it.
      # @api private
      # @param operation [Symbol] one of OPERATIONS, named in the log line
      # @yield the gem call, and nothing else
      # @return [Object, nil] the block's value; nil after a send failure
      # @raise [ArgumentError] when operation is not one of OPERATIONS
      # @raise [StandardError] whatever the block raises that is not a send failure
      # @raise [LocalJumpError] when no block is given while still recording
      def record(operation)
        raise ArgumentError, "unknown Langfuse operation: #{operation.inspect}" unless OPERATIONS.include?(operation)
        return if @failed

        yield
      rescue *SEND_FAILURES => e
        stop_recording(operation, e)
      rescue RuntimeError => e
        # Only the gem's non-2xx error, matched by exact class and prefix;
        # subclasses such as FrozenError or Timeout::Error are not it.
        raise unless e.instance_of?(RuntimeError) && e.message.start_with?(API_ERROR_PREFIX)

        stop_recording(operation, e)
      end

      # List of spans.
      # Represents the parent-child relationship of Langfuse spans.
      # The first element in the array is the most parent, and the last element is the currently active span.
      # @return [Array] The list of spans.
      def spans
        @spans ||= []
      end

      # Returns the current span.
      # @return [SpanWrapper, nil] The current span, or nil when no span is open.
      def current_span
        spans.last
      end

      # @param name [String] The name of the span.
      # @param input [String] The input string to be processed.
      # @return [SpanWrapper, nil] The SpanWrapper object, or nil when disabled or not recording.
      def create_span(name:, input:)
        return unless enabled?
        parent_span_id = current_span&.span&.id
        span = SpanWrapper.new(name: name, trace: @trace, input: input, parent_span_id: parent_span_id, owner: self)
        return unless span.span

        spans << span
        span
      end

      # It finishes the current span and updates it with the output.
      # @param output [String] The output string.
      # @return [void]
      def finish_current_span(output:)
        return unless enabled?
        return unless current_span
        current_span.finish(output: output)
        # After a send failure the stack is frozen: create_span pushes nothing,
        # so popping here would remove a parent span whose create_span was
        # pushed, not the one this call pairs with.
        spans.pop unless @failed
      end

      # It finishes the trace and updates it with the output.

      # Updates the trace output.
      # @param output [String] The output to set on the trace.
      # @return [void]
      def update_trace_output(output:)
        return unless enabled?
        return unless @trace
        # Langfuse SDK has no update_trace method; trace-create with existing ID
        # performs an upsert, updating only the provided fields.
        record(:trace_update) { Langfuse.trace(id: @trace.id, output: output) }
      end

      # Flushes pending Langfuse events, optionally updating the trace output beforehand.
      # @param output [String, nil] If provided, updates the trace output before flushing.
      # @return [void]
      def flush(output: nil)
        return unless enabled?
        update_trace_output(output: output) if output
        record(:flush) { Langfuse.flush }
      end

      private

      # Stops recording and writes the only log line about it.
      # @param operation [Symbol] the failed operation
      # @param error [Exception] the send failure
      # @return [nil]
      def stop_recording(operation, error)
        @failed = true
        trace_id = @trace&.id || "unavailable (trace creation failed)"
        ai_helper_logger.error "Langfuse #{operation} failed; recording stopped for this request " \
                               "(trace_id=#{trace_id}): #{error.class}: #{error.message}"
        nil
      end
    end

    # Wrapper for Langfuse span
    class SpanWrapper
      attr_reader :span, :trace

      # @param name [String] The name of the span.
      # @param trace [Trace] The trace object.
      # @param input [String] The input string to be processed.
      # @param owner [LangfuseWrapper] The wrapper the span belongs to.
      # @param parent_span_id [String] The parent span ID.
      # @return [SpanWrapper] The SpanWrapper object.
      # @raise [ArgumentError] when owner is not a LangfuseWrapper
      def initialize(name:, trace:, input:, owner:, parent_span_id: nil)
        raise ArgumentError, "owner must be a LangfuseWrapper: #{owner.class}" unless owner.is_a?(LangfuseWrapper)

        @owner = owner
        @trace = trace
        return unless @trace

        attributes = {
          name: name,
          trace_id: trace.id,
          input: { query: input },
          parent_observation_id: parent_span_id
        }
        @span = owner.record(:span_create) { Langfuse.span(attributes) }
      end

      # It finishes the span and updates it with the output.
      # @param output [String] The output string to be processed.
      # @return [void]
      # @note This method updates the span with the output and ends the span.
      def finish(output:)
        return unless @span
        @span.output = { processed_result: output }
        @span.end_time = Time.now.utc
        @owner.record(:span_update) { Langfuse.update_span(@span) }
      end

      # creates a generation object.
      # @param name [String] The name of the generation.
      # @param messages [Array] The messages to be processed.
      # @param model [String] The model to be used.
      # @param temperature [Float] The temperature to be used.
      # @param max_tokens [Integer] The maximum number of tokens to be used.
      # @return [GenerationWrapper, nil] The GenerationWrapper object, or nil when it was not recorded.
      def create_generation(name:, messages:, model:, temperature: nil, max_tokens: nil)
        return unless @span

        wrapper = GenerationWrapper.new(
          name: name,
          span: @span,
          messages: messages,
          model: model,
          owner: @owner,
          temperature: temperature,
          max_tokens: max_tokens
        )
        wrapper if wrapper.generation
      end
    end

    # Wrapper for Langfuse generation
    class GenerationWrapper
      # @return [Langfuse::Models::Generation, nil] the recorded generation
      attr_reader :generation

      # @param name [String] The name of the generation.
      # @param span [Span] The span object.
      # @param messages [Array] The messages to be processed.
      # @param model [String] The model to be used.
      # @param temperature [Float] The temperature to be used.
      # @param owner [LangfuseWrapper] The wrapper the generation belongs to.
      # @param max_tokens [Integer] The maximum number of tokens to be used.
      # @return [GenerationWrapper] The GenerationWrapper object.
      # @raise [ArgumentError] when owner is not a LangfuseWrapper
      # @note This method creates a generation object and initializes it with the provided parameters.
      def initialize(name:, span:, messages:, model:, owner:, temperature: nil, max_tokens: nil)
        raise ArgumentError, "owner must be a LangfuseWrapper: #{owner.class}" unless owner.is_a?(LangfuseWrapper)

        @owner = owner
        return unless span

        attributes = {
          name: name,
          trace_id: span.trace_id,
          parent_observation_id: span.id,
          model: model,
          model_parameters: {
            temperature: temperature,
            max_tokens: max_tokens
          },
          input: messages
        }
        @generation = owner.record(:generation_create) { Langfuse.generation(attributes) }
      end

      # It finishes the generation and updates it with the output.
      # @param output [String] The output string to be processed.
      # @param usage [Hash] Token usage (+:prompt_tokens+, +:completion_tokens+, +:total_tokens+ and, whenever
      #   RubyLLM returns a non-nil value, +:cache_read_tokens+ / +:cache_write_tokens+; Chat Completions
      #   providers always return 0 for cache writes). +:prompt_tokens+ is the total input including cached
      #   tokens; the cache breakdown is recorded in the generation metadata.
      # @return [void]
      def finish(output:, usage:)
        return unless @generation
        @generation.output = output
        @generation.usage = Langfuse::Models::Usage.new(
          prompt_tokens: usage[:prompt_tokens],
          completion_tokens: usage[:completion_tokens],
          total_tokens: usage[:total_tokens]
        )
        cache_metadata = cache_metadata_from(usage)
        @generation.metadata = cache_metadata unless cache_metadata.empty?
        @owner.record(:generation_update) { Langfuse.update_generation(@generation) }
      end

      private

      # Maps usage hash keys to the Langfuse generation metadata keys for cache token counts.
      CACHE_METADATA_KEYS = {
        cache_read_tokens: :cache_read_input_tokens,
        cache_write_tokens: :cache_creation_input_tokens
      }.freeze
      private_constant :CACHE_METADATA_KEYS

      # Builds the Langfuse metadata for prompt cache token counts.
      # @param usage [Hash] The usage hash passed to {#finish}.
      # @return [Hash] The cache read/creation counts present in +usage+; empty when none.
      def cache_metadata_from(usage)
        usage.slice(*CACHE_METADATA_KEYS.keys).transform_keys(CACHE_METADATA_KEYS)
      end
    end
  end
end
