# frozen_string_literal: true

require "json"
require "ruby_llm"

# Records one JSON line per RubyLLM::Provider#complete call (R-006), written
# when the call ends.
#
# Only the provider slug, the model id and the outcome ("ok" when the call
# returned, "error" when it raised) are written: no message content, headers or
# keys. The outcome matters because the plugin shows a provider error such as
# "Incorrect API key" as an ordinary assistant message: a test must not count
# such a call as an answer. The E2E fixtures read the file to assert how many
# calls went to the Base and Think models.
module E2eLlmCallRecorder
  # File the calls are appended to.
  CALLS_FILE = File.join(E2E_RUN_DIR, "llm_calls.jsonl")

  # Delegates to the real implementation and appends the call to CALLS_FILE
  # when it ends. An error raised by the call is not rescued: `ensure` only
  # writes the record. Should the write itself fail, Ruby keeps the provider's
  # error as the `cause` of the write error, so it is not lost.
  #
  # @param messages [Array] request messages (not recorded)
  # @param options [Hash] keyword arguments of the real method (`model:` is a RubyLLM::Model::Info and is read)
  # @param block [Proc] streaming block, passed through
  # @return [Object] whatever the provider returns
  def complete(messages, **options, &block)
    # Read before the `begin`: a call without a model raises here and writes no record.
    model_id = options.fetch(:model).id
    begin
      status = "error"
      result = super
      status = "ok"
      result
    ensure
      line = JSON.generate({ provider: slug, model: model_id, status: status })
      File.open(CALLS_FILE, "a") { |file| file.write("#{line}\n") }
    end
  end
end

RubyLLM::Provider.prepend(E2eLlmCallRecorder)
