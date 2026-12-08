# frozen_string_literal: true

require_relative "../test_helper"

# Verifies that a non-admin cannot tell another user's conversation from one
# that does not exist: status code and body are the same.
class AiHelperConversationAccessTest < Redmine::IntegrationTest
  fixtures :projects, :users, :email_addresses, :user_preferences, :roles, :members,
           :member_roles, :enabled_modules

  # Env key that makes Rails answer with the exception page instead of the
  # public error page the production environment serves.
  DETAILED_EXCEPTIONS_KEY = "action_dispatch.show_detailed_exceptions"

  def setup
    EnabledModule.create!(project_id: 1, name: "ai_helper")
    Role.find(1).add_permission!(:view_ai_helper)
    @conversation = AiHelperConversation.create!(user: User.find(3), title: "Chat with AI")
    @conversation.messages << AiHelperMessage.new(role: "user", content: "A secret question")

    @detailed_exceptions = Rails.application.env_config[DETAILED_EXCEPTIONS_KEY]
    Rails.application.env_config[DETAILED_EXCEPTIONS_KEY] = false
  end

  def teardown
    Rails.application.env_config[DETAILED_EXCEPTIONS_KEY] = @detailed_exceptions
  end

  def test_another_users_conversation_is_answered_like_a_missing_one
    log_user("jsmith", "jsmith")
    path = "/projects/ecookbook/ai_helper/conversation/#{@conversation.id}"

    others = request_conversation(path)
    assert AiHelperConversation.exists?(@conversation.id)

    # The same ID is requested again, now that nothing is stored under it.
    @conversation.destroy!
    missing = request_conversation(path)

    assert_equal [ 404, 404 ], missing.map(&:first)
    assert_equal missing, others
  end

  private

  # Requests the conversation with GET and DELETE.
  # @return [Array<Array(Integer, String)>] status code and body of each response
  def request_conversation(path)
    %i[get delete].map do |verb|
      public_send(verb, path)
      [ response.status, response.body ]
    end
  end
end
