require_relative "../test_helper"

class AiHelperModelProfilesControllerTest < ActionController::TestCase
  setup do
    AiHelperModelProfile.delete_all
    @request.session[:user_id] = 1 # Assuming user with ID 1 is an admin
    @model_profile = AiHelperModelProfile.create!(name: "Test Profile", access_key: "test_key", llm_type: "OpenAI", llm_model: "gpt-3.5-turbo")
  end

  should "show model profile" do
    get :show, params: { id: @model_profile.id }

    assert_response :success
    assert_template partial: "_show"
    assert_not_nil assigns(:model_profile)
  end

  should "get new model profile form" do
    get :new

    assert_response :success
    assert_template :new
    assert_not_nil assigns(:model_profile)
  end

  should "render connection test result as a live region" do
    get :new

    assert_select "span#ai-helper-test-connection-result[role=status][aria-live=polite]", 1
  end

  should "create model profile with valid attributes" do
    assert_difference("AiHelperModelProfile.count", 1) do
      post :create, params: { ai_helper_model_profile: { name: "New Profile", access_key: "new_key", llm_type: "OpenAI", llm_model: "model" } }
    end
    assert_redirected_to ai_helper_setting_path(tab: "model")
  end

  should "not create model profile with invalid attributes" do
    assert_no_difference("AiHelperModelProfile.count") do
      post :create, params: { ai_helper_model_profile: { name: "", access_key: "" } }
    end
    assert_response :success
    assert_template :new
  end

  should "get edit model profile form" do
    get :edit, params: { id: @model_profile.id }

    assert_response :success
    assert_template :edit
    assert_not_nil assigns(:model_profile)
  end

  should "update model profile with valid attributes" do
    patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { name: "Updated Profile" } }

    assert_redirected_to ai_helper_setting_path(tab: "model")
    @model_profile.reload

    assert_equal "Updated Profile", @model_profile.name
  end

  context "with optional temperature" do
    should "create model profile with blank temperature" do
      assert_difference("AiHelperModelProfile.count", 1) do
        post :create, params: { ai_helper_model_profile: { name: "Blank Temp Profile", access_key: "key", llm_type: "OpenAI", llm_model: "model", temperature: "" } }
      end

      profile = AiHelperModelProfile.find_by(name: "Blank Temp Profile")

      assert_not_nil profile
      assert_nil profile.temperature
    end

    should "update model profile to blank temperature" do
      patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { temperature: "" } }

      assert_redirected_to ai_helper_setting_path(tab: "model")
      assert_nil @model_profile.reload.temperature
    end

    should "render new form with empty temperature field without required attribute" do
      get :new

      assert_response :success
      assert_select "input[name=?]", "ai_helper_model_profile[temperature]", 1
      # FR-006: the field must not be required. Redmine's labelled form builder
      # marks required fields with a span.required in the label, not an input
      # attribute; llm_model is the positive control for that marker.
      assert_select "label[for=ai_helper_model_profile_llm_model] span.required", 1
      assert_select "label[for=ai_helper_model_profile_temperature] span.required", 0
      # FR-011: the field must start empty
      assert_select "input[name=?][value]:not([value=''])", "ai_helper_model_profile[temperature]", 0
    end

    should "show model profile without temperature" do
      @model_profile.update_column(:temperature, nil)

      get :show, params: { id: @model_profile.id }

      assert_response :success
      label = AiHelperModelProfile.human_attribute_name(:temperature)
      paragraph = css_select("p").find { |p| p.at_css("label")&.text == label }

      assert_not_nil paragraph, "Temperature section should be rendered"
      # FR-007: the value is blank, so the paragraph contains only the label
      assert_equal label, paragraph.text.strip
    end

    should "copy model profile without temperature keeps the copy unset" do
      @model_profile.update_column(:temperature, nil)

      post :copy, params: { id: @model_profile.id, name: "Copied Blank Temp" }

      assert_response :success
      copied = AiHelperModelProfile.find_by(name: "Copied Blank Temp")

      assert_not_nil copied
      assert_nil copied.temperature
    end
  end

  should "not update model profile with invalid attributes" do
    patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { name: "" } }

    assert_response :success
    assert_template :edit
    @model_profile.reload

    assert_not_equal "", @model_profile.name
  end

  should "destroy model profile" do
    assert_difference("AiHelperModelProfile.count", -1) do
      delete :destroy, params: { id: @model_profile.id }
    end
    assert_redirected_to ai_helper_setting_path(tab: "model")
  end

  should "handle destroy for non-existent model profile" do
    assert_no_difference("AiHelperModelProfile.count") do
      delete :destroy, params: { id: 9999 } # Non-existent ID
    end
    assert_response :not_found
  end

  should "reject create without CSRF token when forgery protection is enabled" do
    ActionController::Base.allow_forgery_protection = true
    begin
      post :create, params: { ai_helper_model_profile: { name: "New", access_key: "key", llm_type: "OpenAI", llm_model: "model" } }

      assert_includes [ 403, 422 ], response.code.to_i
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  should "reject destroy without CSRF token when forgery protection is enabled" do
    ActionController::Base.allow_forgery_protection = true
    begin
      delete :destroy, params: { id: @model_profile.id }

      assert_includes [ 403, 422 ], response.code.to_i
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  should "reject JSON format create without CSRF token" do
    ActionController::Base.allow_forgery_protection = true
    begin
      post :create, params: { ai_helper_model_profile: { name: "New", access_key: "key", llm_type: "OpenAI", llm_model: "model" }, format: :json }

      assert_includes [ 403, 422 ], response.code.to_i
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  should "reject JSON format destroy without CSRF token" do
    ActionController::Base.allow_forgery_protection = true
    begin
      delete :destroy, params: { id: @model_profile.id, format: :json }

      assert_includes [ 403, 422 ], response.code.to_i
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  # T005: valid params for new profile returns { success: true }
  should "return success JSON when valid params are submitted for new profile" do
    provider_mock = mock("provider")
    chat_mock = mock("chat")
    chat_mock.expects(:ask).with("hi").returns(mock("message"))
    provider_mock.expects(:create_chat).returns(chat_mock)
    RedmineAiHelper::LlmProvider.expects(:provider_for_profile).returns(provider_mock)

    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: "real_key"
      }
    }

    assert_response :success
    json = JSON.parse(response.body)

    assert_equal true, json["success"]
  end

  context "max_tokens validation" do
    setup do
      @params = { llm_type: "OpenAI", llm_model: "gpt-3.5-turbo", access_key: "real_key" }
    end

    should "not create a profile with a non-numeric max_tokens" do
      assert_no_difference("AiHelperModelProfile.count") do
        post :create, params: { ai_helper_model_profile: @params.merge(name: "Bad", max_tokens: "abc") }
      end
      assert_template :new
    end

    should "not update a profile that keeps a stored zero max_tokens" do
      @model_profile.update_column(:max_tokens, 0)

      post :update, params: { id: @model_profile.id, ai_helper_model_profile: { max_tokens: "0" } }

      assert_template :edit
    end

    { "blank" => [ "", nil ], "a positive integer" => [ "1024", 1024 ] }.each do |label, (submitted, saved)|
      should "repair a stored zero max_tokens with #{label}" do
        @model_profile.update_column(:max_tokens, 0)

        post :update, params: { id: @model_profile.id, ai_helper_model_profile: { max_tokens: submitted } }

        assert_response :redirect
        stored = @model_profile.reload.max_tokens
        saved.nil? ? assert_nil(stored) : assert_equal(saved, stored)
      end
    end

    should "not copy a profile with a stored zero max_tokens" do
      @model_profile.update_column(:max_tokens, 0)

      assert_no_difference("AiHelperModelProfile.count") do
        post :copy, params: { id: @model_profile.id, name: "Copied" }
      end

      assert_response :unprocessable_entity
      expected = AiHelperModelProfile.new(max_tokens: "0").tap(&:valid?).errors.full_messages_for(:max_tokens)
      assert_equal expected, JSON.parse(response.body)["errors"]
    end

    INVALID_MAX_TOKENS_INPUTS.each do |value|
      should "fail the connection test without calling the LLM for #{value.inspect}" do
        RedmineAiHelper::LlmProvider.expects(:provider_for_profile).never
        saved = AiHelperModelProfile.new(@params.merge(name: "Save attempt", max_tokens: value))
        assert_not saved.save

        post :test_connection, params: { ai_helper_model_profile: @params.merge(max_tokens: value) }

        assert_response :unprocessable_entity
        json = JSON.parse(response.body)
        assert_equal false, json["success"]
        assert_equal saved.errors.full_messages_for(:max_tokens).join(", "), json["error"]
      end
    end

    should "run the connection test without a cap for a blank max_tokens" do
      tested = capture_tested_profile

      post :test_connection, params: { ai_helper_model_profile: @params.merge(max_tokens: "") }

      assert_response :success
      assert_nil tested.first.max_tokens
    end

    should "run the connection test with a positive max_tokens" do
      tested = capture_tested_profile

      post :test_connection, params: { ai_helper_model_profile: @params.merge(max_tokens: "1024") }

      assert_response :success
      assert_equal 1024, tested.first.max_tokens
    end
  end

  context "api_protocol" do
    setup do
      @params = { llm_type: "OpenAI", llm_model: "gpt-3.5-turbo", access_key: "real_key" }
    end

    # US3-1/FR-004: the radio buttons sit between the base URI and the HTTP
    # proxy, exactly where the ERB renders them.
    should "render the api_protocol radios after the base URI on the new form" do
      get :new

      assert_response :success
      ids = css_select("p").map { |p| p["id"] }
      base_index = ids.index("ai-helper-model-base-uri")
      protocol_index = ids.index("ai-helper-model-api-protocol")
      proxy_index = ids.index("ai-helper-model-http-proxy")

      assert_equal base_index + 1, protocol_index, "the api_protocol field must follow the base URI"
      assert_equal protocol_index + 1, proxy_index, "the api_protocol field must precede the HTTP proxy"
      assert_select "p#ai-helper-model-api-protocol input[type=radio]", AiHelperModelProfile::API_PROTOCOLS.size
      # FR-009: a new profile starts with the Responses API
      assert_select "p#ai-helper-model-api-protocol input[value=responses][checked=checked]", 1
      assert_select "p#ai-helper-model-api-protocol input[value=chat_completions][checked=checked]", 0
      # FR-004/FR-012: each option carries its localized label with the endpoint
      assert_select "p#ai-helper-model-api-protocol label.block", text: /Chat Completions API \(\/chat\/completions\)/
      assert_select "p#ai-helper-model-api-protocol label.block", text: /Responses API \(\/responses\)/
    end

    should "select the saved api_protocol on the edit form" do
      @model_profile.update!(llm_type: "OpenAICompatible", base_uri: "https://x.example/v1", api_protocol: "chat_completions")

      get :edit, params: { id: @model_profile.id }

      assert_select "p#ai-helper-model-api-protocol input[value=chat_completions][checked=checked]", 1
      assert_select "p#ai-helper-model-api-protocol input[value=responses][checked=checked]", 0
    end

    should "save api_protocol on create" do
      post :create, params: { ai_helper_model_profile: @params.merge(name: "Proto Profile", api_protocol: "chat_completions") }

      assert_redirected_to ai_helper_setting_path(tab: "model")
      assert_equal "chat_completions", AiHelperModelProfile.find_by(name: "Proto Profile").api_protocol
    end

    should "save api_protocol on update" do
      @model_profile.update_column(:api_protocol, "responses")

      patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { api_protocol: "chat_completions" } }

      assert_redirected_to ai_helper_setting_path(tab: "model")
      assert_equal "chat_completions", @model_profile.reload.api_protocol
    end

    should "not create a profile with an unknown api_protocol and show the error" do
      assert_no_difference("AiHelperModelProfile.count") do
        post :create, params: { ai_helper_model_profile: @params.merge(name: "Bad", api_protocol: "foo") }
      end
      assert_template :new
      expected = AiHelperModelProfile.new(api_protocol: "foo").tap(&:valid?).errors.full_messages_for(:api_protocol).join(", ")

      assert_select "#errorExplanation", text: /#{Regexp.escape(expected)}/
    end

    should "not update a profile with an unknown api_protocol" do
      patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { api_protocol: "foo" } }

      assert_template :edit
      assert_equal "responses", @model_profile.reload.api_protocol
    end

    should "pass the submitted api_protocol to the provider (FR-005)" do
      tested = capture_tested_profile

      post :test_connection, params: { ai_helper_model_profile: @params.merge(api_protocol: "chat_completions") }

      assert_response :success
      assert_equal "chat_completions", tested.first.api_protocol
    end

    # CRF-010: from the connection test action down to the request URL
    should "send the connection test of a Chat Completions profile to /chat/completions (SC-001)" do
      base_uri = "https://compat.example/v1"
      params = { llm_type: "OpenAICompatible", llm_model: "my-model", access_key: "real_key",
                 base_uri: base_uri, api_protocol: "chat_completions" }
      requests = capture_http_requests(base_uri) do
        post :test_connection, params: { ai_helper_model_profile: params }
      end

      assert_equal([ "#{base_uri}/chat/completions" ], requests.map { |r| r[:url] })
    end

    should "send the connection test of a Responses profile to /responses (SC-001)" do
      base_uri = "https://compat.example/v1"
      params = { llm_type: "OpenAICompatible", llm_model: "my-model", access_key: "real_key",
                 base_uri: base_uri, api_protocol: "responses" }
      requests = capture_http_requests(base_uri) do
        post :test_connection, params: { ai_helper_model_profile: params }
      end

      assert_equal([ "#{base_uri}/responses" ], requests.map { |r| r[:url] })
    end

    should "fail the connection test without calling the LLM for an unknown api_protocol (FR-006)" do
      RedmineAiHelper::LlmProvider.expects(:provider_for_profile).never
      saved = AiHelperModelProfile.new(@params.merge(name: "Save attempt", api_protocol: "foo"))
      assert_not saved.save

      post :test_connection, params: { ai_helper_model_profile: @params.merge(api_protocol: "foo") }

      assert_response :unprocessable_entity
      json = JSON.parse(response.body)
      assert_equal false, json["success"]
      # FR-006: the connection test reports the same sentence as saving
      assert_equal saved.errors.full_messages_for(:api_protocol).join(", "), json["error"]
    end

    should "run the connection test with the responses default when api_protocol is not sent" do
      tested = capture_tested_profile

      post :test_connection, params: { ai_helper_model_profile: @params }

      assert_response :success
      assert_equal "responses", tested.first.api_protocol
    end

    # US3-5/FR-007: the API type shows on the detail view of an
    # OpenAI-compatible profile only
    should "show the API type with the option label for an OpenAI-compatible profile" do
      @model_profile.update!(llm_type: "OpenAICompatible", base_uri: "https://x.example/v1", api_protocol: "chat_completions")

      get :show, params: { id: @model_profile.id }

      assert_response :success
      label = AiHelperModelProfile.human_attribute_name(:api_protocol)
      paragraph = css_select("p").find { |p| p.at_css("label")&.text == label }

      assert_not_nil paragraph, "API type section should be rendered"
      assert_includes paragraph.text, I18n.t("ai_helper.model_profiles.api_protocols.chat_completions")
    end

    should "not show the API type for another LLM type" do
      get :show, params: { id: @model_profile.id }

      label = AiHelperModelProfile.human_attribute_name(:api_protocol)

      assert_select "p label", minimum: 1 # the searched region was rendered
      assert(css_select("p").none? { |p| p.at_css("label")&.text&.casecmp?(label) })
      AiHelperModelProfile::API_PROTOCOLS.each do |protocol|
        assert_no_match(/#{Regexp.escape(AiHelperModelProfile.api_protocol_label(protocol))}/, css_select("p").map(&:text).join)
      end
    end

    # FR-008: the copy keeps the API type
    should "copy the api_protocol to the new profile" do
      @model_profile.update!(llm_type: "OpenAICompatible", base_uri: "https://x.example/v1", api_protocol: "chat_completions")

      post :copy, params: { id: @model_profile.id, name: "Copied Proto" }

      assert_response :success
      assert_equal "chat_completions", AiHelperModelProfile.find_by(name: "Copied Proto").api_protocol
    end
  end

  context "test_connection with optional temperature" do
    should "not fill in temperature when it is blank (FR-004)" do
      tested = capture_tested_profile(forbid: :with_temperature)

      post :test_connection, params: {
        ai_helper_model_profile: {
          llm_type: "OpenAI",
          llm_model: "gpt-3.5-turbo",
          access_key: "real_key",
          temperature: ""
        }
      }

      assert_response :success
      json = JSON.parse(response.body)

      assert_equal true, json["success"]
      assert_equal 1, tested.size
      assert_nil tested.first.temperature
    end

    should "use the submitted temperature when it is present" do
      tested = capture_tested_profile

      post :test_connection, params: {
        ai_helper_model_profile: {
          llm_type: "OpenAI",
          llm_model: "gpt-3.5-turbo",
          access_key: "real_key",
          temperature: "0.7"
        }
      }

      assert_response :success
      json = JSON.parse(response.body)

      assert_equal true, json["success"]
      assert_in_delta(0.7, tested.first.temperature)
    end
  end

  # T006: LLM raises exception returns { success: false, error: "..." }
  should "return failure JSON when LLM raises an exception" do
    provider_mock = mock("provider")
    chat_mock = mock("chat")
    chat_mock.expects(:ask).with("hi").raises(StandardError, "connection refused")
    provider_mock.expects(:create_chat).returns(chat_mock)
    RedmineAiHelper::LlmProvider.expects(:provider_for_profile).returns(provider_mock)

    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: "real_key"
      }
    }

    assert_response :internal_server_error
    json = JSON.parse(response.body)

    assert_equal false, json["success"]
    assert_includes json["error"], "connection refused"
  end

  # T007: missing required fields returns 422 with { success: false, error: "..." }
  should "return 422 when required fields are missing" do
    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "",
        access_key: "real_key"
      }
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)

    assert_equal false, json["success"]
    assert_predicate json["error"], :present?
  end

  # T008: non-admin user is denied access
  should "deny access to non-admin user" do
    @request.session[:user_id] = 2 # non-admin user
    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: "real_key"
      }
    }

    assert_response :forbidden
  end

  # T009: missing CSRF token returns 422
  should "return 422 for test_connection without CSRF token when forgery protection is enabled" do
    ActionController::Base.allow_forgery_protection = true
    begin
      post :test_connection, params: {
        ai_helper_model_profile: {
          llm_type: "OpenAI",
          llm_model: "gpt-3.5-turbo",
          access_key: "real_key"
        }
      }

      assert_includes [ 403, 422 ], response.code.to_i
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  # T013: dummy key + valid id → uses DB access key
  should "use DB access key when dummy key is submitted with a valid profile id" do
    provider_mock = mock("provider")
    chat_mock = mock("chat")
    chat_mock.expects(:ask).with("hi").returns(mock("message"))
    provider_mock.expects(:create_chat).returns(chat_mock)
    RedmineAiHelper::LlmProvider.expects(:provider_for_profile).with do |profile|
      profile.access_key == "test_key"
    end.returns(provider_mock)

    post :test_connection, params: {
      id: @model_profile.id,
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: AiHelperModelProfilesController::DUMMY_ACCESS_KEY
      }
    }

    assert_response :success
    json = JSON.parse(response.body)

    assert_equal true, json["success"]
  end

  # T014: non-dummy key + valid id → uses provided key (not DB key)
  should "use provided access key when non-dummy key is submitted with a valid profile id" do
    provider_mock = mock("provider")
    chat_mock = mock("chat")
    chat_mock.expects(:ask).with("hi").returns(mock("message"))
    provider_mock.expects(:create_chat).returns(chat_mock)
    RedmineAiHelper::LlmProvider.expects(:provider_for_profile).with do |profile|
      profile.access_key == "new_real_key"
    end.returns(provider_mock)

    post :test_connection, params: {
      id: @model_profile.id,
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: "new_real_key"
      }
    }

    assert_response :success
    json = JSON.parse(response.body)

    assert_equal true, json["success"]
  end

  # T010: missing base_uri for OpenAICompatible returns 422
  should "return 422 when base_uri is missing for OpenAICompatible" do
    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAICompatible",
        llm_model: "some-model",
        access_key: "key",
        base_uri: ""
      }
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)

    assert_equal false, json["success"]
    assert_predicate json["error"], :present?
  end

  # T011: missing base_uri for AzureOpenAi returns 422
  should "return 422 when base_uri is missing for AzureOpenAi" do
    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "AzureOpenAi",
        llm_model: "gpt-4",
        access_key: "key",
        base_uri: ""
      }
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)

    assert_equal false, json["success"]
    assert_predicate json["error"], :present?
  end

  # T028 [US2]: unregistered model → list_models is called → test_connection succeeds
  should "auto-fetch model via list_models when model is not in registry during test_connection" do
    unregistered_model_id = "gpt-unregistered-controller-test-888"
    RubyLLM.models.instance_variable_get(:@models).reject! { |m| m.id == unregistered_model_id }

    unregistered_profile = AiHelperModelProfile.create!(
      name: "Unregistered Controller Test Profile",
      llm_type: "OpenAI",
      llm_model: unregistered_model_id,
      access_key: "test_key"
    )

    begin
      # Return a real OpenAiProvider so ensure_model_registered! runs through it
      real_provider = RedmineAiHelper::LlmClient::OpenAiProvider.new(model_profile: unregistered_profile)
      RedmineAiHelper::LlmProvider.stubs(:provider_for_profile).returns(real_provider)

      # Stub list_models on any OpenAI provider instance (triggered by fetch_and_register_model!)
      fetched_model = RubyLLM::Model.new(
        id: unregistered_model_id, provider: "openai", name: "GPT Unregistered Controller Test"
      )
      RubyLLM::Providers::OpenAI.any_instance.expects(:list_models).at_least_once.returns([ fetched_model ])

      # Stub chat.ask to avoid real API calls
      RubyLLM::Chat.any_instance.stubs(:ask).returns(stub("message"))

      post :test_connection, params: {
        ai_helper_model_profile: {
          llm_type: "OpenAI",
          llm_model: unregistered_model_id,
          access_key: "test_key"
        }
      }

      assert_response :success
      json = JSON.parse(response.body)

      assert_equal true, json["success"]
    ensure
      unregistered_profile.destroy
      RubyLLM.models.instance_variable_get(:@models).reject! { |m| m.id == unregistered_model_id }
    end
  end

  context "prompt caching setting" do
    should "show a checked prompt caching checkbox on the new form" do
      get :new

      assert_response :success
      assert_select "p#ai-helper-model-prompt-caching input[type=checkbox][name='ai_helper_model_profile[prompt_caching_enabled]'][checked=checked]", 1
    end

    should "save prompt_caching_enabled on create" do
      post :create, params: { ai_helper_model_profile: { name: "Anthropic NoCache", access_key: "k", llm_type: "Anthropic", llm_model: "claude", prompt_caching_enabled: "0" } }

      assert_equal false, AiHelperModelProfile.find_by(name: "Anthropic NoCache").prompt_caching_enabled
    end

    should "save prompt_caching_enabled on update" do
      patch :update, params: { id: @model_profile.id, ai_helper_model_profile: { prompt_caching_enabled: "0" } }

      assert_equal false, @model_profile.reload.prompt_caching_enabled
    end

    should "show the setting in the detail view for Anthropic only" do
      anthropic = AiHelperModelProfile.create!(name: "Anthropic Show", access_key: "k", llm_type: "Anthropic", llm_model: "claude", prompt_caching_enabled: false)
      get :show, params: { id: anthropic.id }

      assert_response :success
      assert_select "label", text: AiHelperModelProfile.human_attribute_name(:prompt_caching_enabled)
      assert_select "p", text: /#{Regexp.escape(I18n.t(:general_text_No))}/

      get :show, params: { id: @model_profile.id }

      assert_select "label", text: AiHelperModelProfile.human_attribute_name(:prompt_caching_enabled), count: 0
    end

    should "copy prompt_caching_enabled" do
      @model_profile.update!(prompt_caching_enabled: false)
      post :copy, params: { id: @model_profile.id, name: "Copied NoCache" }

      assert_equal false, AiHelperModelProfile.find_by(name: "Copied NoCache").prompt_caching_enabled
    end

    should "build the test connection profile from the submitted value" do
      tested = capture_tested_profile

      post :test_connection, params: { ai_helper_model_profile: { llm_type: "Anthropic", llm_model: "claude", access_key: "k", prompt_caching_enabled: "0" } }

      assert_equal false, tested.first.prompt_caching_enabled
    end
  end

  context "copy action" do
    should "copy model profile with valid name" do
      assert_difference("AiHelperModelProfile.count", 1) do
        post :copy, params: { id: @model_profile.id, name: "Copied Profile" }
      end
      assert_response :success
      response_json = JSON.parse(response.body)

      assert response_json["success"]
      assert_equal flash[:notice], I18n.t(:notice_successful_create)

      copied = AiHelperModelProfile.find_by(name: "Copied Profile")

      assert_not_nil copied
      assert_equal @model_profile.llm_type, copied.llm_type
      assert_equal @model_profile.access_key, copied.access_key
      assert_equal @model_profile.llm_model, copied.llm_model
    end

    should "not copy model profile with blank name" do
      assert_no_difference("AiHelperModelProfile.count") do
        post :copy, params: { id: @model_profile.id, name: "" }
      end
      assert_response :unprocessable_entity
      response_json = JSON.parse(response.body)

      assert_not response_json["success"]
      assert_predicate response_json["errors"], :present?
    end

    should "not copy model profile with duplicate name" do
      AiHelperModelProfile.create!(name: "Existing Profile", access_key: "key2",
                                    llm_type: "OpenAI", llm_model: "gpt-4")
      assert_no_difference("AiHelperModelProfile.count") do
        post :copy, params: { id: @model_profile.id, name: "Existing Profile" }
      end
      assert_response :unprocessable_entity
      response_json = JSON.parse(response.body)

      assert_not response_json["success"]
    end

    should "return 404 for non-existent source profile" do
      post :copy, params: { id: 9999, name: "New Profile" }

      assert_response :not_found
    end
  end

  # T015: dummy key without id → returns 422 validation error
  should "return 422 when dummy key is submitted without a profile id" do
    post :test_connection, params: {
      ai_helper_model_profile: {
        llm_type: "OpenAI",
        llm_model: "gpt-3.5-turbo",
        access_key: AiHelperModelProfilesController::DUMMY_ACCESS_KEY
      }
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)

    assert_equal false, json["success"]
    assert_predicate json["error"], :present?
  end

  private

  # Stubs the provider used by the connection test.
  # @param forbid [Symbol, nil] a chat method that must not be called
  # @return [Array<AiHelperModelProfile>] receives the profile built from the form
  def capture_tested_profile(forbid: nil)
    tested = []
    chat = mock("chat")
    chat.expects(forbid).never if forbid
    chat.expects(:ask).with("hi").returns(mock("message"))
    provider = mock("provider")
    provider.expects(:create_chat).returns(chat)
    RedmineAiHelper::LlmProvider.expects(:provider_for_profile).with do |profile|
      tested << profile
      true
    end.returns(provider)
    tested
  end
end
