require File.expand_path("../../../test_helper", __FILE__)
require "mocha/minitest"

class RedmineAiHelper::LangfuseUtil::LangfuseWrapperTest < ActiveSupport::TestCase
  setup do
    RedmineAiHelper::Util::ConfigFile.stubs(:load_config).returns({
      langfuse: {
        public_key: "test_public_key",
        endpoint: nil
      }
    })
    Langfuse::Client.stubs(:instance).returns(DummyClient.new)

    @langfuse = RedmineAiHelper::LangfuseUtil::LangfuseWrapper.new(input: "test input")
    @langfuse.stubs(:enabled?).returns(true)
  end

  teardown do
    Langfuse.shutdown()
  end

  should "create a span with correct parameters" do
    @langfuse.create_span(name: "test_span", input: "test_input")

    assert @langfuse.current_span
  end

  should "find the current span" do
    span = @langfuse.create_span(name: "test_span", input: "test_input")

    assert_equal span, @langfuse.current_span
    assert @langfuse.finish_current_span(output: "test output")
  end

  context "SpanWrapper" do
    should "finish the span and return the span object" do
      span = @langfuse.create_span(name: "test_span", input: "test_input")

      assert span.finish(output: "end output")
    end

    should "create generation" do
      span = @langfuse.create_span(name: "test_span", input: "test_input")
      generation = span.create_generation(name: "aaa", messages: [ "messages" ], model: "test_model")

      assert generation
      assert generation
    end
  end

  context "GenerationWrapper" do
    should "finish the generation and return the generation object" do
      span = @langfuse.create_span(name: "test_span", input: "test_input")
      generation = span.create_generation(name: "test_gen", messages: [ "message1", "message2" ], model: "test_model")

      assert generation.finish(output: "test output", usage: { prompt_tokens: 10, completion_tokens: 5 })
    end

    context "cache metadata" do
      setup do
        span = @langfuse.create_span(name: "test_span", input: "test_input")
        @generation = span.create_generation(name: "g", messages: [ "m" ], model: "test_model")
        @inner = @generation.instance_variable_get(:@generation)
      end

      should "set cache metadata when usage has cache keys" do
        @generation.finish(output: "o", usage: { prompt_tokens: 5620, completion_tokens: 80, total_tokens: 5700, cache_read_tokens: 5200, cache_write_tokens: 300 })

        assert_equal({ cache_read_input_tokens: 5200, cache_creation_input_tokens: 300 }, @inner.metadata)
        assert_equal 5620, @inner.usage.prompt_tokens
        assert_equal 80, @inner.usage.completion_tokens
        assert_equal 5700, @inner.usage.total_tokens
      end

      should "set only the cache key that is present" do
        @generation.finish(output: "o", usage: { prompt_tokens: 10, cache_read_tokens: 0 })

        assert_equal({ cache_read_input_tokens: 0 }, @inner.metadata)
      end

      should "not set metadata when usage has no cache keys" do
        @generation.finish(output: "o", usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 15 })

        assert_nil @inner.metadata
      end
    end
  end

  context "update_trace_output" do
    should "set output on the trace via upsert" do
      # update_trace_output calls Langfuse.trace with the existing trace ID and new output.
      # DummyClient.trace creates a new trace object, so no error means the upsert was enqueued.
      assert_nothing_raised do
        @langfuse.update_trace_output(output: "final answer")
      end
    end

    should "do nothing when disabled" do
      @langfuse.stubs(:enabled?).returns(false)
      # Should not raise
      assert_nothing_raised do
        @langfuse.update_trace_output(output: "final answer")
      end
    end
  end

  context "flush" do
    should "update trace output when output parameter is provided" do
      @langfuse.expects(:update_trace_output).with(output: "final answer").once
      @langfuse.flush(output: "final answer")
    end

    should "not update trace output when output parameter is nil" do
      @langfuse.expects(:update_trace_output).never
      @langfuse.flush
    end

    should "log a rejected upload with its trace id and status" do
      Langfuse.expects(:flush).raises(RuntimeError, "API error: 410 Gone")
      logger = mock
      logger.expects(:warn).with("Langfuse upload failed for trace test_trace_id (HTTP 410)")
      @langfuse.stubs(:ai_helper_logger).returns(logger)

      assert_nothing_raised { @langfuse.flush(output: "final answer") }
    end

    should "log a transport failure triggered while updating trace output" do
      @langfuse.expects(:update_trace_output).with(output: "final answer").raises(Net::ReadTimeout)
      Langfuse.expects(:flush).never
      logger = mock
      logger.expects(:warn).with("Langfuse upload failed for trace test_trace_id (Net::ReadTimeout)")
      @langfuse.stubs(:ai_helper_logger).returns(logger)

      assert_nothing_raised { @langfuse.flush(output: "final answer") }
    end

    should "raise unrelated runtime errors instead of hiding them" do
      Langfuse.expects(:flush).raises(RuntimeError, "unexpected SDK state")

      error = assert_raises(RuntimeError) { @langfuse.flush }
      assert_equal "unexpected SDK state", error.message
    end
  end

  class DummyClient
    def trace(attr = {})
      Langfuse::Models::Trace.new(
        id: "test_trace_id",
        name: attr[:name],
        user_id: attr[:user_id],
        input: attr[:input],
        metadata: attr[:metadata]
      )
    end

    def shutdown(**_args)
      true
    end

    def span(attr = {})
      Langfuse::Models::Span.new(
        id: "test_span_id",
        name: attr[:name],
        trace_id: 1,
        input: attr[:input],
        parent_span_id: attr[:parent_span_id]
      )
    end

    def generation(attr = {})
      Langfuse::Models::Generation.new(
        id: "test_generation_id",
        name: attr[:name],
        messages: attr[:messages],
        model: attr[:model],
        output: "test output",
        span_id: "test_span_id"
      )
    end

    def flush
      true
    end

    def update_trace(trace)
      trace
    end

    def update_span(span)
      span
    end

    def update_generation(generation)
      generation
    end
  end
end
