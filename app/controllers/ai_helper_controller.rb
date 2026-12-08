# frozen_string_literal: true

# This controller is responsible for handling the chat messages between the user and the AI.
require "redmine_ai_helper/llm"
require "redmine_ai_helper/logger"
require "redmine_ai_helper/export/pdf/project_health_pdf_helper"
require "redmine_ai_helper/util/interactive_options_parser"

# Controller for AI Helper plugin's main functionality
# Handles chat interactions, project health reports, issue summaries, and wiki completions
class AiHelperController < ApplicationController
  include ActionController::Live
  include RedmineAiHelper::Logger
  include AiHelper::Streaming
  include AiHelperHelper
  include RedmineAiHelper::Export::PDF::ProjectHealthPdfHelper
  # include_all_helpers is off in Redmine, so the health report view needs
  # the dashboard chart helpers (ai_helper_chart_heads) declared explicitly
  # for the project_health render.
  helper AiHelperDashboardHelper

  # Valid scope values for similar issue search.
  # @return [Array<String>] allowed values: "current", "with_subprojects", "all"
  SIMILAR_ISSUES_VALID_SCOPES = %w[current with_subprojects all].freeze

  # Default scope applied when no valid scope parameter is provided.
  # @return [String] default scope value
  SIMILAR_ISSUES_DEFAULT_SCOPE = "with_subprojects".freeze

  rescue_from ActionDispatch::Http::Parameters::ParseError, with: :handle_parse_error

  protect_from_forgery with: :exception
  accept_api_auth :api_create_health_report
  before_action :find_issue, only: [ :issue_summary, :generate_issue_summary, :generate_issue_reply, :generate_sub_issues, :add_sub_issues, :similar_issues ]
  before_action :find_wiki_page, only: [ :wiki_summary, :generate_wiki_summary ]
  before_action :find_project, except: [ :issue_summary, :wiki_summary, :generate_issue_summary, :generate_wiki_summary, :generate_issue_reply, :generate_sub_issues, :add_sub_issues, :similar_issues ]
  before_action :find_user, :create_session, :find_conversation, except: [ :api_create_health_report ]
  before_action :authorize

  # Display the chat form in the sidebar
  # @return [void]
  def chat_form
    @message = AiHelperMessage.new
    render partial: "ai_helper/chat/chat_form"
  end

  # Redisplay the chat screen
  # @return [void]
  def reload
    render partial: "ai_helper/chat/chat"
  end

  # Reflect the message entered in the chat form on the chat screen
  def chat
    @message = AiHelperMessage.new
    unless @conversation.id
      @conversation.title = "Chat with AI"
      @conversation.save!
      set_conversation_id(@conversation.id)
    end
    @message.conversation = @conversation
    @message.role = "user"
    @message.content = params[:ai_helper_message][:content]
    @message.save!
    @conversation = AiHelperConversation.find(@conversation.id)
    AiHelperConversation.cleanup_old_conversations
    render partial: "ai_helper/chat/chat"
  end

  # Load the specified conversation
  # If the request is a delete request, delete the conversation
  # Only the owner and administrators can reach it; anyone else gets the same
  # 404 as for a conversation that does not exist.
  def conversation
    requested = AiHelperConversation.visible(@user).find(params[:conversation_id])
    if request.delete?
      need_reload = requested.id == @conversation.id
      requested.destroy!
      session[:ai_helper] = {} if need_reload
      return render json: { status: "ok", reload: need_reload }
    end
    @conversation = requested
    set_conversation_id(@conversation.id)
    reload
  end

  # Display the conversation history
  def history
    @conversations = AiHelperConversation.where(user: @user).order(updated_at: :desc).limit(10)
    render partial: "ai_helper/chat/history"
  end

  # Display the issue summary
  def issue_summary
    summary = AiHelperSummaryCache.issue_cache(issue_id: @issue.id)
    if params[:update] == "true" && summary
      summary.destroy!
      summary = nil
    end

    render partial: "ai_helper/issues/summary", locals: { summary: summary }
  end

  # Generate issue summary with streaming
  def generate_issue_summary
    # Clear existing cache
    summary = AiHelperSummaryCache.issue_cache(issue_id: @issue.id)
    summary&.destroy!

    llm = RedmineAiHelper::Llm.new
    full_content = ""

    stream_llm_response do |stream_proc|
      # Wrap stream_proc to capture content for caching
      cache_proc = Proc.new do |content|
        full_content += content if content
        stream_proc.call(content)
      end

      begin
        content = llm.issue_summary(issue: @issue, stream_proc: cache_proc)
        # Update cache with final content
        AiHelperSummaryCache.update_issue_cache(issue_id: @issue.id, content: content)
      rescue => e
        # Surface the failure to the user, but never persist the error message
        # as cached summary content.
        report_stream_failure(stream_proc, "Generate issue summary error", "Error generating issue summary", e)
      end
    end
  end

  # Display the wiki summary
  def wiki_summary
    summary = AiHelperSummaryCache.wiki_cache(wiki_page_id: @wiki_page.id)
    if params[:update] == "true" && summary
      summary.destroy!
      summary = nil
    end
    llm = RedmineAiHelper::Llm.new
    unless summary
      content = llm.wiki_summary(wiki_page: @wiki_page)
      summary = AiHelperSummaryCache.update_wiki_cache(wiki_page_id: @wiki_page.id, content: content)
    end

    render partial: "ai_helper/wiki/summary_content", locals: { summary: summary }
  end

  # Generate wiki summary with streaming
  def generate_wiki_summary
    # Clear existing cache
    summary = AiHelperSummaryCache.wiki_cache(wiki_page_id: @wiki_page.id)
    summary&.destroy!

    llm = RedmineAiHelper::Llm.new
    full_content = ""

    stream_llm_response do |stream_proc|
      # Wrap stream_proc to capture content for caching
      cache_proc = Proc.new do |content|
        full_content += content if content
        stream_proc.call(content)
      end

      begin
        content = llm.wiki_summary(wiki_page: @wiki_page, stream_proc: cache_proc)
        # Update cache with final content
        AiHelperSummaryCache.update_wiki_cache(wiki_page_id: @wiki_page.id, content: content)
      rescue => e
        # Surface the failure to the user, but never persist the error message
        # as cached summary content.
        report_stream_failure(stream_proc, "Generate wiki summary error", "Error generating wiki summary", e)
      end
    end
  end

  # Call the LLM and stream the response
  def call_llm
    contoller_name = params[:controller_name]
    action_name = params[:action_name]
    content_id = params[:content_id].to_i if params[:content_id].present?
    additional_info = {}
    params[:additional_info].each do |key, value|
      additional_info[key] = value
    end
    llm = RedmineAiHelper::Llm.new
    option = {
      controller_name: contoller_name,
      action_name: action_name,
      content_id: content_id,
      project: @project,
      additional_info: additional_info
    }

    stream_llm_response do |stream_proc|
      message = llm.chat(@conversation, stream_proc, option)
      if message.content && message.content.include?("AIHELPER_OPTIONS")
        message.content = RedmineAiHelper::Util::InteractiveOptionsParser.strip(message.content)
      end
      @conversation.messages << message
      @conversation.save!
      AiHelperConversation.cleanup_old_conversations
    end
  end

  # Clear the chat screen
  def clear
    session[:ai_helper] = {}
    find_conversation
    render partial: "ai_helper/chat/chat"
  end

  # Receives a POST message with application/json content to generate an issue reply with streaming
  def generate_issue_reply
    unless request.content_type == "application/json"
      render json: { error: "Unsupported Media Type" }, status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :bad_request and return
    end

    instructions = data["instructions"]
    llm = RedmineAiHelper::Llm.new

    stream_llm_response do |stream_proc|
      llm.generate_issue_reply(issue: @issue, instructions: instructions, stream_proc: stream_proc)
    end
  end

  # Generate sub-issues drafts for the given issue
  def generate_sub_issues
    llm = RedmineAiHelper::Llm.new
    unless request.content_type == "application/json"
      render json: { error: "Unsupported Media Type" }, status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :bad_request and return
    end

    instructions = data["instructions"]
    subissues = llm.generate_sub_issues(issue: @issue, instructions: instructions)

    trackers = @issue.allowed_target_trackers
    trackers = trackers.reject do |tracker|
      @issue.tracker_id != tracker.id && tracker.disabled_core_fields.include?("parent_issue_id")
    end
    trackers_options_for_select = trackers.collect { |t| [ t.name, t.id ] }

    versions = @issue.assignable_versions || []
    versions_options_for_select = versions.collect { |v| [ v.name, v.id ] }

    # Initially empty - will be populated via AJAX based on tracker selection
    assignable_users_options_for_select = []

    render partial: "ai_helper/issues/subissues/issues", locals: {
      issue: @issue,
      subissues: subissues,
      trackers_options_for_select: trackers_options_for_select,
      versions_options_for_select: versions_options_for_select,
      assignable_users_options_for_select: assignable_users_options_for_select
    }
  end

  # Add sub-issues to the current issue
  def add_sub_issues
    params[:sub_issues].each do |issue_param_array|
      issue_param = issue_param_array[1].permit(:subject, :description, :tracker_id, :check, :fixed_version_id, :assigned_to_id)
      next unless issue_param[:check]

      issue = build_sub_issue_from_param(issue_param)

      unless apply_assignee_to_sub_issue(issue, issue_param)
        flash[:error] = l("ai_helper.error_invalid_assignee", subject: issue.subject)
        redirect_to issue_path(@issue) and return # rubocop:disable Lint/NonLocalExitFromIterator
      end

      unless issue.save
        flash[:error] = issue.errors.full_messages.join("\n")
        redirect_to issue_path(@issue) and return # rubocop:disable Lint/NonLocalExitFromIterator
      end
    end

    redirect_to issue_path(@issue), notice: l("ai_helper.notice_sub_issues_added")
  end

  # Find similar issues using LLM and IssueReadAgent
  def similar_issues
    begin
      llm = RedmineAiHelper::Llm.new
      scope = params[:scope]
      scope = SIMILAR_ISSUES_DEFAULT_SCOPE unless SIMILAR_ISSUES_VALID_SCOPES.include?(scope)
      similar_issues = llm.find_similar_issues(issue: @issue, scope: scope, project: @issue.project)
      estimation = RedmineAiHelper::EffortEstimation.suggest(similar_issues)

      render partial: "ai_helper/issues/similar_issues", locals: { similar_issues: similar_issues, estimation: estimation }
    rescue => e
      ai_helper_logger.error "Similar issues search error: #{e.message}"
      ai_helper_logger.error e.backtrace.join("\n")
      render json: { error: e.message }, status: :internal_server_error
    end
  end

  # Check for duplicate issues by content (subject and description)
  # This is used for duplicate checking when creating a new issue.
  def check_duplicates
    unless request.content_type == "application/json"
      render json: { error: "Unsupported Media Type" },
             status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :bad_request and return
    end

    subject = data["subject"] || ""
    description = data["description"] || ""

    # Check if subject and description are empty
    if subject.blank? && description.blank?
      render json: { error: I18n.t("ai_helper.duplicate_check.empty_content") },
             status: :bad_request and return
    end

    begin
      llm = RedmineAiHelper::Llm.new
      similar_issues = llm.find_similar_issues_by_content(
        subject: subject,
        description: description,
        project: @project
      )

      render partial: "ai_helper/issues/similar_issues",
             locals: { similar_issues: similar_issues }
    rescue => e
      ai_helper_logger.error "Duplicate check error: #{e.message}"
      render json: { error: e.message }, status: :internal_server_error
    end
  end

  # Suggest auto-completion for textarea input
  def suggest_completion
    unless request.content_type == "application/json"
      render json: { error: "Unsupported Media Type" }, status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :bad_request and return
    end

    context_type = data["context_type"] || "description"
    error = validate_completion_input(data, context_type)
    render json: { error: error }, status: :bad_request and return if error

    issue, issue_error = resolve_completion_issue(context_type)
    render json: { error: issue_error }, status: :bad_request and return if issue_error

    journal, journal_error, journal_error_status =
      RedmineAiHelper::Util::CompletionJournalResolver.resolve(data, context_type, issue, User.current)
    render json: { error: journal_error }, status: journal_error_status and return if journal_error

    ai_helper_logger.info "Auto-completion request: issue_id=#{params[:issue_id]}, context_type=#{context_type}, journal_id=#{journal ? journal.id : 'none'}, project=#{@project&.identifier}, user=#{User.current.id}"

    begin
      suggestion = RedmineAiHelper::Llm.new.generate_text_completion(
        text: data["text"],
        context_type: context_type,
        cursor_position: data["cursor_position"],
        project: @project,
        issue: issue,
        journal: journal
      )
      render json: { suggestion: suggestion }
    rescue => e
      ai_helper_logger.error "Auto-completion error: #{e.message}"
      ai_helper_logger.error e.backtrace.join("\n")
      render json: { error: "Failed to generate suggestion" }, status: :internal_server_error
    end
  end

  # Generate wiki completion suggestions via JSON API
  # @return [void]
  def suggest_wiki_completion
    unless request.content_type == "application/json"
      render json: { error: "Unsupported Media Type" }, status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render json: { error: "Invalid JSON" }, status: :bad_request and return
    end

    error = validate_wiki_completion_input(data)
    render json: { error: error }, status: :bad_request and return if error

    is_section_edit = data["is_section_edit"] || false
    ai_helper_logger.info "Wiki completion: is_section_edit from data: #{data["is_section_edit"].inspect}, final value: #{is_section_edit}"

    begin
      suggestion = RedmineAiHelper::Llm.new.generate_wiki_completion(
        text: data["text"],
        cursor_position: data["cursor_position"],
        project: @project,
        wiki_page: resolve_wiki_completion_page,
        is_section_edit: is_section_edit
      )
      render json: { suggestion: suggestion }
    rescue => e
      ai_helper_logger.error "Wiki auto-completion error: #{e.message}"
      ai_helper_logger.error e.backtrace.join("\n")
      render json: { error: "Failed to generate suggestion" }, status: :internal_server_error
    end
  end

  # Display project health report
  # @return [void]
  def project_health
    cache_key = "project_health_#{@project.id}_#{params[:version_id]}_#{params[:start_date]}_#{params[:end_date]}"
    fetch_health_report = Proc.new do
      Rails.cache.fetch(cache_key, expires_in: 1.hour) do
        generate_project_health_report
      end
    end

    respond_to do |format|
      format.html do
        @health_report = fetch_health_report.call
        render partial: "ai_helper/project/health_report", locals: { health_report: @health_report }
      end
      format.pdf do
        @health_report = fetch_health_report.call
        if @health_report && !@health_report.is_a?(Hash)
          filename = "#{@project.identifier}-health-report-#{Date.current.strftime("%Y%m%d")}.pdf"
          send_data(project_health_to_pdf(@project, @health_report),
                    type: "application/pdf",
                    filename: filename)
        else
          redirect_to project_path(@project), alert: l(:label_ai_helper_no_report_available, default: "No health report available for PDF export")
        end
      end
    end
  end

  # Return metadata about the most recent health report for the current project.
  # @return [void]
  def project_health_metadata
    latest_report = AiHelperHealthReport.for_project(@project.id).sorted.first
    latest_report = nil unless latest_report&.visible?(User.current)

    if latest_report
      render json: {
        id: latest_report.id,
        created_at: latest_report.created_at,
        created_at_iso8601: latest_report.created_at&.iso8601,
        created_on_formatted: view_context.format_time(latest_report.created_at)
      }
    else
      head :no_content
    end
  end

  # Generate PDF from current health report content
  # @return [void]
  def project_health_pdf
    health_report_content = params[:health_report_content]

    if health_report_content.present?
      # Validate and sanitize content - only allow Markdown, no HTML/JavaScript
      # Remove \r to prevent Loofah from encoding it as &#13; in text output
      # Use Loofah to safely remove dangerous elements (script, style, etc.) with their content
      sanitized_content = Loofah.fragment(health_report_content.delete("\r")).scrub!(:prune).to_text.strip

      filename = "#{@project.identifier}-health-report-#{Date.current.strftime("%Y%m%d")}.pdf"
      send_data(project_health_to_pdf(@project, sanitized_content),
                type: "application/pdf",
                filename: filename)
    else
      redirect_to project_path(@project), alert: t("ai_helper.project_health.no_report_available")
    end
  end

  # Generate a Markdown zip from posted report content. The body has no stored
  # metrics, so every chart directive becomes a "cannot draw" blockquote and
  # the zip holds only the .md file (R-010).
  # @return [void]
  def project_health_markdown
    health_report_content = params[:health_report_content]

    if health_report_content.present?
      # Validate and sanitize content - only allow Markdown, no HTML/JavaScript
      # Remove \r to prevent Loofah from encoding it as &#13; in text output
      # Use Loofah to safely remove dangerous elements (script, style, etc.) with their content
      sanitized_content = Loofah.fragment(health_report_content.delete("\r")).scrub!(:prune).to_text.strip

      base_name = "#{@project.identifier}-health-report-#{Date.current.strftime("%Y%m%d")}"
      archive = RedmineAiHelper::HealthReportChart::MarkdownArchive.build(
        sanitized_content, resolver: RedmineAiHelper::HealthReportChart::Resolver.new(nil), base_name: base_name
      )
      send_data(archive, type: "application/zip", filename: "#{base_name}.zip")
    else
      redirect_to project_path(@project), alert: t("ai_helper.project_health.no_report_available")
    end
  end

  # Generate project health report with streaming
  # @return [void]
  def generate_project_health
    ai_helper_logger.info "Starting project health generation for project #{@project.id}"
    cache_key = "project_health_#{@project.id}"
    Rails.cache.delete(cache_key)

    begin
      llm = RedmineAiHelper::Llm.new
      full_content = ""

      stream_llm_response do |stream_proc|
        cache_proc = Proc.new do |content|
          full_content += content if content
          stream_proc.call(content)
        end

        begin
          content = llm.project_health_report(
            project: @project,
            stream_proc: cache_proc
          )

          Rails.cache.write(cache_key, content, expires_in: 1.hour)
          send_health_report_saved_event(content)
        rescue => e
          # Never cache the message as the report.
          report_stream_failure(stream_proc, "Generate project health error", "Error generating project health report", e)
        end
      end
    rescue => e
      ai_helper_logger.error "Generate project health error: #{e.message}"
      ai_helper_logger.error e.backtrace.join("\n")

      # Send error as streaming response
      prepare_streaming_headers

      write_chunk({
        id: "error-#{SecureRandom.hex(6)}",
        object: "chat.completion.chunk",
        created: Time.now.to_i,
        model: "error",
        choices: [ {
          index: 0,
          delta: {
            content: "Error generating project health report: #{e.message}"
          },
          finish_reason: "stop"
        } ]
      })

      response.stream.close
    end
  end

  # Check text for typos
  # @return [void]
  def check_typos
    text = params[:text]
    return render json: { suggestions: [] } if text.blank?

    context_type = params[:context_type] || "general"

    llm = RedmineAiHelper::Llm.new
    suggestions = llm.check_typos(
      text: text,
      context_type: context_type,
      project: @project,
      max_suggestions: 10
    )

    render json: { suggestions: suggestions }
  end

  # Generate stuff todo suggestions with streaming
  def stuff_todo
    llm = RedmineAiHelper::Llm.new

    stream_llm_response do |stream_proc|
      llm.stuff_todo(project: @project, stream_proc: stream_proc)
    end
  end

  # Suggest assignees for an issue based on multiple strategies
  # POST /projects/:id/ai_helper/issue/:issue_id/suggest_assignees
  def suggest_assignees
    unless request.content_type == "application/json"
      render partial: "ai_helper/issues/assignment_suggestion_error",
             locals: { error: "Unsupported Media Type" },
             status: :unsupported_media_type and return
    end

    begin
      data = JSON.parse(request.body.read)
    rescue JSON::ParserError
      render partial: "ai_helper/issues/assignment_suggestion_error",
             locals: { error: "Invalid JSON" },
             status: :bad_request and return
    end

    subject = data["subject"]
    description = data["description"] || ""
    tracker_id = data["tracker_id"]
    category_id = data["category_id"]

    if subject.blank?
      render partial: "ai_helper/issues/assignment_suggestion_error",
             locals: { error: I18n.t("ai_helper.assignment_suggestion.empty_content") },
             status: :bad_request and return
    end

    # Handle existing vs new issue
    issue = nil
    if params[:issue_id] != "new"
      issue = Issue.find_by(id: params[:issue_id])
      if issue && issue.project != @project
        render partial: "ai_helper/issues/assignment_suggestion_error",
               locals: { error: "Issue does not belong to the specified project" },
               status: :bad_request and return
      end
    end

    begin
      assignable_users = issue ? issue.assignable_users : @project.assignable_users
      suggestion_service = RedmineAiHelper::AssignmentSuggestion.new(
        project: @project,
        assignable_users: assignable_users
      )

      result = suggestion_service.suggest(
        subject: subject,
        description: description,
        tracker_id: tracker_id,
        category_id: category_id,
        issue: issue
      )

      render partial: "ai_helper/issues/assignment_suggestions",
             locals: {
               history_based: result[:history_based],
               workload_based: result[:workload_based],
               instruction_based: result[:instruction_based]
             }
    rescue => e
      ai_helper_logger.error "Assignee suggestion error: #{e.message}"
      ai_helper_logger.error e.backtrace.join("\n")
      render partial: "ai_helper/issues/assignment_suggestion_error",
             locals: { error: I18n.t("ai_helper.assignment_suggestion.error") },
             status: :internal_server_error
    end
  end

  # REST API: Create project health report
  # @return [void]
  def api_create_health_report
    # Limit response format to JSON only
    respond_to do |format|
      format.json do
        begin
          # Reuse existing Llm#project_health_report method
          llm = RedmineAiHelper::Llm.new

          # Generate health report without streaming
          llm.project_health_report(
            project: @project,
            stream_proc: nil
          )

          # Get the latest saved report
          latest_report = AiHelperHealthReport
            .for_project(@project.id)
            .sorted
            .first

          # Build JSON response
          render json: {
            id: latest_report.id,
            project_id: @project.id,
            project_identifier: @project.identifier,
            health_report: latest_report.health_report,
            created_at: latest_report.created_at.iso8601
          }, status: :ok
        rescue => e
          ai_helper_logger.error "API health report generation error: #{e.message}"
          ai_helper_logger.error e.backtrace.join("\n")

          render json: {
            error: "Failed to generate health report",
            message: e.message
          }, status: :internal_server_error
        end
      end

      format.any do
        render json: { error: "Only JSON format is supported" },
               status: :not_acceptable
      end
    end
  end

  # Get assignable users for a specific tracker
  def assignable_users_for_tracker
    tracker = Tracker.find_by(id: params[:tracker_id])
    users = @project.assignable_users(tracker)
    render json: users.map { |u| { id: u.id, name: u.name } }
  end

  private

  # Send the health_report_saved SSE event when the latest report saved by
  # the LLM call for this project and user holds exactly the body the LLM
  # returned (R-008). When no matching report exists, for example when the
  # LLM raised before saving, nothing is sent; a record with a different
  # body is logged so it is not mistaken for the silent no-report path.
  # @param content [String] the body returned by the LLM
  # @return [void]
  def send_health_report_saved_event(content)
    report = AiHelperHealthReport.for_project(@project.id).by_user(User.current.id).sorted.first
    if report && report.health_report != content
      ai_helper_logger.warn "health report #{report.id} of project #{@project.id} does not match the generated body; not sending the health_report_saved event"
      return
    end
    return unless report

    response.stream.write("event: health_report_saved\ndata: {\"report_id\": #{report.id}}\n\n")
  end

  def build_sub_issue_from_param(issue_param)
    issue = Issue.new
    issue.author = User.current
    issue.project = @issue.project
    issue.parent_id = @issue.id
    issue.subject = issue_param[:subject]
    issue.description = issue_param[:description]
    issue.tracker_id = issue_param[:tracker_id]
    issue.fixed_version_id = issue_param[:fixed_version_id] if issue_param[:fixed_version_id].present?
    issue
  end

  def apply_assignee_to_sub_issue(issue, issue_param)
    return true if issue_param[:assigned_to_id].blank?

    assignee_id = issue_param[:assigned_to_id].to_i
    tracker = Tracker.find_by(id: issue.tracker_id)
    return false unless tracker && @issue.project.assignable_users(tracker).exists?(assignee_id)

    issue.assigned_to_id = assignee_id
    true
  end

  def validate_completion_input(data, context_type)
    text = data["text"]
    cursor_position = data["cursor_position"]
    return I18n.t("ai_helper.completion_errors.text_required") if text.blank?
    return I18n.t("ai_helper.completion_errors.text_too_long") if text.length > 5000
    return I18n.t("ai_helper.completion_errors.invalid_cursor_position") if cursor_position && (cursor_position < 0 || cursor_position > text.length)
    return I18n.t("ai_helper.completion_errors.invalid_context_type") unless %w[description note].include?(context_type)

    nil
  end

  def resolve_completion_issue(context_type)
    issue = nil
    if params[:issue_id] != "new"
      issue = Issue.find_by(id: params[:issue_id])
      return [ nil, I18n.t("ai_helper.completion_errors.issue_not_in_project") ] if issue && issue.project != @project
    end
    return [ nil, I18n.t("ai_helper.completion_errors.issue_required_for_note") ] if context_type == "note" && !issue

    [ issue, nil ]
  end

  def validate_wiki_completion_input(data)
    text = data["text"]
    cursor_position = data["cursor_position"]
    return "Text is required" if text.blank?
    return "Text too long" if text.length > 10000
    return "Invalid cursor position" if cursor_position && (cursor_position < 0 || cursor_position > text.length)

    nil
  end

  def resolve_wiki_completion_page
    return nil unless params[:page_name].present? && @project

    @project.wiki&.find_page(params[:page_name])
  end

  # Always enforce CSRF verification for this controller.
  # Overrides Redmine's ApplicationController which conditionally skips
  # verification for API requests.
  # Exception: api_create_health_report uses API key authentication via
  # accept_api_auth, which replaces CSRF protection for machine-to-machine requests.
  def verify_authenticity_token
    if action_name == "api_create_health_report" && api_request?
      return
    end
    unless verified_request?
      handle_unverified_request
    end
  end

  # Always handle unverified requests by returning 422.
  # Overrides Redmine's version which skips handling for API-format requests.
  def handle_unverified_request
    if action_name == "api_create_health_report" && api_request?
      super
      return
    end
    cookies.delete(autologin_cookie_name)
    self.logged_user = nil
    set_localization
    render_error status: 422, message: l(:error_invalid_authenticity_token)
  end

  # Find the user
  def find_user
    @user = User.current
  end

  # Create a hash to store AI helper information in the session
  def create_session
    session[:ai_helper] ||= {}
  end

  # Retrieve the current conversation ID from the session
  def conversation_id
    session[:ai_helper][:conversation_id]
  end

  # Set the conversation ID in the session
  #
  # Assign a new hash to the top-level key. Rack copies only the top level when
  # it loads the session, so an in-place change to the nested hash is not seen
  # as a change by stores that persist only modified sessions (e.g.
  # activerecord-session_store, GitHub issue #568) and the ID would be lost.
  def set_conversation_id(id)
    session[:ai_helper] = session[:ai_helper].merge(conversation_id: id)
  end

  # Retrieve the conversation from the session-stored conversation ID.
  # If the conversation does not exist or is not visible to the user (another
  # user's conversation, unless the user is an admin), create a new one.
  def find_conversation
    if conversation_id
      @conversation = AiHelperConversation.visible(@user).find_by(id: conversation_id)
      return if @conversation
    end
    @conversation = AiHelperConversation.new
    @conversation.user = @user
  end

  # Find wiki page for wiki summary
  def find_wiki_page
    @wiki_page = WikiPage.find(params[:id])
    @project = @wiki_page.wiki.project
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  # Generate project health report data
  def generate_project_health_report
    llm = RedmineAiHelper::Llm.new
    llm.project_health_report(
      project: @project,
      version_id: params[:version_id],
      start_date: params[:start_date],
      end_date: params[:end_date]
    )
  rescue => e
    ai_helper_logger.error "Project health report error: #{e.message}"
    ai_helper_logger.error e.backtrace.join("\n")
    { error: e.message }
  end

  def handle_parse_error
    render json: { error: "Invalid JSON" }, status: :bad_request
  end
end
