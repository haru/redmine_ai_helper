require File.expand_path("../../../test_helper", __FILE__)
require "mocha/minitest"

class RedmineAiHelper::LangfuseUtil::LangfuseWrapperTest < ActiveSupport::TestCase
  # The tests in this class replace the Langfuse client with DummyClient; the
  # send-failure tests, which need the real client, are in the class below.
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

# Send failures with the real Langfuse client, made at Net::HTTP#request
# (specs/103 contracts/langfuse-wrapper.md).
class LangfuseWrapperSendFailureTest < ActiveSupport::TestCase
  include RedmineAiHelper::TestSupport::LangfuseSendFailures

  Wrapper = RedmineAiHelper::LangfuseUtil::LangfuseWrapper
  OPERATIONS = %i[trace_create trace_update span_create span_update generation_create generation_update flush].freeze

  setup do
    @log = enable_langfuse(response: :success, batch_size: 100)
  end

  # Builds a wrapper while sends are only queued.
  def new_wrapper
    Wrapper.new(input: "test input")
  end

  # From now on every enqueue sends, and the server answers +response+.
  def fail_next_send(response = :gone)
    Langfuse::Client.instance.events.clear
    Langfuse.configuration.batch_size = 1
    stub_langfuse_http(response)
  end

  def generation_for(span)
    span.create_generation(name: "chat", messages: [ { role: "user", content: "q" } ], model: "test_model")
  end

  def assert_one_line(operation, wrapper, error = "RuntimeError: API error: 410 Gone")
    trace_id = wrapper.instance_variable_get(:@trace)&.id || "unavailable (trace creation failed)"
    expected = "Langfuse #{operation} failed; recording stopped for this request (trace_id=#{trace_id}): #{error}"
    assert_equal [ expected ], @log.errors
  end

  context "record" do
    setup do
      @wrapper = new_wrapper
    end

    should "return the value of the block" do
      assert_equal :value, @wrapper.record(:flush) { :value }
      assert_empty @log.errors
    end

    should "return nil, log one line and stop after a send failure" do
      assert_nil @wrapper.record(:flush) { raise "API error: 410 Gone" }
      ran = false
      assert_nil @wrapper.record(:flush) { ran = true }

      assert_not ran
      assert_one_line :flush, @wrapper
    end

    should "document exactly these operations" do
      assert_equal OPERATIONS, Wrapper::OPERATIONS
    end

    should "accept every documented operation" do
      OPERATIONS.each { |operation| assert_equal 1, @wrapper.record(operation) { 1 } }
    end

    should "raise ArgumentError for an unknown operation without running the block" do
      ran = false

      assert_raise(ArgumentError) { @wrapper.record(:score_create) { ran = true } }
      assert_not ran
    end

    {
      "ArgumentError" => ArgumentError.new("API error: not from the gem"),
      "a RuntimeError without the API error prefix" => RuntimeError.new("boom"),
      "a RuntimeError subclass with the prefix" => Class.new(RuntimeError).new("API error: 410 Gone"),
      "a FrozenError with the prefix" => FrozenError.new("API error: 410 Gone")
    }.each do |label, error|
      should "propagate #{label} and keep recording" do
        raised = assert_raise(error.class) { @wrapper.record(:flush) { raise error } }

        assert_same error, raised
        assert_equal :next, @wrapper.record(:flush) { :next }
        assert_empty @log.errors
      end
    end
  end

  context "a 410 during" do
    should "trace creation leaves a stopped wrapper without a trace id" do
      fail_next_send
      wrapper = new_wrapper

      assert_nil wrapper.create_span(name: "user_request", input: "q")
      wrapper.finish_current_span(output: "a")
      wrapper.flush(output: "a")

      assert_equal 1, langfuse_requests.size
      assert_one_line :trace_create, wrapper
      assert_includes @log.errors.first, "trace_id=unavailable (trace creation failed)"
    end

    should "trace update is logged and flush is not called" do
      wrapper = new_wrapper
      fail_next_send
      Langfuse.expects(:flush).never

      wrapper.flush(output: "a")

      assert_equal 1, langfuse_requests.size
      assert_one_line :trace_update, wrapper
    end

    should "span creation returns nil and pushes no span" do
      wrapper = new_wrapper
      fail_next_send

      assert_nil wrapper.create_span(name: "user_request", input: "q")

      assert_empty wrapper.spans
      assert_equal 1, langfuse_requests.size
      assert_one_line :span_create, wrapper
    end

    should "span update is logged and the span stack is left as is" do
      wrapper = new_wrapper
      span = wrapper.create_span(name: "user_request", input: "q")
      fail_next_send

      wrapper.finish_current_span(output: "a")
      wrapper.finish_current_span(output: "a")

      assert_equal [ span ], wrapper.spans
      assert_equal 1, langfuse_requests.size
      assert_one_line :span_update, wrapper
    end

    should "generation creation returns nil" do
      wrapper = new_wrapper
      span = wrapper.create_span(name: "user_request", input: "q")
      fail_next_send

      assert_nil generation_for(span)

      assert_equal 1, langfuse_requests.size
      assert_one_line :generation_create, wrapper
    end

    should "generation update is logged" do
      wrapper = new_wrapper
      generation = generation_for(wrapper.create_span(name: "user_request", input: "q"))
      fail_next_send

      generation.finish(output: "a", usage: {})

      assert_equal 1, langfuse_requests.size
      assert_one_line :generation_update, wrapper
    end

    should "flush is logged" do
      wrapper = new_wrapper
      stub_langfuse_http(:gone)

      wrapper.flush

      assert_equal 1, langfuse_requests.size
      assert_one_line :flush, wrapper
    end
  end

  context "each kind of send failure" do
    {
      "a non-2xx response" => [ :gone, "RuntimeError: API error: 410 Gone" ],
      "a 2xx response that is not JSON" => [ "<html>", "JSON::ParserError" ],
      "Net::OpenTimeout" => [ Net::OpenTimeout, "Net::OpenTimeout" ],
      "Net::ReadTimeout" => [ Net::ReadTimeout, "Net::ReadTimeout" ],
      "Net::WriteTimeout" => [ Net::WriteTimeout, "Net::WriteTimeout" ],
      "SocketError" => [ SocketError, "SocketError" ],
      "Errno::ECONNREFUSED" => [ Errno::ECONNREFUSED, "Errno::ECONNREFUSED" ],
      "OpenSSL::SSL::SSLError" => [ OpenSSL::SSL::SSLError, "OpenSSL::SSL::SSLError" ],
      "IOError" => [ IOError, "IOError" ],
      "Net::ProtocolError" => [ Net::ProtocolError, "Net::ProtocolError" ],
      "Net::HTTPBadResponse" => [ Net::HTTPBadResponse.new("wrong status line"), "Net::HTTPBadResponse" ],
      "Net::HTTPHeaderSyntaxError" => [ Net::HTTPHeaderSyntaxError.new("wrong header line format"), "Net::HTTPHeaderSyntaxError" ],
      "Zlib::DataError" => [ Zlib::DataError.new("incorrect header check"), "Zlib::DataError" ]
    }.each do |label, (response, class_name)|
      should "rescue #{label}" do
        wrapper = new_wrapper
        stub_langfuse_http(response)

        assert_nothing_raised { wrapper.flush }

        assert_equal 1, langfuse_requests.size
        assert_equal 1, @log.errors.size
        assert_includes @log.errors.first, "Langfuse flush failed"
        assert_includes @log.errors.first, "): #{class_name}"
      end
    end

    should "rescue an endpoint that is not a valid URI" do
      @log = enable_langfuse(response: :success, endpoint: "http://exa mple.com")
      wrapper = new_wrapper

      assert_nil wrapper.create_span(name: "user_request", input: "q")

      assert_empty langfuse_requests
      assert_equal 1, @log.errors.size
      assert_includes @log.errors.first, "Langfuse trace_create failed"
      assert_includes @log.errors.first, "): URI::InvalidURIError: "
    end
  end

  should "send again from a new wrapper after a failed one" do
    fail_next_send
    new_wrapper
    stub_langfuse_http(:success)

    wrapper = new_wrapper
    wrapper.create_span(name: "user_request", input: "q")

    assert_equal 2, langfuse_requests.size
    assert_equal 1, @log.errors.size
  end

  context "test helper" do
    should "stop the periodic flush thread of the client" do
      assert_not Langfuse::Client.instance.flush_thread.alive?
    end

    should "raise ArgumentError for an unknown response" do
      assert_raise(ArgumentError) { stub_langfuse_http(:unknown) }
    end

    should "raise ArgumentError for a class that is not an exception" do
      assert_raise(ArgumentError) { stub_langfuse_http(String) }
    end
  end

  context "owner" do
    setup do
      @trace = new_wrapper.instance_variable_get(:@trace)
    end

    should "be required to be a LangfuseWrapper by SpanWrapper" do
      assert_raise(ArgumentError) do
        RedmineAiHelper::LangfuseUtil::SpanWrapper.new(name: "s", trace: @trace, input: "q", owner: Object.new)
      end
    end

    should "be required to be a LangfuseWrapper by GenerationWrapper" do
      assert_raise(ArgumentError) do
        RedmineAiHelper::LangfuseUtil::GenerationWrapper.new(name: "g", span: nil, messages: [], model: "m", owner: nil)
      end
    end
  end
end
