# frozen_string_literal: true

require "json"
require_relative "issue_content_analyzer"

module RedmineAiHelper
  module Vector
    # @!visibility private
    ROUTE_HELPERS = Rails.application.routes.url_helpers unless const_defined?(:ROUTE_HELPERS)
    # This class is responsible for managing the vector database for issues in Redmine.
    class IssueVectorDb < VectorDb
      include ROUTE_HELPERS
      include RedmineAiHelper::Logger

      # @!visibility private
      PAYLOAD_INDEX_DECLARATIONS = [
        { field_name: "project_id",     field_schema: "integer" },
        { field_name: "tracker_id",     field_schema: "integer" },
        { field_name: "status_id",      field_schema: "integer" },
        { field_name: "priority_id",    field_schema: "integer" },
        { field_name: "author_id",      field_schema: "integer" },
        { field_name: "assigned_to_id", field_schema: "integer" },
        { field_name: "version_id",     field_schema: "integer" },
        { field_name: "created_on",     field_schema: "datetime" },
        { field_name: "updated_on",     field_schema: "datetime" },
        { field_name: "due_date",       field_schema: "datetime" }
      ].freeze

      # Return the name of the vector index used for this store.
      # @return [String] the canonical index identifier for the issue embedding index.
      def index_name
        "RedmineIssue"
      end

      # Payload fields that require a Qdrant index so filtered searches work
      # under strict-mode Qdrant Cloud (FR-001 / FR-003).
      # @return [Array<Hash>] field_name / field_schema entries
      def payload_index_declarations
        PAYLOAD_INDEX_DECLARATIONS
      end

      # Checks whether an Issue with the specified ID exists.
      # @param object_id [Integer] The ID of the issue to check.
      # @return [Boolean] true if the issue exists in Redmine's database.
      def data_exists?(object_id)
        Issue.exists?(id: object_id)
      end

      # IDs of issues whose project is within the vector registration scope
      # (ai_helper module enabled and selected, FR-011). Derived from the same
      # AiHelperSetting#vector_target_projects_relation used by the registration
      # rake task, so the write and cleanup paths cannot diverge. Deleted issues
      # are naturally absent because they no longer exist in the issues table.
      # @return [Set<Integer>] in-scope issue IDs
      def in_scope_object_ids
        target_projects = AiHelperSetting.setting.vector_target_projects_relation
        Issue.where(project_id: target_projects).pluck(:id).to_set
      end

      # A method to generate content and payload for registering an issue into the vector database
      # @param issue [Issue] The issue to be registered.
      # @return [Hash] A hash containing the content and payload for the issue.
      # @note This method is used to prepare the data for vector database registration.
      def data_to_json(issue)
        payload = {
          issue_id: issue.id,
          project_id: issue.project&.id,
          project_name: issue.project.name,
          author_id: issue.author&.id,
          author_name: issue.author&.name,
          subject: issue.subject,
          description: issue.description,
          status_id: issue.status.id,
          status: issue.status.name,
          priority_id: issue.priority.id,
          priority: issue.priority.name,
          assigned_to_id: issue.assigned_to&.id,
          assigned_to_name: issue.assigned_to&.name,
          created_on: issue.created_on,
          updated_on: issue.updated_on,
          due_date: issue.due_date,
          tracker_id: issue.tracker.id,
          tracker_name: issue.tracker.name,
          version_id: issue.fixed_version&.id,
          version_name: issue.fixed_version&.name,
          category_name: issue.category&.name,
          issue_url: issue_url(issue, only_path: true)
        }
        content = build_hybrid_content(issue)

        { content: content, payload: payload }
      end

      private

      # Build hybrid content using LLM analysis for improved vector search.
      # @param issue [Issue] The issue to build content for.
      # @return [String] The structured content for vector embedding.
      def build_hybrid_content(issue)
        analyzer = IssueContentAnalyzer.new(llm_provider: @llm_provider)
        analysis = analyzer.analyze(issue, viewer: nil)
        build_structured_content(issue, analysis)
      end

      # Build structured content from issue and analysis results.
      # @param issue [Issue] The issue to build content for.
      # @param analysis [Hash] The analysis result containing :summary and :keywords.
      # @return [String] The formatted structured content.
      def build_structured_content(issue, analysis)
        <<~CONTENT
          Summary: #{analysis[:summary]}

          Keywords: #{analysis[:keywords].join(", ")}

          Title: #{issue.subject}

          Description: #{truncate_text(issue.description, 500)}
        CONTENT
      end

      # Truncate text to a maximum length, adding ellipsis if truncated.
      # @param text [String, nil] The text to truncate.
      # @param max_length [Integer] The maximum length.
      # @return [String] The truncated text.
      def truncate_text(text, max_length)
        text.to_s.truncate(max_length)
      end
    end
  end
end
