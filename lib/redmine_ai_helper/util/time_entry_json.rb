# frozen_string_literal: true

# This file is part of Redmine AI Helper plugin for Redmine.
module RedmineAiHelper
  module Util
    # Converts a time entry to the hash returned by the time entry tools.
    # Only identifiers and names of linked records are serialized, and every
    # returned string is valid UTF-8: invalid bytes of stored text are replaced
    # by U+FFFD and reported through +text_damaged+ (ADR-075). Loaded records are
    # neither saved nor modified.
    module TimeEntryJson
      # Attributes that a Redmine user name format can be composed of.
      USER_NAME_ATTRIBUTES = %w[firstname lastname login].freeze

      # Convert a time entry visible to the current user.
      # @param entry [TimeEntry] The time entry.
      # @return [Hash] { id:, spent_on:, hours:, user:, project:, issue:, activity:,
      #   comments:, text_damaged: }. The issue subject is present only when the
      #   current user may see the issue.
      def format_time_entry(entry)
        user, user_damaged = format_time_entry_user(entry.user)
        project, project_damaged = format_time_entry_named_record(entry.project)
        issue, issue_damaged = format_time_entry_issue(entry.issue)
        activity, activity_damaged = format_time_entry_activity(entry.activity)
        comments, comments_damaged = clean_time_entry_text(entry.comments)

        {
          id: entry.id,
          spent_on: entry.spent_on.iso8601.encode(Encoding::UTF_8),
          hours: entry.hours.to_f.round(2),
          user: user,
          project: project,
          issue: issue,
          activity: activity,
          comments: comments,
          text_damaged: [ user_damaged, project_damaged, issue_damaged, activity_damaged, comments_damaged ].any?
        }
      end

      private

      # Convert a record identified by its ID and name.
      # @param record [Project, TimeEntryActivity] The record.
      # @return [Array(Hash, Boolean)] { id:, name: } and whether the name was damaged.
      def format_time_entry_named_record(record)
        name, damaged = clean_time_entry_text(record.name)
        [ { id: record.id, name: name }, damaged ]
      end

      # Convert the activity of an entry.
      # @param activity [TimeEntryActivity, nil] The activity, nil when its record is missing.
      # @return [Array(Hash, Boolean)] { id:, name: } or nil, and whether the name was damaged.
      def format_time_entry_activity(activity)
        return [ nil, false ] if activity.nil?

        format_time_entry_named_record(activity)
      end

      # Convert the issue of an entry. The subject of an issue the current user
      # may not see is neither returned nor examined.
      # @param issue [Issue, nil] The issue, nil for an entry logged on the project.
      # @return [Array(Hash, Boolean)] { id:, subject: }, { id: } or nil, and whether
      #   the subject was damaged.
      def format_time_entry_issue(issue)
        return [ nil, false ] if issue.nil?
        return [ { id: issue.id }, false ] unless issue.visible?

        subject, damaged = clean_time_entry_text(issue.subject)
        [ { id: issue.id, subject: subject }, damaged ]
      end

      # Convert the user of an entry, composing the name from cleaned attributes
      # according to the configured name format. Attributes with different
      # encoding labels cannot be joined, so they are cleaned before composing.
      # @param user [User] The user.
      # @return [Array(Hash, Boolean)] { id:, name: } and whether a used attribute was damaged.
      def format_time_entry_user(user)
        format_string = User.name_formatter[:string]
        copy = user.dup
        flags = USER_NAME_ATTRIBUTES.select { |attribute| format_string.include?(attribute) }.map do |attribute|
          text, damaged = clean_time_entry_text(user[attribute])
          copy[attribute] = text
          damaged
        end
        # The explicit format is required: without it User#name returns the name
        # memoized from the original attributes, which dup keeps.
        [ { id: user.id, name: copy.name(Setting.user_format) }, flags.any? ]
      end

      # Return a stored text as valid UTF-8 without touching the original.
      # @param value [String, nil] The stored text.
      # @return [Array(String, Boolean)] The text (or nil) and whether invalid bytes were replaced.
      # @raise [ArgumentError] when the value is neither a String nor nil.
      def clean_time_entry_text(value)
        case value
        when nil
          [ nil, false ]
        when String
          text = value.dup.force_encoding(Encoding::UTF_8)
          text.valid_encoding? ? [ text, false ] : [ text.scrub("\uFFFD"), true ]
        else
          raise ArgumentError, "Expected a String or nil, got #{value.class}"
        end
      end
    end
  end
end
