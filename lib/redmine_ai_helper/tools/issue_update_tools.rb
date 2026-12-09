# frozen_string_literal: true

require "set"
require "redmine_ai_helper/base_tools"
require "redmine_ai_helper/util/issue_json"

module RedmineAiHelper
  module Tools
    # IssueUpdateTools is a specialized tool for handling Redmine issue updates.
    class IssueUpdateTools < RedmineAiHelper::BaseTools
      include RedmineAiHelper::Util::IssueJson

      # Tool arguments checked with Issue#safe_attribute?, mapped to the Issue attribute they set.
      # tracker_id and status_id are checked separately because they have their own rules.
      CHECKED_ARGUMENTS = {
        "subject" => "subject",
        "priority_id" => "priority_id",
        "category_id" => "category_id",
        "version_id" => "fixed_version_id",
        "assigned_to_id" => "assigned_to_id",
        "description" => "description",
        "start_date" => "start_date",
        "due_date" => "due_date",
        "done_ratio" => "done_ratio",
        "estimated_hours" => "estimated_hours",
        "is_private" => "is_private"
      }.freeze
      define_function :create_new_issue, description: "Create a new issue in the database.", write: true do
        property :project_id, type: "integer", description: "The project ID of the issue to create.", required: true
        property :tracker_id, type: "integer", description: "The tracker ID of the issue to create.", required: true
        property :subject, type: "string", description: "The subject of the issue to create.", required: true
        property :status_id, type: "integer", description: "The status ID of the issue to create.", required: true
        property :priority_id, type: "integer", description: "The priority ID of the issue to create.", required: false
        property :category_id, type: "integer", description: "The category ID of the issue to create.", required: false
        property :version_id, type: "integer", description: "The version ID of the issue to create.", required: false
        property :assigned_to_id, type: "integer", description: "The assigned to ID of the issue to create.", required: false
        property :description, type: "string", description: "The description of the issue to create.", required: false
        property :start_date, type: "string", description: "The start date of the issue to create.", required: false
        property :due_date, type: "string", description: "The due date of the issue to create.", required: false
        property :done_ratio, type: "integer", description: "The done ratio of the issue to create.", required: false
        property :is_private, type: "boolean", description: "The is_private of the issue to create.", required: false
        property :estimated_hours, type: "string", description: "The estimated hours of the issue to create.", required: false
        property :custom_fields, type: "array", description: "The custom fields of the issue to create.", required: false do
          item type: "object", description: "The custom field of the issue to create." do
            property :field_id, type: "integer", description: "The field ID of the custom field.", required: true
            property :value, type: "string", description: "The value of the custom field.", required: true
          end
        end
        property :parent_issue_id, type: "integer", description: "The parent issue ID. When specified, the created issue becomes a child of the parent issue. Requires the manage_subtasks permission.", required: false
        property :relations, type: "array", description: "Relations to create between the new issue and existing issues. Requires the manage_issue_relations permission.", required: false do
          item type: "object", description: "A relation to create." do
            property :issue_id, type: "integer", description: "The ID of the related issue.", required: true
            property :relation_type, type: "string", description: "The relation type. Valid values: relates, duplicates, duplicated, blocks, blocked, precedes, follows, copied_to, copied_from.", required: true
          end
        end
        property :validate_only, type: "boolean", description: "If true, only validate the issue and do not create it.", required: false
      end
      # Create a new issue in the database.
      # Every check also runs when validate_only is true, and nothing is saved when one fails.
      # A failure caused by the request is returned as { error: message } (see BaseTools::UserError):
      # the project is missing or inaccessible; the user lacks add_issues; the tracker is not one
      # the user may add issues with; the status is not one the workflow offers for new issues;
      # a field is one Redmine would not accept from the user (read-only, disabled, derived, or
      # is_private without set_issues_private / set_own_issues_private); a custom field is not
      # enabled for the issue or not editable by the user; parent_issue_id is given without
      # manage_subtasks or names an issue the user cannot see; relations are given without
      # manage_issue_relations or name an issue the user cannot see; or the issue does not validate.
      # See docs/adr/079-issue-write-tools-authorization.md.
      # @return [Hash] the issue data, or { error: message }
      def create_new_issue(project_id:, tracker_id:, subject:, status_id:, priority_id: nil, category_id: nil, version_id: nil, assigned_to_id: nil, description: nil, start_date: nil, due_date: nil, done_ratio: nil, is_private: false, estimated_hours: nil, custom_fields: [], parent_issue_id: nil, relations: [], validate_only: false)
        user_errors_as_result do
          custom_fields = deep_symbolize_array(custom_fields)
          relations = deep_symbolize_array(relations)
          project = Project.find_by(id: project_id)
          raise(UserError, "Project not found. id = #{project_id}") unless project
          raise(UserError, "Project is not accessible: id = #{project_id}") unless accessible_project?(project)
          raise(UserError, "Permission denied") unless User.current.allowed_to?(:add_issues, project)
          unless Issue.allowed_target_trackers(project, User.current).exists?(id: tracker_id)
            raise(UserError, "Permission denied: tracker #{tracker_id} is not allowed for new issues in project #{project_id}")
          end
          if parent_issue_id && !User.current.allowed_to?(:manage_subtasks, project)
            raise(UserError, "Permission denied: managing subtasks is not allowed in project #{project_id}")
          end

          issue = Issue.new
          issue.project_id = project_id
          issue.author_id = User.current.id
          issue.tracker_id = tracker_id
          issue.subject = subject
          issue.status_id = status_id
          issue.priority_id = priority_id if priority_id
          issue.category_id = category_id if category_id
          issue.fixed_version_id = version_id if version_id
          issue.assigned_to_id = assigned_to_id if assigned_to_id
          issue.description = description
          issue.start_date = start_date
          issue.due_date = due_date
          issue.done_ratio = done_ratio
          issue.is_private = is_private
          issue.estimated_hours = estimated_hours.to_f if estimated_hours

          target = "new issues in project #{project_id}"
          custom_values = requested_custom_values(issue, custom_fields, target)
          issue.custom_field_values = custom_values unless custom_values.empty?
          requested = requested_changes(tracker_id: tracker_id, status_id: status_id, subject: subject,
                                        priority_id: priority_id, category_id: category_id, version_id: version_id,
                                        assigned_to_id: assigned_to_id, description: description,
                                        start_date: start_date, due_date: due_date, done_ratio: done_ratio,
                                        estimated_hours: estimated_hours, is_private: is_private)
          authorize_issue_changes!(issue, requested, target)

          if parent_issue_id
            find_visible_issue!(parent_issue_id, "Parent issue")
            issue.parent_issue_id = parent_issue_id
          end

          authorize_relations!(project, relations)
          validate_relations!(relations)

          if validate_only
            unless issue.valid?
              raise(UserError, "Validation failed. #{issue.errors.full_messages.join(", ")}")
            end
            return generate_issue_data(issue)
          end

          Issue.transaction do
            unless issue.save
              raise(UserError, "Failed to create a new issue. #{issue.errors.full_messages.join(", ")}")
            end

            create_relations!(issue, relations)
          end

          generate_issue_data(issue)
        end
      end

      define_function :update_issue, description: "Update an issue in the database.", write: true do
        property :issue_id, type: "integer", description: "The issue ID of the issue to update.", required: true
        property :subject, type: "string", description: "The subject of the issue to update.", required: false
        property :tracker_id, type: "integer", description: "The tracker ID of the issue to update.", required: false
        property :status_id, type: "integer", description: "The status ID of the issue to update.", required: false
        property :priority_id, type: "integer", description: "The priority ID of the issue to update.", required: false
        property :category_id, type: "integer", description: "The category ID of the issue to update.", required: false
        property :version_id, type: "integer", description: "The version ID of the issue to update.", required: false
        property :assigned_to_id, type: "integer", description: "The assigned to ID of the issue to update.", required: false
        property :description, type: "string", description: "The description of the issue to update.", required: false
        property :start_date, type: "string", description: "The start date of the issue to update.", required: false
        property :due_date, type: "string", description: "The due date of the issue to update.", required: false
        property :done_ratio, type: "integer", description: "The done ratio of the issue to update.", required: false
        property :is_private, type: "boolean", description: "The is_private of the issue to update.", required: false
        property :estimated_hours, type: "string", description: "The estimated hours of the issue to update.", required: false
        property :custom_fields, type: "array", description: "The custom fields of the issue to update.", required: false do
          item type: "object", description: "The custom field of the issue to update." do
            property :field_id, type: "integer", description: "The field ID of the custom field.", required: true
            property :value, type: "string", description: "The value of the custom field.", required: true
          end
        end
        property :parent_issue_id, type: "integer", description: "The parent issue ID. Set to 0 to clear the parent (remove the parent-child relationship). When nil, the existing parent relationship is unchanged. Changing the parent requires the manage_subtasks permission.", required: false
        property :relations_to_add, type: "array", description: "Relations to add between this issue and other issues. Requires the manage_issue_relations permission.", required: false do
          item type: "object", description: "A relation to add." do
            property :issue_id, type: "integer", description: "The ID of the related issue.", required: true
            property :relation_type, type: "string", description: "The relation type. Valid values: relates, duplicates, duplicated, blocks, blocked, precedes, follows, copied_to, copied_from.", required: true
          end
        end
        property :relations_to_remove, type: "array", description: "Relations to remove between this issue and other issues. The issue_id uniquely identifies the relation to remove. Requires the manage_issue_relations permission.", required: false do
          item type: "object", description: "A relation to remove." do
            property :issue_id, type: "integer", description: "The ID of the related issue whose relation should be removed.", required: true
          end
        end
        property :comment_to_add, type: "string", description: "Comment to add to the issue. To insert a newline, you need to insert a blank line. Otherwise, it will be concatenated into a single line. Requires the add_issue_notes permission.", required: false
        property :validate_only, type: "boolean", description: "If true, only validate the issue and do not update it.", required: false
      end
      # Update an issue in the database.
      # Every check also runs when validate_only is true, and nothing is saved when one fails.
      # A failure caused by the request is returned as { error: message } (see BaseTools::UserError):
      # the issue is missing or not visible to the user (both give the same message); the project
      # is inaccessible; the user may neither edit the issue nor add notes; a requested tracker,
      # status, field or custom field value is one Redmine would not accept from the user; a comment
      # is given without add_issue_notes; a custom field is not enabled for the issue; the parent
      # change is not allowed or the parent is not visible; relations are given without
      # manage_issue_relations or name an issue the user cannot see; or the issue does not validate.
      # A value equal to the current one is not checked. See docs/adr/079-issue-write-tools-authorization.md.
      # @return [Hash] the issue data, or { error: message }
      def update_issue(issue_id:, subject: nil, tracker_id: nil, status_id: nil, priority_id: nil, category_id: nil, version_id: nil, assigned_to_id: nil, description: nil, start_date: nil, due_date: nil, done_ratio: nil, is_private: false, estimated_hours: nil, custom_fields: [], parent_issue_id: nil, relations_to_add: [], relations_to_remove: [], comment_to_add: nil, validate_only: false)
        user_errors_as_result do
          custom_fields = deep_symbolize_array(custom_fields)
          relations_to_add = deep_symbolize_array(relations_to_add)
          relations_to_remove = deep_symbolize_array(relations_to_remove)
          issue = find_visible_issue!(issue_id)
          raise(UserError, "Project is not accessible: id = #{issue.project_id}") unless accessible_project?(issue.project)
          raise(UserError, "Permission denied") unless issue.editable?(User.current)

          if comment_to_add
            issue.init_journal(User.current, comment_to_add)
          else
            issue.init_journal(User.current)
          end

          # Redmine judges a tracker change by the workflow of the issue before the change
          # (Issue#safe_attributes= checks tracker_id before assigning it), so read it here.
          tracker_editable = issue.safe_attribute?("tracker_id", User.current)
          issue.subject = subject if subject
          issue.tracker_id = tracker_id if tracker_id
          issue.status_id = status_id if status_id
          issue.priority_id = priority_id if priority_id
          issue.category_id = category_id if category_id
          issue.fixed_version_id = version_id if version_id
          issue.assigned_to_id = assigned_to_id if assigned_to_id
          issue.description = description if description
          issue.start_date = start_date if start_date
          issue.due_date = due_date if due_date
          issue.done_ratio = done_ratio if done_ratio
          issue.is_private = is_private if is_private
          issue.estimated_hours = estimated_hours.to_f if estimated_hours

          target = "issue #{issue.id}"
          custom_field_values = issue.custom_field_values.each_with_object({}) do |cf_value, hash|
            hash[cf_value.custom_field_id] = cf_value.value
          end
          custom_field_values.merge!(requested_custom_values(issue, custom_fields, target))

          issue.custom_field_values = custom_field_values unless custom_field_values.empty?
          requested = requested_changes(tracker_id: tracker_id, status_id: status_id, subject: subject,
                                        priority_id: priority_id, category_id: category_id, version_id: version_id,
                                        assigned_to_id: assigned_to_id, description: description,
                                        start_date: start_date, due_date: due_date, done_ratio: done_ratio,
                                        estimated_hours: estimated_hours, is_private: is_private)
          authorize_issue_changes!(issue, requested, target, comment_to_add: comment_to_add, tracker_editable: tracker_editable)

          unless parent_issue_id.nil?
            # 0 asks to clear the parent.
            new_parent_id = parent_issue_id.zero? ? nil : parent_issue_id
            authorize_parent_change!(issue, new_parent_id, parent_issue_id)
            issue.parent_issue_id = new_parent_id
          end

          authorize_relations!(issue.project, relations_to_add, relations_to_remove)
          validate_relations!(relations_to_add)

          if validate_only
            unless issue.valid?
              raise(UserError, "Validation failed. #{issue.errors.full_messages.join(", ")}")
            end
            return generate_issue_data(issue)
          end

          Issue.transaction do
            unless issue.save
              raise(UserError, "Failed to update the issue #{issue.id}. #{issue.errors.full_messages.join(", ")}")
            end

            (relations_to_remove || []).each do |rel|
              next if rel[:issue_id].nil?
              # A relation to an issue the user cannot see is left alone, as if it did not exist.
              next unless visible_issue(rel[:issue_id])

              relation = issue.relations.find { |r| r.issue_from_id == rel[:issue_id] || r.issue_to_id == rel[:issue_id] }
              relation&.destroy
            end

            create_relations!(issue, relations_to_add)
          end

          generate_issue_data(issue)
        end
      end

      private

      # Finds an issue the current user may see.
      # An issue that does not exist and one the user cannot see give the same error,
      # so a caller cannot tell whether a hidden issue exists.
      # @param issue_id [Integer] the issue ID
      # @param label [String] how the error message names the issue
      # @return [Issue] the visible issue
      # @raise [UserError] when the issue is missing or not visible to the current user
      def find_visible_issue!(issue_id, label = "Issue")
        visible_issue(issue_id) || raise(UserError, "#{label} not found. id = #{issue_id}")
      end

      # Finds an issue the current user may see.
      # @param issue_id [Integer] the issue ID
      # @return [Issue, nil] the issue, or nil when it is missing or not visible to the current user
      def visible_issue(issue_id)
        issue = Issue.find_by(id: issue_id)
        issue if issue&.visible?(User.current)
      end

      # Checks a parent issue change of update_issue.
      # Redmine must accept parent_issue_id from the user: it needs manage_subtasks, the right to
      # edit the issue's attributes, and no workflow rule making the parent read-only. That check
      # comes first, so a user who may not change the parent cannot learn whether it exists.
      # @param issue [Issue] the issue being updated
      # @param new_parent_id [Integer, nil] the requested parent ID; nil clears the parent
      # @param requested_value [Integer] the parent_issue_id argument as given, for the error message
      # @raise [UserError] when the user may not change the parent or the parent is not visible
      def authorize_parent_change!(issue, new_parent_id, requested_value)
        if new_parent_id != issue.parent_id && !issue.safe_attribute?("parent_issue_id", User.current)
          unless User.current.allowed_to?(:manage_subtasks, issue.project)
            raise(UserError, "Permission denied: managing subtasks is not allowed in project #{issue.project_id}")
          end

          raise(UserError, "Permission denied: parent_issue_id #{requested_value} is not allowed for issue #{issue.id}")
        end
        find_visible_issue!(new_parent_id, "Parent issue") if new_parent_id
      end

      # Builds the custom field values the caller asked for, keyed by custom field ID.
      # An entry without field_id is skipped with a warning, and an ID that names no custom field
      # is skipped. A custom field that exists but is not enabled for the issue (its tracker and
      # project) is refused, because Redmine would drop its value without an error.
      # @param issue [Issue] the issue, with its project and tracker already assigned
      # @param custom_fields [Array<Hash>] the custom_fields argument, with symbol keys
      # @param target [String] how the error message names the issue
      # @return [Hash{Integer => Object}] the requested values
      # @raise [UserError] when a custom field is not enabled for the issue
      def requested_custom_values(issue, custom_fields, target)
        custom_fields.each_with_object({}) do |field, values|
          if field[:field_id].nil?
            ai_helper_logger.warn "Skipping custom field with nil field_id"
            next
          end
          custom_field = CustomField.find_by(id: field[:field_id])
          next unless custom_field
          unless issue.available_custom_fields.include?(custom_field)
            raise(UserError, "Custom field #{custom_field.id} is not available for #{target}")
          end

          values[custom_field.id] = field[:value]
        end
      end

      # Collects the arguments the caller specified, keyed by argument name.
      # An argument is specified when it is not nil. is_private false counts as not specified:
      # the tools default it to false, and false never makes an issue private.
      # @param arguments [Hash{Symbol => Object}] the tool arguments
      # @return [Hash{String => Object}] the specified arguments
      def requested_changes(**arguments)
        arguments.delete(:is_private) unless arguments[:is_private]
        arguments.compact.transform_keys(&:to_s)
      end

      # Formats a refused value for an error message. A long string is shortened so a large
      # description is not copied into the error, the log and the response.
      # @param value [Object] the refused value
      # @return [String] the value as inspect shows it
      def describe_value(value)
        value = value.truncate(100) if value.is_a?(String)
        value.inspect
      end

      # Checks that the current user may make the requested changes to the issue.
      # Only arguments the caller specified and that changed the issue are checked, so a value
      # equal to the current one passes. The whole request fails on the first value Redmine
      # would not accept from this user; nothing is silently dropped.
      # @param issue [Issue] the issue with the requested values already assigned
      # @param requested [Hash{String => Object}] the specified arguments, see {#requested_changes}
      # @param target [String] how the error messages name the issue
      # @param comment_to_add [String, nil] the requested comment
      # @param tracker_editable [Boolean] whether Redmine let the user change the tracker of the
      #   issue as it was before the requested values were assigned; ignored for a new issue
      # @raise [UserError] when a requested change is not allowed
      def authorize_issue_changes!(issue, requested, target, comment_to_add: nil, tracker_editable: true)
        user = User.current
        authorize_tracker_change!(issue, requested, target, user, tracker_editable)
        authorize_status_change!(issue, requested, target, user)
        CHECKED_ARGUMENTS.each do |argument, attribute|
          next unless requested.key?(argument) && issue.changed.include?(attribute)
          next if issue.safe_attribute?(attribute, user)

          raise(UserError, "Permission denied: #{argument} #{describe_value(requested[argument])} is not allowed for #{target}")
        end
        authorize_custom_field_changes!(issue, target, user)
        raise(UserError, "Permission denied: adding comments is not allowed for #{target}") if comment_to_add && !issue.notes_addable?(user)
      end

      # Checks a tracker change of an existing issue.
      # A new issue's tracker is checked by create_new_issue before the issue is built.
      # @param issue [Issue] the issue
      # @param requested [Hash{String => Object}] the specified arguments
      # @param target [String] how the error messages name the issue
      # @param user [User] the user making the change
      # @param tracker_editable [Boolean] whether the tracker was editable before the change
      # @raise [UserError] when the tracker is not allowed
      def authorize_tracker_change!(issue, requested, target, user, tracker_editable)
        return unless requested.key?("tracker_id") && !issue.new_record? && issue.tracker_id_changed?
        return if tracker_editable && issue.allowed_target_trackers(user).exists?(id: issue.tracker_id)

        raise(UserError, "Permission denied: tracker #{requested["tracker_id"]} is not allowed for #{target}")
      end

      # Checks a status change. A new issue may only start in a status Redmine offers for new issues.
      # @param issue [Issue] the issue
      # @param requested [Hash{String => Object}] the specified arguments
      # @param target [String] how the error messages name the issue
      # @param user [User] the user making the change
      # @raise [UserError] when the status is not allowed
      def authorize_status_change!(issue, requested, target, user)
        return unless requested.key?("status_id") && (issue.new_record? || issue.status_id_changed?)

        allowed = issue.new_statuses_allowed_to(user)
        return if allowed.any? { |status| status.id == issue.status_id } && (issue.new_record? || issue.safe_attribute?("status_id", user))

        names = allowed.map { |status| "#{status.id} (#{status.name})" }.join(", ")
        raise(UserError, "Permission denied: status #{requested["status_id"]} is not allowed for #{target}. Allowed statuses: #{names}")
      end

      # Checks the custom field values that differ from the values the issue was loaded with.
      # @param issue [Issue] the issue with the requested values already assigned
      # @param target [String] how the error messages name the issue
      # @param user [User] the user making the change
      # @raise [UserError] when a changed custom field is not editable by the user
      def authorize_custom_field_changes!(issue, target, user)
        # editable_custom_field_values does not check that the user may edit the issue's
        # attributes at all; Redmine checks that through the custom_field_values safe attribute.
        editable_ids = []
        editable_ids = issue.editable_custom_field_values(user).map(&:custom_field_id) if issue.safe_attribute?("custom_field_values", user)
        issue.custom_field_values.each do |custom_value|
          next unless custom_value_changed?(custom_value)
          next if editable_ids.include?(custom_value.custom_field_id)

          raise(UserError, "Permission denied: custom field #{custom_value.custom_field_id} value #{describe_value(custom_value.value)} is not allowed for #{target}")
        end
      end

      # Whether a custom value differs from the value the issue was loaded with.
      # Values are compared as lists of non-empty strings, so nil, "" and [] are equal and a
      # value sent as a number equals the stored string.
      # @param custom_value [CustomFieldValue] the custom value
      # @return [Boolean] true when the value changed
      def custom_value_changed?(custom_value)
        normalize = ->(value) { Array(value).map(&:to_s).reject(&:empty?) }
        normalize.call(custom_value.value) != normalize.call(custom_value.value_was)
      end

      # Checks that the current user may manage issue relations when the request names any.
      # @param project [Project] the project of the issue the relations belong to
      # @param relation_lists [Array<Array<Hash>, nil>] the requested relations to add and to remove
      # @raise [UserError] when relations are requested without manage_issue_relations
      def authorize_relations!(project, *relation_lists)
        return if relation_lists.all? { |list| (list || []).empty? }
        return if User.current.allowed_to?(:manage_issue_relations, project)

        raise(UserError, "Permission denied: managing issue relations is not allowed in project #{project.id}")
      end

      # Validates that each relation entry references a visible issue and a valid relation_type.
      # Runs before anything is saved, also when validate_only is true.
      def validate_relations!(relations)
        (relations || []).each do |rel|
          next if rel[:issue_id].nil?
          find_visible_issue!(rel[:issue_id], "Related issue")
          raise(UserError, "Invalid relation_type: #{rel[:relation_type]}") unless IssueRelation::TYPES.key?(rel[:relation_type])
        end
      end

      # Creates IssueRelation records between issue and each entry in relations_list.
      # Skips entries with nil issue_id (with warning) and duplicate relations (idempotent).
      def create_relations!(issue, relations_list)
        # Collect all issues already related to this issue (in either direction) into a Set.
        # Using a DB query rather than issue.relations so that relations created earlier in this
        # method are also reflected (in-memory association is not updated by IssueRelation.create!).
        already_related_issue_ids = IssueRelation
          .where("issue_from_id = :id OR issue_to_id = :id", id: issue.id)
          .pluck(:issue_from_id, :issue_to_id)
          .flatten
          .uniq
          .reject { |related_id| related_id == issue.id }
          .to_set

        (relations_list || []).each do |rel|
          if rel[:issue_id].nil?
            ai_helper_logger.warn "Skipping relation with nil issue_id"
            next
          end
          find_visible_issue!(rel[:issue_id], "Related issue")
          raise(UserError, "Invalid relation_type: #{rel[:relation_type]}") unless IssueRelation::TYPES.key?(rel[:relation_type])
          if already_related_issue_ids.include?(rel[:issue_id])
            ai_helper_logger.info "Skipping duplicate relation to issue_id=#{rel[:issue_id]}"
            next
          end
          IssueRelation.create!(issue_from_id: issue.id, issue_to_id: rel[:issue_id], relation_type: rel[:relation_type])
          already_related_issue_ids << rel[:issue_id]
        end
      end
    end
  end
end
