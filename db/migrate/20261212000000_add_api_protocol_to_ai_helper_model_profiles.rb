# frozen_string_literal: true

# Adds the API type an OpenAI-compatible profile talks to. Existing profiles
# default to "responses", which is what RubyLLM picked before the column
# existed, so their behaviour does not change, except for models RubyLLM used
# to route to /chat/completions (audio/realtime-named and search models), which
# now go to /responses (ADR-084, SC-002).
class AddApiProtocolToAiHelperModelProfiles < ActiveRecord::Migration[7.2]
  def change
    add_column :ai_helper_model_profiles, :api_protocol, :string, default: "responses", null: false
  end
end
