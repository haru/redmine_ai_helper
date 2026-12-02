# frozen_string_literal: true

# This file is part of Redmine AI Helper plugin for Redmine.
module RedmineAiHelper
  module Util
    # Converts a time entry to the hash returned by the time entry tools.
    # Only identifiers and names of linked records are serialized, never whole
    # ActiveRecord objects, so columns that Redmine does not define (for example
    # a binary column added to the issues table) are never read.
    module TimeEntryJson
      # Convert a time entry visible to the current user.
      # @param entry [TimeEntry] The time entry.
      # @return [Hash] { id:, spent_on:, hours:, user:, project:, issue:, activity:,
      #   comments: }. The issue subject is present only when the current user may
      #   see the issue.
      def format_time_entry(entry)
        {
          id: entry.id,
          spent_on: entry.spent_on.iso8601,
          hours: entry.hours.to_f.round(2),
          user: { id: entry.user.id, name: entry.user.name },
          project: { id: entry.project.id, name: entry.project.name },
          issue: format_time_entry_issue(entry.issue),
          activity: format_time_entry_activity(entry.activity),
          comments: entry.comments
        }
      end

      private

      # Convert the activity of an entry.
      # @param activity [TimeEntryActivity, nil] The activity, nil when its record is missing.
      # @return [Hash, nil] { id:, name: }, or nil when the activity is missing.
      def format_time_entry_activity(activity)
        return nil if activity.nil?

        { id: activity.id, name: activity.name }
      end

      # Convert the issue of an entry. The subject of an issue the current user
      # may not see is not returned.
      # @param issue [Issue, nil] The issue, nil for an entry logged on the project.
      # @return [Hash, nil] { id:, subject: }, { id: } or nil.
      def format_time_entry_issue(issue)
        return nil if issue.nil?
        return { id: issue.id } unless issue.visible?

        { id: issue.id, subject: issue.subject }
      end
    end
  end
end
