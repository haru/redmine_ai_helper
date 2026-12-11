# filepath: lib/redmine_ai_helper/llm_provider_test.rb
require File.expand_path("../../test_helper", __FILE__)

class LlmProviderTest < ActiveSupport::TestCase
  include RedmineAiHelper::TestSupport::ConnectionErrors
  context "LlmProvider" do
    setup do
      @llm_provider = RedmineAiHelper::LlmProvider
    end

    should "return correct options for select" do
      expected_options = [
        [ "OpenAI", "OpenAI" ],
        [ "OpenAI Compatible(Experimental)", "OpenAICompatible" ],
        [ "Gemini(Experimental)", "Gemini" ],
        [ "Anthropic", "Anthropic" ],
        [ "Azure OpenAI(Experimental)", "AzureOpenAi" ]
      ]

      assert_equal expected_options, @llm_provider.option_for_select
    end

    context "web_search_supported?" do
      should "be true for OpenAI, Anthropic and Gemini" do
        [ "OpenAI", "Anthropic", "Gemini" ].each do |type|
          assert_equal true, @llm_provider.web_search_supported?(type), type
        end
      end

      should "be false for Azure OpenAI and OpenAI compatible" do
        [ "AzureOpenAi", "OpenAICompatible" ].each do |type|
          assert_equal false, @llm_provider.web_search_supported?(type), type
        end
      end

      should "raise ArgumentError for an unknown type" do
        assert_raises(ArgumentError) { @llm_provider.web_search_supported?("Unknown") }
      end
    end

    context "get_think_llm_provider" do
      setup do
        @setting = AiHelperSetting.find_or_create
        @think_profile = AiHelperModelProfile.create!(
          name: "Think Profile",
          llm_model: "claude-3-7-sonnet",
          access_key: "key",
          temperature: 0.7,
          base_uri: "https://api.anthropic.com",
          max_tokens: 4096,
          llm_type: RedmineAiHelper::LlmProvider::LLM_ANTHROPIC
        )
      end

      teardown do
        @setting.update!(use_think_model: false, think_model_profile_id: nil)
        @think_profile.destroy if @think_profile.persisted?
      end

      should "return nil when use_think_model is false" do
        @setting.update!(use_think_model: false, think_model_profile_id: nil)

        assert_nil @llm_provider.get_think_llm_provider
      end

      should "return nil when use_think_model is true but think_model_profile_id is nil" do
        @setting.update_columns(use_think_model: true, think_model_profile_id: nil)

        assert_nil @llm_provider.get_think_llm_provider
      end

      should "return correct provider type when fully configured" do
        @setting.update!(use_think_model: true, think_model_profile_id: @think_profile.id)
        provider = @llm_provider.get_think_llm_provider

        assert_not_nil provider
        assert_instance_of RedmineAiHelper::LlmClient::AnthropicProvider, provider
      end

      should "raise ActiveRecord::RecordNotFound when profile no longer exists" do
        @setting.update_columns(use_think_model: true, think_model_profile_id: 999999)
        assert_raises(ActiveRecord::RecordNotFound) do
          @llm_provider.get_think_llm_provider
        end
      end

      should "return provider with think model's model_name, not regular model's" do
        @setting.update!(use_think_model: true, think_model_profile_id: @think_profile.id)
        provider = @llm_provider.get_think_llm_provider

        assert_equal @think_profile.llm_model, provider.model_name
        assert_not_equal @setting.model_profile.llm_model, provider.model_name
      end

      should "return provider with think model's temperature" do
        @setting.update!(use_think_model: true, think_model_profile_id: @think_profile.id)
        provider = @llm_provider.get_think_llm_provider

        assert_equal @think_profile.temperature, provider.temperature
      end
    end

    context "get_vector_llm_provider" do
      setup do
        @setting = AiHelperSetting.find_or_create
        @vector_profile = AiHelperModelProfile.create!(
          name: "Vector Profile",
          llm_model: "text-embedding-3-large",
          access_key: "vec_key",
          temperature: 0.0,
          base_uri: "https://api.openai.com",
          max_tokens: nil,
          llm_type: RedmineAiHelper::LlmProvider::LLM_OPENAI
        )
      end

      teardown do
        @setting.update_columns(use_vector_model_profile: false, vector_model_profile_id: nil)
        @vector_profile.destroy if @vector_profile.persisted?
      end

      should "return normal provider when use_vector_model_profile is false" do
        @setting.update_columns(use_vector_model_profile: false, vector_model_profile_id: nil)
        normal_provider = @llm_provider.get_llm_provider
        vector_provider = @llm_provider.get_vector_llm_provider

        assert_equal normal_provider.class, vector_provider.class
        assert_equal normal_provider.model_name, vector_provider.model_name
      end

      should "return vector profile provider when use_vector_model_profile is true and profile exists" do
        @setting.update_columns(use_vector_model_profile: true, vector_model_profile_id: @vector_profile.id)
        provider = @llm_provider.get_vector_llm_provider

        assert_not_nil provider
        assert_instance_of RedmineAiHelper::LlmClient::OpenAiProvider, provider
        assert_equal @vector_profile.llm_model, provider.model_name
      end

      should "fallback to normal provider when use_vector_model_profile is true but profile_id is blank" do
        @setting.update_columns(use_vector_model_profile: true, vector_model_profile_id: nil)
        normal_provider = @llm_provider.get_llm_provider
        vector_provider = @llm_provider.get_vector_llm_provider

        assert_equal normal_provider.class, vector_provider.class
        assert_equal normal_provider.model_name, vector_provider.model_name
      end

      should "raise ActiveRecord::RecordNotFound when referenced profile is deleted" do
        @setting.update_columns(use_vector_model_profile: true, vector_model_profile_id: 999999)
        assert_raises(ActiveRecord::RecordNotFound) do
          @llm_provider.get_vector_llm_provider
        end
      end
    end

    context "test_embedding" do
      setup do
        @profile = AiHelperSetting.find_or_create.model_profile
        @provider = mock("provider")
        @llm_provider.stubs(:provider_for_profile)
          .with(@profile, request_options: { request_timeout: 10, max_retries: 0 })
          .returns(@provider)
      end

      should "embed the fixed text once with a 10-second timeout and no retries and return the dimension" do
        @provider.expects(:embed)
          .with(RedmineAiHelper::LlmProvider::EMBEDDING_TEST_TEXT, embedding_model: "x")
          .once.returns([ 0.1, 0.2, 0.3 ])

        assert_equal 3, @llm_provider.test_embedding(profile: @profile, embedding_model: "x")
      end

      should "pass nil as the embedding model when it is blank" do
        @provider.expects(:embed)
          .with(RedmineAiHelper::LlmProvider::EMBEDDING_TEST_TEXT, embedding_model: nil)
          .returns([ 0.1 ])

        assert_equal 1, @llm_provider.test_embedding(profile: @profile, embedding_model: "")
      end

      should "raise UnexpectedEmbeddingResponseError when no numeric vector is returned" do
        [ [], nil, [ [ 0.1 ] ], [ 0.1, nil ] ].each do |vectors|
          @provider.stubs(:embed).returns(vectors)

          error = assert_raises(RedmineAiHelper::LlmProvider::UnexpectedEmbeddingResponseError) do
            @llm_provider.test_embedding(profile: @profile, embedding_model: "x")
          end
          assert_equal I18n.t("ai_helper.vector_search.messages.unexpected_embedding_response"), error.message
        end
      end

      should "propagate provider errors unchanged" do
        [ RubyLLM::UnauthorizedError.new("bad key"), build_connection_error(:read_timeout) ].each do |error|
          @provider.stubs(:embed).raises(error)

          raised = assert_raises(error.class) do
            @llm_provider.test_embedding(profile: @profile, embedding_model: "x")
          end
          assert_same error, raised
        end
      end

      should "define the test constants" do
        assert_equal 10, RedmineAiHelper::LlmProvider::EMBEDDING_TEST_TIMEOUT
        assert_equal "connection test", RedmineAiHelper::LlmProvider::EMBEDDING_TEST_TEXT
      end
    end

    context "get_llm_provider" do
      setup do
        @setting = AiHelperSetting.find_or_create
      end
      teardown do
        @setting.model_profile.llm_type = "OpenAI"
        @setting.model_profile.save!
      end

      should "return OpenAiProvider when OpenAI is selected" do
        @setting.model_profile.llm_type = "OpenAI"
        @setting.model_profile.save!

        provider = @llm_provider.get_llm_provider

        assert_instance_of RedmineAiHelper::LlmClient::OpenAiProvider, provider
      end

      should "return GeminiProvider when Gemini is selected" do
        @setting.model_profile.llm_type = "Gemini"
        @setting.model_profile.save!
        provider = @llm_provider.get_llm_provider

        assert_instance_of RedmineAiHelper::LlmClient::GeminiProvider, provider
      end

      should "raise NotImplementedError when Anthropic is selected" do
        @setting.model_profile.llm_type = "Anthropic"
        @setting.model_profile.save!
        provider = @llm_provider.get_llm_provider

        assert_instance_of RedmineAiHelper::LlmClient::AnthropicProvider, provider
      end

      should "raise NotImplementedError when an unknown LLM is selected" do
        @setting.model_profile.llm_type = "Unknown"
        @setting.model_profile.save!
        assert_raises(NotImplementedError) do
          @llm_provider.get_llm_provider
        end
      end
    end

    context "request_options pass-through" do
      setup do
        @setting = AiHelperSetting.find_or_create
        @profile = @setting.model_profile
        @profile.llm_type = "OpenAI"
        @profile.save!
        @request_options = { request_timeout: 30, max_retries: 0 }
      end

      should "hand request_options to the provider built by get_llm_provider" do
        RedmineAiHelper::LlmClient::OpenAiProvider.expects(:new)
          .with(model_profile: @profile, request_options: @request_options)
          .returns(:completion_provider)

        assert_equal :completion_provider, @llm_provider.get_llm_provider(request_options: @request_options)
      end

      should "hand request_options to the provider built by provider_for_profile" do
        RedmineAiHelper::LlmClient::OpenAiProvider.expects(:new)
          .with(model_profile: @profile, request_options: @request_options)
          .returns(:completion_provider)

        assert_equal :completion_provider, @llm_provider.provider_for_profile(@profile, request_options: @request_options)
      end

      should "pass nil when request_options is omitted" do
        RedmineAiHelper::LlmClient::OpenAiProvider.expects(:new)
          .with(model_profile: @profile, request_options: nil)
          .returns(:plain_provider)

        assert_equal :plain_provider, @llm_provider.get_llm_provider
      end

      should "still build a working provider when request_options is omitted" do
        assert_instance_of RedmineAiHelper::LlmClient::OpenAiProvider, @llm_provider.get_llm_provider
      end
    end
  end
end
