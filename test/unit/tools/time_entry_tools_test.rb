# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/base_tools"
require "redmine_ai_helper/mcp/server"

class TimeEntryToolsTest < ActiveSupport::TestCase
  include FactoryBot::Syntax::Methods

  fixtures :projects, :enabled_modules, :users, :members, :member_roles, :roles, :groups_users,
    :enumerations, :issues, :issue_statuses, :trackers

  MODULES = %w[ai_helper time_tracking issue_tracking].freeze
  EMPTY_RESULT = { time_entries: [], total_count: 0, total_hours: 0.0, truncated: false }.freeze

  setup do
    TimeEntry.delete_all
    [ 1, 2, 5 ].each { |project_id| enable_modules(Project.find(project_id)) }
    [ 1, 2 ].each do |role_id|
      role = Role.find(role_id)
      role.add_permission!(:view_ai_helper, :view_time_entries, :view_issues)
      role.update!(time_entries_visibility: "all")
    end
    AiHelperSetting.delete_all
    all_projects_scope(false)
    @previous_user = User.current
    User.current = User.find(2) # jsmith: member of projects 1, 2 and 5
  end

  teardown do
    User.current = @previous_user
  end

  def enable_modules(project)
    MODULES.each do |name|
      EnabledModule.create!(project_id: project.id, name: name) unless project.reload.module_enabled?(name)
    end
  end

  def disable_module(project_id, name)
    EnabledModule.where(project_id: project_id, name: name).delete_all
  end

  def all_projects_scope(value)
    AiHelperSetting.find_or_create.update!(all_projects_scope: value)
  end

  # Create an entry. The user is also its author.
  def log_time(spent_on: "2026-11-25", project: 1, user: 2, created_on: nil, **attributes)
    project = Project.find(project) if project.is_a?(Integer)
    entry = create(:time_entry, project: project, user: User.find(user),
      spent_on: Date.iso8601(spent_on), **attributes)
    entry.update_columns(created_on: Time.zone.parse(created_on)) if created_on
    entry
  end

  def list(**arguments)
    RedmineAiHelper::Tools::TimeEntryTools.new.list_time_entries(**arguments)
  end

  def ids(result)
    assert_not result.key?(:error), "unexpected error: #{result[:error]}"
    result[:time_entries].map { |entry| entry[:id] }
  end

  def count_queries
    count = 0
    callback = lambda do |*, payload|
      count += 1 unless %w[SCHEMA CACHE].include?(payload[:name]) || payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    count
  end

  def tool_class
    RedmineAiHelper::Tools::TimeEntryTools.tool_classes.first
  end

  def call_mcp(**arguments)
    RedmineAiHelper::Mcp::ToolAdapter.adapt(tool_class, source_tools_class: RedmineAiHelper::Tools::TimeEntryTools)
      .call(**arguments)
  end

  context "list_time_entries selection" do
    should "return the entries of all projects in one call" do
      entries = [ 1, 2, 5 ].map { |project_id| log_time(project: project_id) }

      result = list(start_date: "2026-11-23", end_date: "2026-11-29")

      assert_equal entries.map(&:id).sort, ids(result).sort
      assert_equal 3, result[:total_count]
      assert_equal 3.0, result[:total_hours]
    end

    should "include both limits of the period and exclude the days around it" do
      log_time(spent_on: "2026-11-22")
      first = log_time(spent_on: "2026-11-23")
      last = log_time(spent_on: "2026-11-29")
      log_time(spent_on: "2026-11-30")

      result = list(start_date: "2026-11-23", end_date: "2026-11-29")

      assert_equal [ last.id, first.id ], ids(result)
      assert_equal 2, result[:total_count]
      assert_equal 2.0, result[:total_hours]
    end

    should "return an entry recorded after the period with a work date inside it" do
      entry = log_time(spent_on: "2026-11-25", created_on: "2026-12-01 10:00:00")

      assert_equal [ entry.id ], ids(list(start_date: "2026-11-23", end_date: "2026-11-29"))
    end

    should "not return an entry recorded during the period with a work date outside it" do
      log_time(spent_on: "2026-11-10", created_on: "2026-11-25 10:00:00")

      assert_equal EMPTY_RESULT, list(start_date: "2026-11-23", end_date: "2026-11-29")
    end

    should "return one day when start and end are the same date" do
      log_time(spent_on: "2026-11-24")
      entry = log_time(spent_on: "2026-11-25")
      log_time(spent_on: "2026-11-26")

      assert_equal [ entry.id ], ids(list(start_date: "2026-11-25", end_date: "2026-11-25"))
    end

    should "return a successful empty list when nothing matches" do
      assert_equal EMPTY_RESULT, list(start_date: "2026-11-23", end_date: "2026-11-29")
    end

    should "return only the entries of the current user" do
      own = log_time(user: 2)
      other = log_time(user: 3)
      assert TimeEntry.visible(User.current).exists?(id: other.id), "the other entry must be visible"

      result = list

      assert_equal [ own.id ], ids(result)
      assert_equal 1, result[:total_count]
      assert_equal 1.0, result[:total_hours]
    end

    should "apply only a start date" do
      log_time(spent_on: "2026-11-22")
      first = log_time(spent_on: "2026-11-23")
      later = log_time(spent_on: "2026-12-24")

      assert_equal [ later.id, first.id ], ids(list(start_date: "2026-11-23"))
    end

    should "apply only an end date" do
      earlier = log_time(spent_on: "2020-01-02")
      last = log_time(spent_on: "2026-11-29")
      log_time(spent_on: "2026-11-30")

      assert_equal [ last.id, earlier.id ], ids(list(end_date: "2026-11-29"))
    end

    should "include future entries without dates" do
      future = log_time(spent_on: (Date.current + 30).iso8601)

      assert_equal [ future.id ], ids(list)
    end
  end

  context "list_time_entries order, limit and totals" do
    should "return the first 100 entries and count all of them" do
      newest = Date.new(2026, 11, 30)
      entries = (0..100).map { |days| log_time(spent_on: (newest - days).iso8601, hours: 0.5) }

      result = list

      assert_equal entries.first(100).map(&:id), ids(result)
      assert_not_includes ids(result), entries.last.id
      assert_equal 101, result[:total_count]
      assert_equal 50.5, result[:total_hours]
      assert_equal true, result[:truncated]
    end

    should "return a complete list of 100 entries" do
      newest = Date.new(2026, 11, 30)
      100.times { |days| log_time(spent_on: (newest - days).iso8601, hours: 0.5) }

      result = list

      assert_equal 100, ids(result).size
      assert_equal 100, result[:total_count]
      assert_equal 50.0, result[:total_hours]
      assert_equal false, result[:truncated]
    end

    should "order by work date, then recording time, newest first, then by number" do
      early = log_time(spent_on: "2026-11-29", created_on: "2026-11-29 10:00:00")
      late = log_time(spent_on: "2026-11-29", created_on: "2026-11-29 12:00:00")
      tied = log_time(spent_on: "2026-11-29", created_on: "2026-11-29 10:00:00")
      newest = log_time(spent_on: "2026-11-30", created_on: "2026-11-01 09:00:00")

      assert_equal [ newest.id, late.id, early.id, tied.id ], ids(list)
    end

    should "round the total hours to two decimals" do
      2.times { log_time(hours: 0.123) }

      assert_equal 0.25, list[:total_hours]
    end
  end

  context "list_time_entries dates" do
    invalid = [ "2026-02-30", "2026-11", "30/11/2026", "", "0000-01-01", 20_261_130, "2026-11-30\xE0",
      " 2026-11-30", "2026-11-30x", "2026-11-30\n" ]

    %i[start_date end_date].each do |name|
      invalid.each do |value|
        should "reject #{value.inspect} as #{name}" do
          assert_equal({ error: "#{name} must be a valid date in YYYY-MM-DD format" }, list(name => value))
        end
      end

      should "accept the first day of year 1 as #{name}" do
        assert_not list(name => "0001-01-01").key?(:error)
      end
    end

    should "reject a start date after the end date" do
      assert_equal({ error: "start_date must not be after end_date" },
        list(start_date: "2026-11-30", end_date: "2026-11-29"))
    end
  end

  context "list_time_entries data access without a project filter" do
    setup do
      @control = log_time(project: 1)
    end

    should "exclude a project with ai_helper disabled unless all projects are in scope" do
      entry = log_time(project: 2)
      disable_module(2, "ai_helper")

      assert_equal [ @control.id ], ids(list)

      all_projects_scope(true)
      assert_equal [ @control.id, entry.id ].sort, ids(list).sort
    end

    should "exclude a closed project with ai_helper enabled" do
      log_time(project: 2)
      Project.find(2).update_column(:status, Project::STATUS_CLOSED)

      assert_equal [ @control.id ], ids(list)
      all_projects_scope(true)
      assert_equal [ @control.id ], ids(list)
    end

    should "exclude a closed project with ai_helper enabled for an administrator" do
      control = log_time(project: 1, user: 1)
      log_time(project: 2, user: 1)
      Project.find(2).update_column(:status, Project::STATUS_CLOSED)
      User.current = User.find(1)

      assert_equal [ control.id ], ids(list)
    end

    should "include a closed project without ai_helper only when all projects are in scope" do
      entry = log_time(project: 2)
      disable_module(2, "ai_helper")
      Project.find(2).update_column(:status, Project::STATUS_CLOSED)

      assert_equal [ @control.id ], ids(list)

      all_projects_scope(true)
      assert_equal [ @control.id, entry.id ].sort, ids(list).sort
    end

    should "exclude an archived project" do
      log_time(project: 2)
      Project.find(2).update_column(:status, Project::STATUS_ARCHIVED)
      all_projects_scope(true)

      assert_equal [ @control.id ], ids(list)
    end

    should "exclude a project with time tracking disabled" do
      log_time(project: 2)
      disable_module(2, "time_tracking")

      result = list

      assert_equal [ @control.id ], ids(result)
      assert_equal 1, result[:total_count]
    end

    should "exclude a project where the role may not view time entries" do
      log_time(project: 2)
      Role.find(2).remove_permission!(:view_time_entries)
      User.current = User.find(2)

      result = list

      assert_equal [ @control.id ], ids(result)
      assert_equal 1.0, result[:total_hours]
    end

    should "exclude a private project without membership" do
      project = create(:project, is_public: false)
      enable_modules(project)
      log_time(project: project.reload)
      all_projects_scope(true)

      assert_equal [ @control.id ], ids(list)
    end
  end

  context "list_time_entries limited to one project" do
    setup do
      @parent = log_time(spent_on: "2026-11-27", project: 1)
      @child = log_time(spent_on: "2026-11-26", project: 5)
      @unrelated = log_time(spent_on: "2026-11-25", project: 2)
    end

    should "include subprojects when Redmine displays their issues" do
      result = with_settings(display_subprojects_issues: "1") { list(project_id: 1) }

      assert_equal [ @parent.id, @child.id ], ids(result)
      assert_equal 2, result[:total_count]
      assert_equal 2.0, result[:total_hours]
    end

    should "exclude subprojects when Redmine does not display their issues" do
      result = with_settings(display_subprojects_issues: "0") { list(project_id: 1) }

      assert_equal [ @parent.id ], ids(result)
      assert_equal 1, result[:total_count]
      assert_equal 1.0, result[:total_hours]
    end

    should "not include the parent or projects elsewhere in the tree" do
      with_settings(display_subprojects_issues: "1") do
        assert_equal [ @child.id ], ids(list(project_id: 5))
        assert_equal [ @unrelated.id ], ids(list(project_id: 2))
      end
    end

    should "apply the period within the project" do
      result = with_settings(display_subprojects_issues: "1") do
        list(project_id: 1, start_date: "2026-11-27", end_date: "2026-11-27")
      end

      assert_equal [ @parent.id ], ids(result)
    end

    should "leave out a subproject without ai_helper unless all projects are in scope" do
      disable_module(5, "ai_helper")

      with_settings(display_subprojects_issues: "1") do
        assert_equal [ @parent.id ], ids(list(project_id: 1))

        all_projects_scope(true)
        assert_equal [ @parent.id, @child.id ], ids(list(project_id: 1))
      end
    end

    should "leave out a subproject where the role may not view time entries" do
      MemberRole.where(member_id: Member.where(user_id: 2, project_id: 5).select(:id)).update_all(role_id: 2)
      Role.find(2).remove_permission!(:view_time_entries)
      User.current = User.find(2)

      result = with_settings(display_subprojects_issues: "1") { list(project_id: 1) }

      assert_equal [ @parent.id ], ids(result)
      assert_equal 1.0, result[:total_hours]
    end

    [ "1", 1.5 ].each do |value|
      should "reject #{value.inspect} as project_id" do
        assert_equal({ error: "project_id must be an integer" }, list(project_id: value))
      end
    end

    should "report a missing project as not found" do
      assert_equal({ error: "Project not found. id = 999999" }, list(project_id: 999_999))
    end

    should "report a project the requester cannot see as not found" do
      project = create(:project, is_public: false)
      enable_modules(project)
      all_projects_scope(true)

      assert_equal({ error: "Project not found. id = #{project.id}" }, list(project_id: project.id))
    end

    should "report an archived project as not found" do
      Project.find(2).update_column(:status, Project::STATUS_ARCHIVED)

      assert_equal({ error: "Project not found. id = 2" }, list(project_id: 2))
    end

    should "reject a project without ai_helper when only enabled projects are in scope" do
      disable_module(2, "ai_helper")

      assert_equal({ error: "Project is not accessible: id = 2" }, list(project_id: 2))
    end

    should "accept a project without ai_helper when all projects are in scope" do
      disable_module(2, "ai_helper")
      all_projects_scope(true)

      assert_equal [ @unrelated.id ], ids(list(project_id: 2))
    end

    should "reject a closed project with ai_helper enabled" do
      Project.find(2).update_column(:status, Project::STATUS_CLOSED)
      all_projects_scope(true)

      assert_equal({ error: "Project is not accessible: id = 2" }, list(project_id: 2))
    end

    should "reject a project where the role may not view time entries" do
      Role.find(1).remove_permission!(:view_time_entries)
      User.current = User.find(2)

      assert_equal({ error: "Permission denied: view_time_entries on project 1" }, list(project_id: 1))
    end

    should "reject a project with time tracking disabled" do
      disable_module(1, "time_tracking")

      assert_equal({ error: "Permission denied: view_time_entries on project 1" }, list(project_id: 1))
    end

    should "report a bad project_id before a bad date" do
      assert_equal({ error: "project_id must be an integer" },
        list(project_id: "1", start_date: "2026-02-30"))
    end

    should "report a bad date before looking up the project" do
      assert_equal({ error: "start_date must be a valid date in YYYY-MM-DD format" },
        list(project_id: 999_999, start_date: "2026-02-30"))
    end

    %w[1 0].each do |setting|
      should "match TimeEntryQuery with display_subprojects_issues #{setting}" do
        log_time(spent_on: "2026-11-27", project: 1, hours: 0.25, created_on: "2026-11-27 08:00:00")
        log_time(spent_on: "2026-11-27", project: 1, user: 3)

        with_settings(display_subprojects_issues: setting) do
          query = TimeEntryQuery.new(name: "_", filters: {})
          query.project = Project.find(1)
          query.add_filter("spent_on", "><", [ "2026-11-23", "2026-11-29" ])
          query.add_filter("user_id", "=", [ "2" ])
          expected_ids = query.results_scope.map(&:id)
          assert_equal(setting == "1" ? 3 : 2, expected_ids.size)

          result = list(project_id: 1, start_date: "2026-11-23", end_date: "2026-11-29")

          assert_equal expected_ids, ids(result)
          assert_equal expected_ids.size, result[:total_count]
          assert_equal query.total_for(:hours).to_f.round(2), result[:total_hours]
        end
      end
    end
  end

  context "list_time_entries user filter" do
    setup do
      @own = log_time(spent_on: "2026-11-27", user: 2, hours: 1.0)
      @other = log_time(spent_on: "2026-11-26", user: 3, hours: 2.0)
    end

    [ {}, { project_id: 1 } ].each do |filter|
      context "with #{filter.inspect}" do
        should "list another user's entries under the role visibility all" do
          result = list(user_id: 3, **filter)

          assert_equal [ @other.id ], ids(result)
          assert_equal 1, result[:total_count]
          assert_equal 2.0, result[:total_hours]
        end

        should "list nothing of another user under the role visibility own" do
          Role.find(1).update!(time_entries_visibility: "own")
          User.current = User.find(2)

          assert_equal EMPTY_RESULT, list(user_id: 3, **filter)
        end

        should "list every user with all_users under the role visibility all" do
          result = list(all_users: true, **filter)

          assert_equal [ @own.id, @other.id ], ids(result)
          assert_equal([ 2, 3 ], result[:time_entries].map { |entry| entry[:user][:id] })
          assert_equal 3.0, result[:total_hours]
        end

        should "list only own entries with all_users under the role visibility own" do
          Role.find(1).update!(time_entries_visibility: "own")
          User.current = User.find(2)

          result = list(all_users: true, **filter)

          assert_equal [ @own.id ], ids(result)
          assert_equal 1.0, result[:total_hours]
        end
      end
    end

    should "accept the requester's own user_id" do
      assert_equal [ @own.id ], ids(list(user_id: 2))
    end

    should "allow all_users false together with a user_id" do
      assert_equal [ @other.id ], ids(list(user_id: 3, all_users: false))
    end

    should "list only own entries with all_users false" do
      assert_equal [ @own.id ], ids(list(all_users: false))
    end

    should "report a missing user as not found" do
      assert_equal({ error: "User not found. id = 999999" }, list(user_id: 999_999))
    end

    should "report a group as not found" do
      assert Group.exists?(id: 10)

      assert_equal({ error: "User not found. id = 10" }, list(user_id: 10))
    end

    should "report a locked user as not found for a non-administrator" do
      assert User.find(5).locked?
      log_time(user: 5)

      assert_equal({ error: "User not found. id = 5" }, list(user_id: 5))
    end

    should "report an invisible user as not found" do
      [ Role.find(1), Role.find(2), Role.non_member ].each do |role|
        role.update!(users_visibility: "members_of_visible_projects")
      end
      User.current = User.find(2)
      assert_not User.visible.exists?(id: 4)
      log_time(user: 4)

      assert_equal({ error: "User not found. id = 4" }, list(user_id: 4))
    end

    should "keep the entries of a locked user with all_users" do
      locked = log_time(spent_on: "2026-11-25", user: 5)

      assert_equal [ @own.id, @other.id, locked.id ], ids(list(all_users: true))
    end

    [ "3", 1.5 ].each do |value|
      should "reject #{value.inspect} as user_id" do
        assert_equal({ error: "user_id must be an integer" }, list(user_id: value))
      end
    end

    [ "true", "no", 1 ].each do |value|
      should "reject #{value.inspect} as all_users" do
        assert_equal({ error: "all_users must be true or false" }, list(all_users: value))
      end
    end

    should "reject user_id together with all_users" do
      assert_equal({ error: "user_id and all_users cannot be used together" },
        list(user_id: 3, all_users: true))
    end

    should "report the errors in the order of the contract table" do
      disable_module(2, "ai_helper")
      arguments = { project_id: "1", user_id: "3", all_users: "yes", start_date: "x", end_date: "y" }
      expect_error = lambda do |message, **fix|
        arguments.merge!(fix)
        assert_equal({ error: message }, list(**arguments))
      end

      expect_error.call("project_id must be an integer")
      expect_error.call("user_id must be an integer", project_id: 999_999)
      expect_error.call("all_users must be true or false", user_id: 999_999)
      expect_error.call("start_date must be a valid date in YYYY-MM-DD format", all_users: true)
      expect_error.call("end_date must be a valid date in YYYY-MM-DD format", start_date: "2026-11-30")
      expect_error.call("start_date must not be after end_date", end_date: "2026-11-29")
      expect_error.call("user_id and all_users cannot be used together", end_date: "2026-11-30")
      expect_error.call("Project not found. id = 999999", all_users: false)
      expect_error.call("Project is not accessible: id = 2", project_id: 2)
      Role.find(1).remove_permission!(:view_time_entries)
      User.current = User.find(2)
      expect_error.call("Permission denied: view_time_entries on project 1", project_id: 1)
      Role.find(1).add_permission!(:view_time_entries)
      User.current = User.find(2)
      expect_error.call("User not found. id = 999999")
    end

    should "match TimeEntryQuery with all_users" do
      log_time(spent_on: "2026-11-23", user: 3, project: 2, hours: 0.25)
      log_time(spent_on: "2026-11-25", user: 5, project: 5, hours: 0.75)
      log_time(spent_on: "2026-11-30", user: 3)

      query = TimeEntryQuery.new(name: "_", filters: {})
      query.add_filter("spent_on", "><", [ "2026-11-23", "2026-11-29" ])
      expected_ids = query.results_scope.map(&:id)
      assert_equal 4, expected_ids.size

      result = list(all_users: true, start_date: "2026-11-23", end_date: "2026-11-29")

      assert_equal expected_ids, ids(result)
      assert_equal expected_ids.size, result[:total_count]
      assert_equal query.total_for(:hours).to_f.round(2), result[:total_hours]
    end
  end

  context "list_time_entries serialized data" do
    should "show only the number of a private issue and no description" do
      Role.find(1).update!(issues_visibility: "default")
      Issue.find(1).update_columns(is_private: true, author_id: 3, assigned_to_id: nil,
        subject: "SECRET-SUBJECT", description: "SECRET-ISSUE-DESCRIPTION")
      Project.find(1).update_columns(description: "SECRET-PROJECT-DESCRIPTION")
      User.current = User.find(2)
      entry = log_time(issue: Issue.find(1))

      result = list

      assert_equal [ entry.id ], ids(result)
      assert_equal({ id: 1 }, result[:time_entries].first[:issue])
      payload = JSON.generate(result)
      assert_not_includes payload, "SECRET-"
    end

    should "serialize only identifiers and names of linked records" do
      log_time(issue: Issue.find(1))

      entry = list[:time_entries].first

      assert_equal %i[id spent_on hours user project issue activity comments text_damaged], entry.keys
      assert_equal %i[id name], entry[:user].keys
      assert_equal %i[id name], entry[:project].keys
      assert_equal %i[id subject], entry[:issue].keys
      assert_equal %i[id name], entry[:activity].keys
    end

    should "not save or modify any record" do
      log_time(issue: Issue.find(1))
      log_time(project: 2)
      before = TimeEntry.order(:id).pluck(:id, :updated_on, :comments)

      assert_equal 2, list[:total_count]

      assert_equal before, TimeEntry.order(:id).pluck(:id, :updated_on, :comments)
    end

    should "use the same number of queries for one and for five entries" do
      issues = Issue.where(project_id: 1, is_private: false).order(:id).limit(5).to_a
      assert_equal 5, issues.size
      # Every issue needs an assignee: a preload without any key runs no query.
      issues.each_with_index do |issue, index|
        issue.update_columns(author_id: [ 2, 3 ][index % 2], assigned_to_id: [ 3, 2 ][index % 2])
      end
      activities = [ 9, 10, 11, 9, 10 ].map { |activity_id| TimeEntryActivity.find(activity_id) }
      log_time(issue: issues[0], activity: activities[0])
      list # warm up settings and other process-wide caches

      User.current = User.find(2)
      single = count_queries { assert_equal 1, list[:time_entries].size }
      (1..4).each { |index| log_time(issue: issues[index], activity: activities[index]) }
      User.current = User.find(2)
      five = count_queries { assert_equal 5, list[:time_entries].size }

      assert_operator single, :>, 0
      assert_equal single, five
    end
  end

  context "list_time_entries parity with the Spent time page" do
    should "match IDs, order, count and total of TimeEntryQuery" do
      log_time(spent_on: "2026-11-22")
      log_time(spent_on: "2026-11-23", project: 2, hours: 0.25)
      log_time(spent_on: "2026-11-25", created_on: "2026-11-25 08:00:00", hours: 1.5)
      log_time(spent_on: "2026-11-25", created_on: "2026-11-25 09:00:00", project: 5)
      log_time(spent_on: "2026-11-29", hours: 0.75)
      log_time(spent_on: "2026-11-25", user: 3)

      query = TimeEntryQuery.new(name: "_", filters: {})
      query.add_filter("spent_on", "><", [ "2026-11-23", "2026-11-29" ])
      query.add_filter("user_id", "=", [ "2" ])
      expected_ids = query.results_scope.map(&:id)
      assert_equal 4, expected_ids.size

      result = list(start_date: "2026-11-23", end_date: "2026-11-29")

      assert_equal expected_ids, ids(result)
      assert_equal expected_ids.size, result[:total_count]
      assert_equal query.total_for(:hours).to_f.round(2), result[:total_hours]
    end
  end

  context "list_time_entries exposure" do
    should "keep the generated tool name within 64 characters" do
      name = tool_class.new.name

      assert name.end_with?("--list_time_entries"), name
      assert_operator name.length, :<=, 64
    end

    should "send the contract description to the model" do
      assert_equal "List individual time entries (timesheet), for questions such as \"what time did I log last week\". Dates filter on the work date (spent_on), not on when the entry was recorded; start_date and end_date are inclusive. Without project_id, one call covers all projects whose data AI Helper may access. Without user_id and all_users, only the current user's entries are returned. Closed projects that AI Helper may not access are missing from the list and the totals. At most 100 entries are returned, newest work date first; total_count and total_hours cover all matching entries, and truncated tells whether the list is partial. text_damaged marks an entry whose stored text had invalid characters, shown as U+FFFD.",
        tool_class.description
    end

    should "declare exactly the five optional contract parameters through MCP" do
      tool = RedmineAiHelper::Mcp::Server.build.tools.fetch("list_time_entries")
      schema = JSON.parse(JSON.generate(tool.input_schema_value.to_h))

      types = schema.fetch("properties").transform_values { |property| property["type"] }
      assert_equal({ "start_date" => "string", "end_date" => "string", "project_id" => "integer",
        "user_id" => "integer", "all_users" => "boolean" }, types)
      assert_empty schema.fetch("required", [])
    end

    should "be offered by the MCP server" do
      assert RedmineAiHelper::Mcp::Server.build.tools.key?("list_time_entries")
    end

    should "be offered by the MCP server in read-only mode" do
      AiHelperSetting.find_or_create.update!(read_only_mode: true)

      assert RedmineAiHelper::Mcp::Server.build.tools.key?("list_time_entries")
    end

    should "return the contract payload through MCP" do
      entry = log_time(spent_on: "2026-11-30", hours: 8.0, issue: Issue.find(3), comments: "Review")

      response = with_settings(user_format: :firstname_lastname) do
        call_mcp(start_date: "2026-11-30", end_date: "2026-11-30")
      end

      assert_equal false, response[:isError], response[:content].inspect
      expected = {
        "time_entries" => [
          {
            "id" => entry.id,
            "spent_on" => "2026-11-30",
            "hours" => 8.0,
            "user" => { "id" => 2, "name" => "John Smith" },
            "project" => { "id" => 1, "name" => "eCookbook" },
            "issue" => { "id" => 3, "subject" => Issue.find(3).subject },
            "activity" => { "id" => 9, "name" => "Design" },
            "comments" => "Review",
            "text_damaged" => false
          }
        ],
        "total_count" => 1,
        "total_hours" => 8.0,
        "truncated" => false
      }
      assert_equal expected, JSON.parse(response[:content].first[:text])
    end

    should "report a bad date as an MCP error" do
      response = call_mcp(start_date: "2026-02-30")

      assert_equal true, response[:isError]
      assert_equal "start_date must be a valid date in YYYY-MM-DD format", response[:content].first[:text]
    end

    should "return a stored damaged comment through MCP without changing it" do
      connection = ActiveRecord::Base.connection
      skip "only SQLite stores invalid bytes" unless connection.adapter_name.match?(/sqlite/i)

      damaged = log_time(spent_on: "2026-11-30")
      clean = log_time(spent_on: "2026-11-29")
      connection.execute("UPDATE time_entries SET comments = CAST(X'636974E0' AS TEXT) WHERE id = #{damaged.id.to_i}")
      assert_not TimeEntry.find(damaged.id).comments.valid_encoding?, "the stored comment must be damaged"

      response = call_mcp(start_date: "2026-11-29", end_date: "2026-11-30")

      assert_equal false, response[:isError], response[:content].inspect
      entries = JSON.parse(response[:content].first[:text])["time_entries"]
      assert_equal([ damaged.id, clean.id ], entries.map { |entry| entry["id"] })
      assert_equal([ "cit\uFFFD", "Work" ], entries.map { |entry| entry["comments"] })
      assert_equal([ true, false ], entries.map { |entry| entry["text_damaged"] })
      assert_equal "636974E0",
        connection.select_value("SELECT hex(comments) FROM time_entries WHERE id = #{damaged.id.to_i}")
    end
  end
end
