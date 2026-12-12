require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/llm_client/open_ai_compatible_provider"

class RedmineAiHelper::LlmClient::OpenAiCompatibleProviderTest < ActiveSupport::TestCase
  context "OpenAiCompatibleProvider" do
    setup do
      @setting = AiHelperSetting.find_or_create
      @original_profile = @setting.model_profile

      @compatible_profile = AiHelperModelProfile.create!(
        name: "Test Compatible Profile",
        llm_type: "OpenAICompatible",
        llm_model: "my-custom-model",
        access_key: "test_compatible_key",
        base_uri: "https://api.custom-llm.com/v1",
        temperature: 0.5
      )
      @setting.model_profile = @compatible_profile
      @setting.save!

      @provider = RedmineAiHelper::LlmClient::OpenAiCompatibleProvider.new
    end

    teardown do
      @setting.model_profile = @original_profile
      @setting.save!
      @compatible_profile.destroy
    end

    should "return a RubyLLM::Context" do
      assert_instance_of RubyLLM::Context, @provider.context
    end

    should "put max_tokens of the profile into the request payload" do
      @compatible_profile.update!(llm_model: "qwen3:8b", max_tokens: 1024)
      payload = payload_for_chat(@provider.create_chat)

      assert_equal 1024, payload[:max_output_tokens]
    end

    should "put no output cap into the payload of qwen3:8b without max_tokens" do
      @compatible_profile.update!(llm_model: "qwen3:8b", max_tokens: nil)

      assert_no_output_cap payload_for_chat(@provider.create_chat)
    end

    should "memoize the context" do
      context1 = @provider.context
      context2 = @provider.context

      assert_same context1, context2
    end

    should "raise error when model profile is missing" do
      @setting.model_profile = nil
      @setting.save!
      assert_raises(RuntimeError, "Model Profile not found") do
        @provider.context
      end
    end

    should "raise error when base URI is missing" do
      # Clear the base_uri after creation to bypass model validation
      @compatible_profile.update_column(:base_uri, nil)
      assert_raises(RuntimeError, "Base URI not found") do
        @provider.context
      end
      # Restore for teardown
      @compatible_profile.update_column(:base_uri, "https://api.custom-llm.com/v1")
    end

    should "ensure_model_registered! is skipped because ruby_llm_provider_class is nil (FR-004)" do
      @provider.expects(:fetch_and_register_model!).never
      @provider.send(:ensure_model_registered!)
    end

    should "create chat with provider and assume_model_exists options" do
      mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
      mock_chat.expects(:with_instructions).with("Test prompt")
      mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)

      chat = @provider.create_chat(instructions: "Test prompt")

      assert_equal mock_chat, chat
    end

    should "create chat without instructions when nil" do
      mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
      mock_chat.expects(:with_instructions).never
      mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)

      @provider.create_chat
    end

    should "create chat with tools" do
      tool_class = mock("ToolClass")
      mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
      mock_chat.expects(:with_tools).with(tool_class)
      mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)

      @provider.create_chat(tools: [ tool_class ])
    end

    should "set openai_use_system_role to true in context config" do
      context = @provider.context

      assert_equal true, context.config.openai_use_system_role,
        "openai_use_system_role should be true for OpenAI-compatible providers to avoid sending 'developer' role"
    end

    context "with nil temperature" do
      setup do
        @compatible_profile.update_column(:temperature, nil)
      end

      should "not call with_temperature when temperature is nil (FR-003)" do
        assert_nil @provider.temperature

        mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
        mock_chat.expects(:with_temperature).never

        chat = @provider.create_chat

        assert_equal mock_chat, chat
      end
    end

    context "apply_user_identifier" do
      setup do
        @original_send_user_id = @setting.send_user_id_enabled
      end

      teardown do
        @setting.send_user_id_enabled = @original_send_user_id
        @setting.save!
      end

      should "inject user id via create_chat when send_user_id_enabled is true" do
        @setting.send_user_id_enabled = true
        @setting.save!

        mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
        mock_chat.expects(:with_instructions).never
        mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)
        mock_chat.expects(:with_provider_options).with(safety_identifier: User.current.id.to_s).once

        @provider.create_chat
      end

      should "not inject user id when send_user_id_enabled is false" do
        @setting.send_user_id_enabled = false
        @setting.save!

        mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :responses, assume_model_exists: true)
        mock_chat.expects(:with_instructions).never
        mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)
        mock_chat.expects(:with_provider_options).never

        @provider.create_chat
      end
    end

    # The request URLs the capture helper reports are joined onto the base URI
    # the test passes in, so the real destination is asserted here.
    should "send requests to the profile's base URI" do
      assert_equal @compatible_profile.base_uri, @provider.context.config.openai_api_base
    end

    should "send a split system prompt as one system message without cache markers" do
      assert_single_uncached_system_message(@provider)
    end

    should "raise an ArgumentError naming the profile for an invalid stored value" do
      @compatible_profile.update_column(:api_protocol, "foo")

      error = assert_raises(ArgumentError) { @provider.create_chat }

      assert_includes error.message, @compatible_profile.id.to_s
      assert_includes error.message, "foo"
    end

    context "with api_protocol set to responses" do
      should "cap the output with max_output_tokens in the rendered payload" do
        @compatible_profile.update!(max_tokens: 1024)
        payload = rendered_payload(@provider.create_chat)

        assert_equal 1024, payload[:max_output_tokens]
        assert_not payload.key?(:max_completion_tokens), "responses payload must not carry max_completion_tokens"
      end

      should "send ask requests to the responses endpoint" do
        base_uri = @compatible_profile.base_uri
        urls = captured_request_urls(base_uri) { @provider.create_chat.ask("hi") }

        assert_equal([ "#{base_uri}/responses" ], urls)
      end

      # R-005: the Responses protocol is explicit, so models whose name would
      # make RubyLLM pick Chat Completions on its own still go to /responses.
      should "send a realtime-named model to the responses endpoint" do
        @compatible_profile.update_column(:llm_model, "gpt-4o-realtime-preview")
        base_uri = @compatible_profile.base_uri
        urls = captured_request_urls(base_uri) { @provider.create_chat.ask("hi") }

        assert_equal([ "#{base_uri}/responses" ], urls)
      end

      context "with send_user_id_enabled" do
        setup do
          @setting.send_user_id_enabled = true
          @setting.save!
        end

        should "put safety_identifier into the rendered payload" do
          payload = rendered_payload(@provider.create_chat)

          assert_equal User.current.id.to_s, payload[:safety_identifier]
        end
      end
    end

    context "with api_protocol set to chat_completions" do
      setup do
        @compatible_profile.update!(api_protocol: "chat_completions")
      end

      should "pass protocol: :chat_completions to context.chat" do
        mock_chat = stub_provider_chat(@provider, model: @compatible_profile.llm_model, provider: :openai, protocol: :chat_completions, assume_model_exists: true)
        mock_chat.expects(:with_instructions).never
        mock_chat.expects(:with_temperature).with(@compatible_profile.temperature)

        chat = @provider.create_chat

        assert_equal mock_chat, chat
      end

      should "cap the output with max_completion_tokens in the rendered payload" do
        @compatible_profile.update!(max_tokens: 1024)
        payload = rendered_payload(@provider.create_chat)

        assert_equal 1024, payload[:max_completion_tokens]
        assert_not payload.key?(:max_output_tokens), "chat_completions payload must not carry max_output_tokens"
      end

      should "send ask requests to the chat/completions endpoint" do
        base_uri = @compatible_profile.base_uri
        urls = captured_request_urls(base_uri) { @provider.create_chat.ask("hi") }

        assert_equal([ "#{base_uri}/chat/completions" ], urls)
      end

      should "send embeddings to the embeddings endpoint regardless of the protocol (FR-011)" do
        base_uri = @compatible_profile.base_uri
        requests = capture_http_requests(base_uri) do
          assert_raise(ProviderRequestCapture::Stopped) { @provider.embed("hello", embedding_model: "text-embedding-3-small") }
        end

        assert_equal([ "#{base_uri}/embeddings" ], requests.map { |r| r[:url] })
        assert_equal [ "input", "model" ], requests.first[:body].keys.map(&:to_s).sort
      end

      context "with send_user_id_enabled" do
        setup do
          @setting.send_user_id_enabled = true
          @setting.save!
        end

        should "put safety_identifier into the rendered payload" do
          payload = rendered_payload(@provider.create_chat)

          assert_equal User.current.id.to_s, payload[:safety_identifier]
        end
      end
    end
  end
end
