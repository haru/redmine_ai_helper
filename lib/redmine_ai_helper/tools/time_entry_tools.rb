# frozen_string_literal: true

require "redmine_ai_helper/base_tools"
require "redmine_ai_helper/util/project_write_guard"
require "redmine_ai_helper/util/time_entry_json"

module RedmineAiHelper
  module Tools
    # TimeEntryTools lists individual time entries (timesheet) by work date.
    class TimeEntryTools < RedmineAiHelper::BaseTools
      include RedmineAiHelper::Util::ProjectWriteGuard
      include RedmineAiHelper::Util::TimeEntryJson

      # Largest number of entries returned by one call.
      MAX_ENTRIES = 100

      # Accepted format of a date argument.
      DATE_PATTERN = /\A([0-9]{4})-([0-9]{2})-([0-9]{2})\z/

      define_function :list_time_entries, description: "List individual time entries (timesheet), for questions such as \"what time did I log last week\". Dates filter on the work date (spent_on), not on when the entry was recorded; start_date and end_date are inclusive. Without project_id, one call covers all projects whose data AI Helper may access. Without user_id and all_users, only the current user's entries are returned. Closed projects that AI Helper may not access are missing from the list and the totals. At most 100 entries are returned, newest work date first; total_count and total_hours cover all matching entries, and truncated tells whether the list is partial. text_damaged marks an entry whose stored text had invalid characters, shown as U+FFFD." do
        property :start_date, type: "string", description: "First work date, YYYY-MM-DD", required: false
        property :end_date, type: "string", description: "Last work date, YYYY-MM-DD", required: false
        property :project_id, type: "integer", description: "Limit to one project; subprojects follow the Redmine setting", required: false
        property :user_id, type: "integer", description: "List another user's entries", required: false
        property :all_users, type: "boolean", description: "List the entries of all users the current user may see", required: false
      end
      # List time entries by work date, by default those of the current user.
      # @param start_date [String, nil] First work date (YYYY-MM-DD), inclusive.
      # @param end_date [String, nil] Last work date (YYYY-MM-DD), inclusive.
      # @param project_id [Integer, nil] Limit to this project; its subprojects are
      #   included when Redmine displays their issues.
      # @param user_id [Integer, nil] List the entries of this user.
      # @param all_users [Boolean, nil] When true, list the entries of every user the
      #   current user may see; cannot be combined with user_id.
      # @return [Hash] { time_entries:, total_count:, total_hours:, truncated: }, or
      #   { error: } for a user-caused failure.
      def list_time_entries(start_date: nil, end_date: nil, project_id: nil, user_id: nil, all_users: nil)
        user_errors_as_result do
          raise UserError, "project_id must be an integer" unless project_id.nil? || project_id.is_a?(Integer)
          raise UserError, "user_id must be an integer" unless user_id.nil? || user_id.is_a?(Integer)

          validate_booleans!("all_users" => all_users)
          from = parse_time_entry_date!("start_date", start_date)
          to = parse_time_entry_date!("end_date", end_date)
          raise UserError, "start_date must not be after end_date" if from && to && from > to
          raise UserError, "user_id and all_users cannot be used together" if user_id && all_users == true

          scope = time_entry_scope(from, to)
          unless project_id.nil?
            project = readable_project!(project_id: project_id, permission: :view_time_entries)
            scope = limit_to_project(scope, project)
          end
          scope = scope.where(user_id: time_entry_user_id(user_id)) unless all_users == true

          time_entry_result(scope)
        end
      end

      private

      # Parse an optional date argument.
      # @param name [String] The argument name, used in the error message.
      # @param value [Object] The value given by the caller.
      # @return [Date, nil] The date, nil when the argument was not given.
      # @raise [UserError] when the value is not a valid YYYY-MM-DD date of year 1 or later.
      def parse_time_entry_date!(name, value)
        return nil if value.nil?

        match = DATE_PATTERN.match(value) if value.is_a?(String) && value.valid_encoding?
        parts = match&.captures&.map { |part| Integer(part, 10) }
        unless parts && parts.first >= 1 && Date.valid_date?(*parts)
          raise UserError, "#{name} must be a valid date in YYYY-MM-DD format"
        end

        Date.new(*parts)
      end

      # The entries that both Redmine and AI Helper let the current user read.
      # @param from [Date, nil] First work date, inclusive.
      # @param to [Date, nil] Last work date, inclusive.
      # @return [ActiveRecord::Relation] The matching time entries.
      def time_entry_scope(from, to)
        scope = TimeEntry.visible(User.current)
          .joins(:user)
          .where(RedmineAiHelper::Util::PermissionChecker.data_access_condition(User.current))
        scope = scope.where(spent_on: from..) if from
        scope = scope.where(spent_on: ..to) if to
        scope
      end

      # The ID of the single user whose entries are listed.
      # @param user_id [Integer, nil] The requested user, nil for the current user.
      # @return [Integer] The user ID.
      # @raise [UserError] when the user does not exist or the current user may not see them.
      def time_entry_user_id(user_id)
        return User.current.id if user_id.nil? || user_id == User.current.id

        user = User.visible.find_by(id: user_id)
        raise UserError, "User not found. id = #{user_id}" if user.nil?

        user.id
      end

      # Narrow the entries to a project, as the Spent time page of that project does.
      # @param scope [ActiveRecord::Relation] The entries joined with their projects.
      # @param project [Project] The project.
      # @return [ActiveRecord::Relation] The entries of the project, and of its
      #   subprojects when Redmine displays their issues.
      def limit_to_project(scope, project)
        return scope.where(project_id: project.id) unless Setting.display_subprojects_issues?

        scope.where("#{Project.table_name}.lft >= ? AND #{Project.table_name}.rgt <= ?", project.lft, project.rgt)
      end

      # Build the result: the first entries, and the totals over all of them.
      # @param scope [ActiveRecord::Relation] The matching time entries.
      # @return [Hash] { time_entries:, total_count:, total_hours:, truncated: }
      def time_entry_result(scope)
        total_count = scope.count
        entries = scope
          .preload(:activity, :user, project: :enabled_modules, issue: [ :project, :author, :assigned_to ])
          .order(spent_on: :desc, created_on: :desc, id: :asc)
          .limit(MAX_ENTRIES)

        {
          time_entries: entries.map { |entry| format_time_entry(entry) },
          total_count: total_count,
          total_hours: scope.sum(:hours).to_f.round(2),
          truncated: total_count > MAX_ENTRIES
        }
      end
    end
  end
end
