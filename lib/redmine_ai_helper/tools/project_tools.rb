# frozen_string_literal: true

require "redmine_ai_helper/base_tools"
require "redmine_ai_helper/project_metrics_calculator"
require "redmine_ai_helper/util/member_hash"
require "redmine_ai_helper/util/project_write_guard"

module RedmineAiHelper
  module Tools
    # ProjectTools is a specialized tool for handling Redmine project-related queries.
    class ProjectTools < RedmineAiHelper::BaseTools
      include RedmineAiHelper::Util::MemberHash
      include RedmineAiHelper::Util::ProjectWriteGuard
      define_function :list_projects, description: "List all projects visible to the current user. It returns the project ID, name, identifier, description, created_on, and last_activity_date." do
        property :dummy, type: "string", description: "dummy property", required: false
      end

      # List all projects visible to the current user.
      # A dummy property is defined because at least one property is required in the tool
      # definition.
      # @param dummy [String] Dummy property to satisfy the tool definition requirement.
      # @return [Array<Hash>] An array of hashes containing project information.
      def list_projects(dummy: nil) # rubocop:disable Lint/UnusedMethodArgument
        list = accessible_projects.map do |project|
          {
            id: project.id,
            name: project.name,
            identifier: project.identifier,
            description: project.description,
            created_on: project.created_on,
            last_activity_date: project.last_activity_date
          }
        end
        list
      end

      define_function :read_project, description: "Read a project from the database and return it as a JSON object. It returns the project ID, name, identifier, description, homepage, status, is_public, inherit_members, created_on, updated_on, subprojects, custom_fields, and last_activity_date." do
        property :project_id, type: "integer", description: "The project ID of the project to return.", required: false
        property :project_name, type: "string", description: "The project name of the project to return.", required: false
        property :project_identifier, type: "string", description: "The project identifier of the project to return.", required: false
      end

      # Read a project from the database.
      # @param project_id [Integer] The project ID of the project to return.
      # @param project_name [String] The project name of the project to return.
      # @param project_identifier [String] The project identifier of the project to return.
      # @return [Hash] A hash containing project information.
      def read_project(project_id: nil, project_name: nil, project_identifier: nil)
        if project_id
          project = Project.find_by(id: project_id)
        elsif project_name
          project = Project.find_by(name: project_name)
        elsif project_identifier
          project = Project.find_by(identifier: project_identifier)
        else
          raise "No id or name or Identifier specified."
        end

        raise "Project not found" unless project
        raise "You don't have permission to view this project" unless accessible_project? project
        project_json = {
          id: project.id,
          name: project.name,
          identifier: project.identifier,
          description: project.description,
          homepage: project.homepage,
          status: project.status,
          is_public: project.is_public,
          inherit_members: project.inherit_members,
          created_on: project.created_on,
          updated_on: project.updated_on,
          subprojects: RedmineAiHelper::Util::PermissionChecker.accessible_projects(project.children).map do |child|
            {
              id: child.id,
              name: child.name,
              identifier: child.identifier,
              description: child.description
            }
          end,
          custom_fields: format_project_custom_fields(project, User.current),
          last_activity_date: project.last_activity_date
        }
        project_json
      end

      define_function :project_members, description: "List all members of the projects, built from the project memberships. Includes users, groups, and locked users. It can be used to obtain the ID from the user's or group's name. It can also be used to obtain the roles that the member has in the projects. Member information includes member_id, user_id, login, user_name, type (user or group), status (active, registered, or locked), roles (each with id, name, inherited, inherited_from, and editable), and deletable. Before changing or removing a member's roles, check inherited, editable, and deletable: inherited roles and roles you cannot manage cannot be changed and members holding them cannot be removed. When choosing an assignee for an issue, look at type and status: locked users cannot be assigned, and groups can be assigned only when the 'accept issue assignments from groups' setting is enabled." do
        property :project_ids, type: "array", description: "The project IDs of the projects to return.", required: true do
          item type: "integer"
        end
      end

      # List all members of the project, built from project.memberships so that
      # groups and locked users are included as well (see research R-018).
      # The existing keys (user_id, login, user_name, roles[].id, roles[].name)
      # keep their names and meanings.
      # @param project_ids [Array<Integer>] The project IDs of the projects to return.
      # @return [Hash, ToolResponse] { projects: [ { project_id:, project_name:, members: [...] } ] },
      #   or an error ToolResponse when no project id matches.
      #   for the projects accessible via AI Helper.
      def project_members(project_ids:)
        projects = Project.where(id: project_ids)
        return ToolResponse.create_error "No projects found" if projects.empty?

        # Read the flag once for the whole loop: the accessible_project? default
        # would re-read the settings row per project.
        flag = AiHelperSetting.all_projects_scope?

        list = projects.filter { |p| accessible_project?(p, all_projects_scope: flag) }.map do |project|
          members = project.memberships.map { |member| member_to_hash(member) }
          {
            project_id: project.id,
            project_name: project.name,
            members: members
          }
        end
        { projects: list }
      end

      define_function :project_enabled_modules, description: "List all enabled modules of the projects. It shows the functions and plugins enabled in this projects." do
        property :project_id, type: "integer", description: "The project ID of the project to return.", required: true
      end

      # List all modules of the project.
      # It shows the functions and plugins enabled in this project.
      # @param project_id [Integer] The project ID of the project to return.
      # @return [Array<Hash>] An array of hashes containing module information.
      def project_enabled_modules(project_id:)
        project = Project.find(project_id)
        return ToolResponse.create_error "Project not found" unless project
        return ToolResponse.create_error "You don't have permission to view this project" unless accessible_project? project

        enabled_modules = project.enabled_modules.map do |enabled_module|
          {
            name: enabled_module.name
          }
        end
        json = {
          project_id: project_id,
          enabled_modules: enabled_modules
        }
        json
      end

      define_function :list_project_activities, description: "List all activities of the project. It returns the activity ID, event_datetime, event_type, event_title, event_description, event_url (the path of the activity's page on this Redmine host, including any sub-URI prefix, e.g. \"/issues/1#change-2\"), user_id (the ID of the user who performed the activity, or null if unknown), project ({id, name}), and hours (numeric, only for time_entries activities). Use event_types to filter by event type (e.g. [\"issues\", \"time_entries\"]); multiple types are combined with OR. Omit project_id to list activities across all projects whose data is accessible via AI Helper to the current user (when the all_projects_scope setting is off, this means projects with the AI Helper module enabled)." do
        property :project_id, type: "integer", description: "The project ID of the activities to return. Omit this to list activities across all projects whose data is accessible via AI Helper to the current user.", required: false
        property :author_id, type: "integer", description: "The user ID of the author of the activity. If not specified, it will return all activities.", required: false
        property :limit, type: "integer", description: "The maximum number of activities to return. Defaults to 100 when not specified.", required: false
        property :start_date, type: "string", description: "The start date of the activities to return.", required: false
        property :end_date, type: "string", description: "The end date of the activities to return. If not specified, it will return all activities.", required: false
        property :event_types, type: "array", description: "Filter activities by event type. Multiple types are combined with OR. Omit to return all types. Valid values: issues, changesets, news, documents, files, wiki_edits, messages, time_entries.", required: false do
          item type: "string", description: "An event type to filter by."
        end
      end

      # List all activities of the project. When project_id is omitted, activities are aggregated
      # across all projects whose data is accessible via AI Helper to the current user
      # (see PermissionChecker.data_accessible?, ADR-036 decision table: module-enabled
      # projects always require :view_ai_helper; module-disabled projects are reachable
      # only when the all_projects_scope setting is on).
      # @param project_id [Integer, nil] The project ID of the activities to return. Omit to list activities across all accessible projects.
      # @param author_id [Integer] The user ID of the author of the activity. If not specified, it will return all activities.
      # @param limit [Integer] The maximum number of activities to return. Defaults to 100 when not specified.
      # @param start_date [DateTime] The start date of the activities to return.
      # @param end_date [DateTime] The end date of the activities to return. If not specified, it will return all activities.
      # @param event_types [Array<String>, nil] Filter by event type. Multiple types are OR-combined. Omit for all types.
      #   An error is returned if any value is not a valid event type (see Redmine::Activity.available_event_types).
      # @return [RedmineAiHelper::ToolResponse] A ToolResponse whose value contains :activities, an array of hashes
      #   each with id, event_datetime, event_type, event_title, event_description, event_url, user_id (the ID
      #   of the user who performed the activity, or nil if it cannot be determined), project ({id, name}),
      #   and hours (numeric, only for time_entries activities). event_url is a String: the path of the
      #   activity's page on this Redmine host, including any sub-URI prefix.
      def list_project_activities(project_id: nil, author_id: nil, limit: nil, start_date: nil, end_date: nil, event_types: nil)
        if project_id
          project = Project.find_by(id: project_id)
          return ToolResponse.create_error "Project not found" unless project
          return ToolResponse.create_error "You don't have permission to view this project" unless accessible_project? project
        end

        author = author_id ? User.find(author_id) : nil
        limit ||= 100
        start_date ||= 30.days.ago
        end_date ||= 1.day.from_now

        current_user = User.current
        fetcher = Redmine::Activity::Fetcher.new(current_user, project: project, author: author)
        if event_types.present?
          unknown_event_types = event_types - Redmine::Activity.available_event_types
          if unknown_event_types.any?
            return ToolResponse.create_error "Unknown event_types: #{unknown_event_types.join(', ')}. Valid values: #{Redmine::Activity.available_event_types.join(', ')}."
          end
          fetcher.scope = event_types
        end
        ai_helper_logger.debug "current_user: #{current_user}, project: #{project}, author: #{author}, start_date: #{start_date}, end_date: #{end_date}, limit: #{limit}, event_types: #{event_types}"
        events = fetcher.events(start_date, end_date)

        unless project
          accessible_project_ids = accessible_projects.map(&:id).to_set
          events = events.select { |event| accessible_project_ids.include?(event_project_id(event)) }
        end

        events = events.sort_by(&:event_datetime).reverse.first(limit)

        project_ids = events.map { |event| event_project_id(event) }.compact.uniq
        projects_by_id = Project.where(id: project_ids).index_by(&:id)

        list = []
        events.each do |event|
          list << {
            id: event.id,
            event_datetime: event.event_datetime,
            event_type: event.event_type,
            event_title: event.event_title,
            event_description: event.event_description,
            event_url: activity_event_path(event),
            user_id: event.event_author.is_a?(User) ? event.event_author.id : nil,
            project: format_named_record(projects_by_id[event_project_id(event)]),
            hours: event.is_a?(TimeEntry) ? event.hours : nil
          }
        end
        json = { activities: list }
        ToolResponse.create_success json # TODO: Should just return json?
      end

      # Project ID of an activity event, without loading the project association when the
      # event itself already carries the foreign key.
      # @param event [Object] An activity event returned by Redmine::Activity::Fetcher.
      # @return [Integer, nil] The project ID, or nil if it cannot be determined.
      def event_project_id(event)
        event.respond_to?(:project_id) ? event.project_id : event.project&.id
      end

      # Path of an activity event's page on this Redmine host, including any sub-URI
      # prefix. Redmine's routing hash can hold whole records, so it is never put into a
      # tool result or an error message as is.
      # @param event [Object] An activity event returned by Redmine::Activity::Fetcher.
      # @return [String] The path of the activity's page.
      # @raise [ArgumentError] If the event_url is neither a Hash nor a String.
      # @raise [ActionController::UrlGenerationError] If no route matches the Hash.
      def activity_event_path(event)
        # Called without arguments, as Redmine's activity page does; only_path is added
        # below only for a Hash.
        value = event.event_url
        case value
        when Hash then activity_route_path(event, value)
        when String then value
        else
          raise ArgumentError, "Unsupported event_url of #{describe_event(event)}: #{value.class}"
        end
      end

      define_function :get_metrics, description: "REQUIRED FIRST STEP: Get comprehensive project health metrics for a specific project. You MUST call this function BEFORE generating any project health report. Returns essential raw data including issue statistics, timing metrics, workload distribution, quality metrics, progress metrics, and team metrics that are absolutely necessary for accurate health analysis. Spent time figures (the spent-time workload keys and estimation_accuracy_metrics) are omitted when the current user may not view spent time in the project, and repository_metrics is omitted when the user may not view repository changes." do
        property :project_id, type: "integer", description: "The project ID to get health metrics for.", required: true
        property :version_id, type: "integer", description: "The version ID to filter metrics by. If not specified, returns metrics for all versions.", required: false
        property :start_date, type: "string", description: "Start date for metrics collection in YYYY-MM-DD format. If not specified, uses 30 days ago.", required: false
        property :end_date, type: "string", description: "End date for metrics collection in YYYY-MM-DD format. If not specified, uses today.", required: false
      end

      # Retrieve comprehensive project health metrics for a specific project.
      # This method aggregates various statistics including issue counts, timing,
      # workload distribution, quality indicators, progress tracking, and team metrics.
      # Should be called before generating any project health report.
      # @param project_id [Integer] The project ID to get health metrics for.
      # @param version_id [Integer, nil] The version ID to filter metrics by.
      # @param start_date [String, nil] Start date in YYYY-MM-DD format (defaults to 30 days ago).
      # @param end_date [String, nil] End date in YYYY-MM-DD format (defaults to today).
      # @return [Hash] A hash containing project metrics for the issues visible to the current user:
      #   issue statistics, timing metrics, workload metrics, quality metrics, progress metrics,
      #   member metrics, update frequency metrics and attachment metrics. Without view_time_entries
      #   the workload metrics lack the keys in ProjectMetricsCalculator::SPENT_TIME_WORKLOAD_KEYS and
      #   there is no estimation_accuracy_metrics key; without view_changesets there is no
      #   repository_metrics key.
      def get_metrics(project_id:, version_id: nil, start_date: nil, end_date: nil)
        ai_helper_logger.info "get_metrics called with args: project_id=#{project_id}, version_id=#{version_id}, start_date=#{start_date}, end_date=#{end_date}"

        begin
          project = Project.find(project_id)
          raise "Project not found" unless project
          raise "You don't have permission to view this project" unless accessible_project? project

          start_date_obj = start_date ? Date.parse(start_date) : nil
          end_date_obj = end_date ? Date.parse(end_date) : nil
          user = User.current
          visible_issues = project.issues.visible(user)

          if start_date_obj || end_date_obj
            start_date_obj ||= 30.days.ago.to_date
            end_date_obj ||= Date.current
            issues_scope = visible_issues.where(created_on: start_date_obj.beginning_of_day..end_date_obj.end_of_day)
          else
            start_date_obj = nil
            end_date_obj = nil
            issues_scope = visible_issues
          end
          issues_scope = issues_scope.where(fixed_version_id: version_id) if version_id

          # Limit the number of issues to prevent memory issues and long processing times
          # For health reports, we typically don't need more than 10,000 issues for meaningful analysis
          issues = issues_scope.includes(:status, :priority, :tracker, :assigned_to, :author, :fixed_version, :time_entries, :attachments).limit(10000)

          metrics_calculator = RedmineAiHelper::ProjectMetricsCalculator.new
          can_view_time = user.allowed_to?(:view_time_entries, project)
          can_view_changesets = user.allowed_to?(:view_changesets, project)

          metrics = {
            project_info: {
              id: project.id,
              name: project.name,
              identifier: project.identifier,
              created_on: project.created_on,
              last_activity_date: project.last_activity_date
            },
            period: {
              start_date: start_date_obj,
              end_date: end_date_obj,
              version_id: version_id
            },
            issue_statistics: metrics_calculator.calculate_issue_statistics(issues),
            timing_metrics: metrics_calculator.calculate_timing_metrics(issues),
            workload_metrics: metrics_calculator.calculate_workload_metrics(issues),
            quality_metrics: metrics_calculator.calculate_quality_metrics(issues),
            progress_metrics: metrics_calculator.calculate_progress_metrics(issues),
            member_metrics: metrics_calculator.calculate_member_metrics(issues),
            update_frequency_metrics: metrics_calculator.calculate_update_frequency_metrics(issues),
            # Spent time and repository figures are omitted (not zeroed) without the matching permission.
            **(can_view_time ? { estimation_accuracy_metrics: metrics_calculator.calculate_estimation_accuracy_metrics(issues) } : {}),
            attachment_metrics: metrics_calculator.calculate_attachment_metrics(issues),
            **(can_view_changesets ? { repository_metrics: repository_metrics_for(metrics_calculator, project, version_id, start_date_obj, end_date_obj) } : {})
          }
          metrics[:workload_metrics] = metrics[:workload_metrics].except(*RedmineAiHelper::ProjectMetricsCalculator::SPENT_TIME_WORKLOAD_KEYS) unless can_view_time

          ai_helper_logger.info "get_metrics returning: #{metrics.to_json}"
          # ToolResponse.create_success metrics
          metrics
        rescue => e
          ai_helper_logger.error "get_metrics error: #{e.message}"
          ai_helper_logger.error e.backtrace.join("\n")
          raise e
        end
      end

      define_function :capable_project_props, description: "Return the values that can be set when creating or updating a project: the parent projects you may choose, whether the top level is allowed, whether you may set is_public, inherit_members, and the enabled modules, the available modules, the trackers with their assigned flag, the project custom fields with their possible values, the default is_public, and the sequential identifier when enabled. Omit project_id for creating a new project; pass project_id for updating an existing one." do
        property :project_id, type: "integer", description: "The ID of the project to update. Omit to get the values for creating a new project.", required: false
      end

      # Return the values that can be set when creating or updating a project.
      # @param project_id [Integer, nil] The project ID, or nil for a new project.
      # @return [Hash] The capability props, or { error: } for a user-caused failure.
      def capable_project_props(project_id: nil)
        user_errors_as_result do
          if project_id
            project = readable_project!(project_id: project_id, permission: :edit_project)
          else
            unless User.current.allowed_to?({ controller: "projects", action: "create" }, nil, global: true)
              raise UserError, "Permission denied: projects/create (neither add_project nor add_subprojects is granted)"
            end
            project = Project.new
          end
          project_props(project)
        end
      end

      private

      # Path for the routing Hash of an activity event.
      # @param event [Object] The activity event the Hash belongs to.
      # @param route [Hash] The routing Hash returned by its event_url.
      # @return [String] The path of the route.
      # @raise [ActionController::UrlGenerationError] If no route matches the Hash.
      def activity_route_path(event, route)
        url_for(route.merge(only_path: true))
      rescue ActionController::UrlGenerationError
        # Rails' message inspects the whole Hash, records included. Replace it, and drop
        # the cause so that the original message does not reach logs through it.
        raise ActionController::UrlGenerationError,
              "No route for event_url of #{describe_event(event)}; keys: #{route.keys.sort_by(&:to_s)}", cause: nil
      end

      # Identifies an activity event in an error message without its record columns.
      # @param event [Object] An activity event.
      # @return [String] Its class, ID and event type.
      def describe_event(event)
        "#{event.class.name} #{event.id} (event_type: #{event.event_type})"
      end

      # Build the capable_project_props hash for a new or existing project.
      # @param project [Project] The (possibly unsaved) project.
      # @return [Hash] The capability props.
      def project_props(project)
        parents = project.allowed_parents(User.current)
        # The candidate list is at most a handful of projects; read the flag once
        # so accessible_project? does not re-read the settings row per project.
        scope_flag = AiHelperSetting.all_projects_scope?
        {
          project_id: project.id,
          allowed_parents: parents.compact.select { |p| accessible_project?(p, all_projects_scope: scope_flag) }.map { |p| { id: p.id, name: p.name } },
          top_level_allowed: parents.include?(nil),
          can_set_is_public: project.safe_attribute?("is_public", User.current),
          can_set_inherit_members: project.safe_attribute?("inherit_members", User.current),
          can_select_modules: project.safe_attribute?("enabled_module_names", User.current),
          available_modules: Redmine::AccessControl.available_project_modules.map(&:to_s),
          enabled_modules: project.enabled_module_names,
          trackers: Tracker.sorted.map do |tracker|
            { id: tracker.id, name: tracker.name, assigned: project.tracker_ids.include?(tracker.id) }
          end,
          custom_fields: project.visible_custom_field_values.map { |value| project_custom_field_to_hash(value) },
          default_is_public: project.new_record? ? Setting.default_projects_public? : project.is_public,
          sequential_identifier: Setting.sequential_project_identifiers? ? Project.next_identifier : nil
        }
      end

      # Convert a project custom field value to the shape of contracts/project_tools.md.
      # @param value [CustomFieldValue] The custom field value.
      # @return [Hash] The custom field description.
      def project_custom_field_to_hash(value)
        custom_field = value.custom_field
        {
          id: custom_field.id,
          name: custom_field.name,
          field_format: custom_field.field_format,
          is_required: custom_field.is_required,
          multiple: custom_field.multiple?,
          possible_values: custom_field.possible_values_options(value.customized).map { |option| possible_value_hash(option) },
          default_value: custom_field.default_value
        }
      end

      # Convert one entry of CustomField#possible_values_options to { value:, label: }.
      # @param option [String, Array] A value, or a [label, value] pair.
      # @return [Hash] The possible value.
      # @raise [ArgumentError] on any other entry type.
      def possible_value_hash(option)
        case option
        when String then { value: option, label: option }
        when Array
          label, val = option
          { value: (val || label).to_s, label: label.to_s }
        else raise ArgumentError, "Unexpected possible value: #{option.inspect}"
        end
      end

      # Repository metrics of the project; empty for a version, because changesets are not tied to versions.
      # @param calculator [RedmineAiHelper::ProjectMetricsCalculator] The calculator.
      # @param project [Project] The project.
      # @param version_id [Integer, nil] The version the metrics are limited to.
      # @param start_date [Date, nil] Start of the period.
      # @param end_date [Date, nil] End of the period.
      # @return [Hash] The repository metrics.
      def repository_metrics_for(calculator, project, version_id, start_date, end_date)
        return {} if version_id

        calculator.calculate_repository_metrics(project, start_date: start_date, end_date: end_date)
      end

      # Format the project custom field values the user may see.
      # @param project [Project] The project.
      # @param user [User] The user whose visibility applies.
      # @return [Array<Hash>] id, name and value of each visible custom field.
      def format_project_custom_fields(project, user)
        project.visible_custom_field_values(user).map do |cfv|
          { id: cfv.custom_field.id, name: cfv.custom_field.name, value: cfv.value }
        end
      end
    end
  end
end
