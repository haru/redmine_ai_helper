require "langfuse"
require "ruby_llm"
$LOAD_PATH.unshift "#{File.dirname(__FILE__)}/lib"

require File.expand_path("version", __dir__)
require "redmine_ai_helper/logger"

# Initialize RubyLLM with minimal configuration.
# API keys are dynamically set per-request via each provider's configure_ruby_llm method.
RubyLLM.configure do |config|
  # No API keys set here; they are loaded from AiHelperModelProfile at runtime.
  config.logger = RedmineAiHelper::CustomLogger.instance

  config.log_level = :error
  config.log_stream_debug = false
end
require "redmine_ai_helper/util/config_file"
require "redmine_ai_helper/util/permission_checker"
require "redmine_ai_helper/web_citation"
require "redmine_ai_helper/user_patch"
require "redmine_ai_helper/anonymous_user_patch"
require "redmine_ai_helper/project_patch"
require "redmine_ai_helper/projects_helper_patch"
require "redmine_ai_helper/projects_queries_helper_patch"
require "redmine_ai_helper/chat_channel/base_adapter"
require "redmine_ai_helper/chat_channel/inbound_adapter"
require "redmine_ai_helper/chat_channel/gateway"
Dir[File.join(File.dirname(__FILE__), "lib/redmine_ai_helper/chat_channel/adapters", "*_adapter.rb")].sort.each do |file|
  require file
end
require_dependency "redmine_ai_helper/view_hook"
require "redmine_ai_helper/secret_parameter_filter"

# Keep API keys out of the Redmine log (GHSA-wrrm-62r6-qjpj): registers
# access_key / api_key in the request log filter and in the SQL bind value /
# #inspect filter (not the SQL text of adapters without prepared statements,
# see SecretParameterFilter). Runs on every to_prepare (boot and every
# development reload) and is idempotent.
RedmineAiHelper::SecretParameterFilter.install

Dir[File.join(File.dirname(__FILE__), "lib/redmine_ai_helper/agents", "*_agent.rb")].sort.each do |file|
  require file
end

# Load MCP Server Loader and generate MCP Agent classes
require "redmine_ai_helper/util/mcp_server_loader"

# Generate MCP Agent classes after all agents are loaded
begin
  RedmineAiHelper::CustomLogger.instance.debug("Starting MCP Agent generation...")
  RedmineAiHelper::Util::McpServerLoader.load_all
  RedmineAiHelper::CustomLogger.instance.debug("MCP Agent generation completed")
rescue => e
  RedmineAiHelper::CustomLogger.instance.error("Error generating MCP Agent classes: #{e.message}")
  RedmineAiHelper::CustomLogger.instance.error(e.backtrace.join("\n"))
end
Redmine::Plugin.register :redmine_ai_helper do
  name "Redmine Ai Helper plugin"
  author "Haruyuki Iida"
  description "This plugin adds an AI assistant to Redmine."
  url "https://github.com/haru/redmine_ai_helper"
  author_url "https://github.com/haru"
  requires_redmine version_or_higher: "6.0.0"

  version RedmineAiHelper::VERSION

  project_module :ai_helper do
    permission :view_ai_helper,
               {
                 ai_helper: [
                   :chat, :chat_form, :reload, :clear, :call_llm,
                   :history, :issue_summary, :generate_issue_summary, :wiki_summary, :generate_wiki_summary, :conversation, :generate_issue_reply,
                   :generate_sub_issues, :add_sub_issues, :similar_issues, :check_duplicates, :project_health, :generate_project_health, :project_health_pdf, :project_health_markdown,
                   :project_health_metadata,
                   :suggest_completion, :suggest_wiki_completion, :check_typos,
                   :api_create_health_report, :suggest_assignees, :stuff_todo,
                   :assignable_users_for_tracker
                 ],
                  ai_helper_dashboard: [
                    :index, :health_report_history, :health_report_show, :compare_health_reports, :comparison_pdf, :comparison_markdown,
                    :health_report_markdown, :health_report_content
                  ]
                }, require: :loggedin
    permission :settings_ai_helper,
               {
                 ai_helper_project_settings: [ :show, :update ]
               }, require: :member
    permission :delete_ai_helper_health_reports,
               {
                 ai_helper_dashboard: [ :health_report_destroy ]
               }, require: :member
    permission :edit_ai_helper_health_reports,
               {
                 ai_helper_dashboard: [ :health_report_update, :health_report_preview ]
               }, require: :member
    # Authorizes creating and managing global custom commands. No controller
    # action is bound to it: AiHelperCustomCommand#permitted_for? checks it
    # with `global: true`, so a role in any project can grant it.
    permission :manage_ai_helper_global_custom_commands, {}, require: :loggedin
  end

  menu :admin_menu, "icon ai_helper", {
         controller: "ai_helper_settings", action: "index"
       }, caption: :label_ai_helper, icon: "ai-helper-robot",
          plugin: :redmine_ai_helper

  menu :project_menu, :ai_helper_dashboard, {
         controller: "ai_helper_dashboard", action: "index"
       }, caption: :label_ai_helper

  # Add "To Do" menu item to account menu (appears near login info)
  # URL is "#" because the actual API call is handled by JavaScript via meta tag.
  # The link is hidden on non-project pages by JavaScript.
  menu :account_menu, :ai_helper_stuff_todo, "#",
       caption: Proc.new { I18n.t("ai_helper.stuff_todo.menu_label") },
       if: Proc.new {
         User.current.logged?
       },
       first: true,
       icon: "ai-helper-robot",
       plugin: :redmine_ai_helper,
       html: { id: "ai-helper-stuff-todo-link", style: "display:none;" }
end
