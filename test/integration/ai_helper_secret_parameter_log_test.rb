# frozen_string_literal: true

require_relative "../test_helper"

# The API keys sent from the admin screens (model profile + Qdrant settings)
# must not reach the Redmine log: neither the request log "Parameters:" line
# nor, at log level debug, the SQL log bind values (spec 107, C-5, C-7).
class AiHelperSecretParameterLogTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :user_preferences, :roles, :members, :member_roles

  setup do
    AiHelperModelProfile.delete_all
    log_user("admin", "admin")
  end

  context "model profile create" do
    # C-5a: the key is saved, but neither the request log nor the INSERT bind
    # values contain it; the non-secret llm_model stays visible (FR-005).
    should "not log the access key" do
      log = capture_logs do
        assert_difference("AiHelperModelProfile.count", 1) do
          post ai_helper_model_profiles_create_path, params: {
            ai_helper_model_profile: {
              name: "Log Check Profile",
              access_key: "sk-log-create-unique-42",
              llm_type: "OpenAI",
              llm_model: "gpt-log-visible-model"
            }
          }
        end
      end

      profile = AiHelperModelProfile.find_by(name: "Log Check Profile")

      assert_not_nil profile
      assert_equal "sk-log-create-unique-42", profile.access_key
      assert_log_hides_secret(log, "access_key", "sk-log-create-unique-42")
      assert_includes log, "gpt-log-visible-model"
      assert_sql_binds_filtered(log, "access_key")
    end
  end

  context "model profile update" do
    # C-5b: a new key is saved and hidden in the request log and the UPDATE
    # bind values.
    should "not log the new access key" do
      profile = AiHelperModelProfile.create!(name: "Update Log Profile", access_key: "old-key",
                                             llm_type: "OpenAI", llm_model: "gpt-4o")
      log = capture_logs do
        post ai_helper_model_profiles_update_path(id: profile.id), params: {
          ai_helper_model_profile: { access_key: "sk-log-update-unique-43" }
        }
      end

      assert_redirected_to ai_helper_setting_path(tab: "model")
      assert_equal "sk-log-update-unique-43", profile.reload.access_key
      assert_log_hides_secret(log, "access_key", "sk-log-update-unique-43")
      assert_sql_binds_filtered(log, "access_key")
    end

    # C-7: a dummy key keeps the stored key (FR-005, unchanged behaviour).
    should "keep the stored access key when a dummy key is submitted" do
      profile = AiHelperModelProfile.create!(name: "Dummy Key Profile", access_key: "stored-key-123",
                                             llm_type: "OpenAI", llm_model: "gpt-4o")
      post ai_helper_model_profiles_update_path(id: profile.id), params: {
        ai_helper_model_profile: { access_key: AiHelperModelProfilesController::DUMMY_ACCESS_KEY }
      }

      assert_redirected_to ai_helper_setting_path(tab: "model")
      assert_equal "stored-key-123", profile.reload.access_key
    end
  end

  context "model profile test_connection" do
    # C-5c: the submitted key is hidden in the request log while the mocked
    # provider answers (the stub is the one used by the functional tests).
    should "not log the access key" do
      provider = mock("provider")
      chat = mock("chat")
      chat.expects(:ask).with("hi").returns(mock("message"))
      provider.expects(:create_chat).returns(chat)
      RedmineAiHelper::LlmProvider.expects(:provider_for_profile).returns(provider)

      log = capture_logs do
        post ai_helper_model_profiles_test_connection_path, params: {
          ai_helper_model_profile: {
            llm_type: "OpenAI",
            llm_model: "gpt-4o",
            access_key: "sk-log-test-conn-unique-44"
          }
        }
      end

      assert_response :success
      json = response.parsed_body

      assert_equal true, json["success"]
      assert_log_hides_secret(log, "access_key", "sk-log-test-conn-unique-44")
    end
  end

  context "settings update" do
    # C-6a: the Qdrant key is saved, hidden in the request log and the UPDATE
    # bind values; the non-secret vector_search_uri stays visible (FR-005).
    should "not log the Qdrant API key" do
      log = capture_logs do
        post ai_helper_setting_update_path, params: {
          ai_helper_setting: {
            vector_search_api_key: "qdrant-log-save-unique-45",
            vector_search_uri: "http://qdrant-visible:6333"
          }
        }
      end

      setting = AiHelperSetting.find_or_create

      assert_equal "qdrant-log-save-unique-45", setting.vector_search_api_key
      assert_log_hides_secret(log, "vector_search_api_key", "qdrant-log-save-unique-45")
      assert_includes log, "http://qdrant-visible:6333"
      assert_sql_binds_filtered(log, "vector_search_api_key")
    end
  end

  context "settings test_vector_connection" do
    # C-6b: the submitted Qdrant key is hidden in the request log while the
    # mocked Qdrant client answers.
    should "not log the Qdrant API key" do
      RedmineAiHelper::Vector::Qdrant.expects(:test_connection)
                                    .with(url: "http://qdrant:6333", api_key: "qdrant-log-test-unique-46")
                                    .returns(true)

      log = capture_logs do
        post ai_helper_settings_test_vector_connection_path, params: {
          ai_helper_setting: {
            vector_search_uri: "http://qdrant:6333",
            vector_search_api_key: "qdrant-log-test-unique-46"
          }
        }
      end

      assert_response :success
      json = response.parsed_body

      assert_equal true, json["success"]
      assert_log_hides_secret(log, "vector_search_api_key", "qdrant-log-test-unique-46")
    end
  end

  private

  # Swaps the request log and the SQL log for one StringIO logger at :debug
  # and returns everything written during the block (research R-003). Both
  # loggers are restored even when the block raises.
  # @return [String] the captured log text
  def capture_logs
    io = StringIO.new
    logger = Logger.new(io)
    logger.level = Logger::DEBUG
    saved_action_controller = ActionController::Base.logger
    saved_active_record = ActiveRecord::Base.logger
    ActionController::Base.logger = logger
    ActiveRecord::Base.logger = logger
    begin
      yield
      io.string
    ensure
      begin
        ActionController::Base.logger = saved_action_controller
      ensure
        ActiveRecord::Base.logger = saved_active_record
      end
    end
  end

  # Asserts the captured log hides a submitted secret: the value occurs 0
  # times and the "Parameters:" line shows the filtered placeholder for the
  # parameter name.
  # @param log [String] the captured log text
  # @param name [String] the secret parameter's name
  # @param value [String] the unique secret value submitted with the request
  def assert_log_hides_secret(log, name, value)
    params_line = log.lines.find { |line| line.include?("Parameters:") }

    assert_not_nil params_line, "the request log has no Parameters: line"
    assert_not_includes params_line, value
    # Without prepared statements (mysql2/trilogy default) Rails writes the
    # value into the SQL text, which no filter list reaches (ADR-089), so the
    # whole log can only be checked when values travel as bind values.
    assert_not_includes log, value if prepared_statements?
    assert_includes params_line, name
    assert_includes params_line, "[FILTERED]"
  end

  # Asserts the SQL log shows the secret column's bind value as filtered. It
  # is skipped without prepared statements, where there are no bind values.
  # @param log [String] the captured log text
  # @param name [String] the secret column's name
  def assert_sql_binds_filtered(log, name)
    return unless prepared_statements?

    assert_includes log, %(["#{name}", "[FILTERED]"])
  end

  # @return [Boolean] whether the test database sends values as bind values
  def prepared_statements?
    ActiveRecord::Base.connection.prepared_statements
  end
end
