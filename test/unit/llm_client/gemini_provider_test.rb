require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/llm_client/gemini_provider"

class RedmineAiHelper::LlmClient::GeminiProviderTest < ActiveSupport::TestCase
  context "GeminiProvider" do
    setup do
      @setting = AiHelperSetting.find_or_create
      @original_profile = @setting.model_profile

      @gemini_profile = AiHelperModelProfile.create!(
        name: "Test Gemini Profile",
        llm_type: "Gemini",
        llm_model: "gemini-2.5-flash",
        access_key: "test_gemini_key",
        temperature: 0.5
      )
      @setting.model_profile = @gemini_profile
      @setting.save!

      @provider = RedmineAiHelper::LlmClient::GeminiProvider.new
    end

    teardown do
      @setting.model_profile = @original_profile
      @setting.save!
      @gemini_profile.destroy
    end

    should "return a RubyLLM::Context" do
      assert_instance_of RubyLLM::Context, @provider.context
    end

    should "put max_tokens of the profile into the request payload" do
      @gemini_profile.update!(max_tokens: 1024)
      payload = payload_for_chat(@provider.create_chat)

      assert_equal 1024, payload.dig(:generationConfig, :maxOutputTokens)
    end

    should "put no output cap into the request payload without max_tokens" do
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

    should "return RubyLLM::Providers::Gemini for ruby_llm_provider_class" do
      assert_equal RubyLLM::Providers::Gemini, @provider.send(:ruby_llm_provider_class)
    end

    should "return 'gemini' for ruby_llm_provider_slug" do
      assert_equal "gemini", @provider.send(:ruby_llm_provider_slug)
    end

    should "configure_provider_config sets gemini_api_key" do
      config = RubyLLM::Configuration.new
      @provider.send(:configure_provider_config, config)

      assert_equal @gemini_profile.access_key, config.gemini_api_key
    end

    should "create chat via base class" do
      mock_context = mock("RubyLLM::Context")
      mock_chat = mock("RubyLLM::Chat")
      mock_chat.expects(:with_instructions).with("Test prompt")
      mock_chat.expects(:with_temperature).with(@gemini_profile.temperature)
      mock_context.expects(:chat).with(model: @gemini_profile.llm_model).returns(mock_chat)
      @provider.expects(:build_context).returns(mock_context)

      chat = @provider.create_chat(instructions: "Test prompt")

      assert_equal mock_chat, chat
    end

    context "supports_user_identifier?" do
      should "return false" do
        assert_equal false, @provider.send(:supports_user_identifier?)
      end
    end

    should "send a split system prompt as one system message without cache markers" do
      assert_single_uncached_system_message(@provider)
    end
  end
end
