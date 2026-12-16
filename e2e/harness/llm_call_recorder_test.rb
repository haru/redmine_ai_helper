# frozen_string_literal: true

# Test of e2e/server/llm_call_recorder.rb. Its output is compared with
# harness/fixtures/llm_calls.jsonl, which harness/llm_calls.spec.js parses with
# the JavaScript reader, so both sides of the record format share one table.
#
# Run from the Redmine root:
#   bundle exec ruby plugins/redmine_ai_helper/e2e/harness/llm_call_recorder_test.rb

require "minitest/autorun"
require "tmpdir"
require "fileutils"

E2E_RUN_DIR = Dir.mktmpdir("e2e-recorder-test")
Minitest.after_run { FileUtils.remove_entry(E2E_RUN_DIR) }
require_relative "../server/llm_call_recorder"

class LlmCallRecorderTest < Minitest::Test
  FIXTURE = File.join(__dir__, "fixtures", "llm_calls.jsonl")
  ProviderError = Class.new(StandardError)
  Model = Struct.new(:id)

  # Stand-in for a RubyLLM provider; the module is prepended to it as it is to
  # RubyLLM::Provider.
  class FakeProvider
    attr_reader :slug

    def initialize(slug, error: nil)
      @slug = slug
      @error = error
    end

    def complete(_messages, model:, &_block)
      raise @error if @error

      "answer from #{model.id}"
    end
    prepend E2eLlmCallRecorder
  end

  def setup
    FileUtils.rm_f(E2eLlmCallRecorder::CALLS_FILE)
  end

  def test_records_ok_and_error_calls_as_the_shared_fixture
    assert_equal "answer from gpt-base", FakeProvider.new("openai").complete([], model: Model.new("gpt-base"))
    error = FakeProvider.new("anthropic", error: ProviderError.new("Incorrect API key"))
    assert_raises(ProviderError) { error.complete([], model: Model.new("claude-think")) }

    assert_equal File.read(FIXTURE), File.read(E2eLlmCallRecorder::CALLS_FILE)
  end

  def test_records_nothing_but_provider_model_and_status
    FakeProvider.new("openai").complete([ "secret prompt" ], model: Model.new("m"))

    record = JSON.parse(File.read(E2eLlmCallRecorder::CALLS_FILE))
    assert_equal %w[model provider status], record.keys.sort
  end

  def test_a_call_without_model_raises_and_writes_nothing
    assert_raises(KeyError) { FakeProvider.new("openai").complete([]) }
    refute File.exist?(E2eLlmCallRecorder::CALLS_FILE)
  end
end
