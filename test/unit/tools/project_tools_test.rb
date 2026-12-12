require File.expand_path("../../../test_helper", __FILE__)

class ProjectToolsTest < ActiveSupport::TestCase
  fixtures :projects, :projects_trackers, :trackers, :users, :repositories, :changesets, :changes, :issues, :issue_statuses, :enumerations, :issue_categories, :trackers, :roles, :members, :member_roles, :enabled_modules, :custom_fields, :time_entries

  def setup
    @provider = RedmineAiHelper::Tools::ProjectTools.new
    enabled_module = EnabledModule.new
    enabled_module.project_id = 1
    enabled_module.name = "ai_helper"
    enabled_module.save!
    User.current = User.find(1)
  end

  # Counts the number of (non-cached, non-schema) SQL queries executed inside the block.
  # Used to assert that query count stays constant regardless of result size (no N+1).
  def count_queries(&block)
    count = 0
    counter = proc { |*, payload| count += 1 unless payload[:cached] || payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end

  def test_list_projects
    enabled_module = EnabledModule.new
    enabled_module.project_id = 2
    enabled_module.name = "ai_helper"
    enabled_module.save!

    response = @provider.list_projects()

    assert_equal 2, response.size
    project1 = Project.find(1)
    project2 = Project.find(2)
    # The tool does not order the projects, so match them by id.
    [ project1, project2 ].zip(response.sort_by { |value| value[:id] }).each do |project, value|
      assert_equal project.id, value[:id]
      assert_equal project.name, value[:name]
    end
  end

  def test_read_project_by_id
    project = Project.find(1)

    response = @provider.read_project(project_id: project.id)

    assert_equal project.id, response[:id]
    assert_equal project.name, response[:name]
  end

  def test_read_project_by_name
    project = Project.find(1)

    response = @provider.read_project(project_name: project.name)

    assert_equal project.id, response[:id]
    assert_equal project.name, response[:name]
  end

  def test_read_project_by_identifier
    project = Project.find(1)

    response = @provider.read_project(project_identifier: project.identifier)

    assert_equal project.id, response[:id]
    assert_equal project.name, response[:name]
  end

  def test_read_project_not_found
    assert_raises(RuntimeError, "Project not found") do
      @provider.read_project(project_id: 999)
    end
  end

  def test_read_project_no_args
    assert_raises(RuntimeError, "No id or name or Identifier specified.") do
      @provider.read_project
    end
  end

  def test_project_members
    project = Project.find(1)
    # R-018: the list is now built from project.memberships, so groups and locked
    # users appear as well; project.members (active users only) is smaller.
    members = project.memberships

    response = @provider.project_members(project_ids: [ project.id ])

    # The association has no ORDER BY, so the database may return rows in any order.
    assert_equal members.map(&:user_id).sort, response[:projects][0][:members].map { |m| m[:user_id] }.sort
  end

  def test_project_enabled_modules
    project = Project.find(1)
    enabled_modules = project.enabled_modules

    response = @provider.project_enabled_modules(project_id: project.id)

    # The association has no ORDER BY, so the database may return rows in any order.
    assert_equal enabled_modules.map(&:name).sort, response[:enabled_modules].map { |m| m[:name] }.sort
  end

  def test_list_project_activities
    assert_nothing_raised do
      project = Project.find(1)
      @provider.list_project_activities(project_id: project.id)

      author = User.find(1)
      @provider.list_project_activities(project_id: project.id, author_id: author.id)
    end
  end

  def test_project_members_with_multiple_projects
    project1 = Project.find(1)
    project2 = Project.find(2)

    # Enable AI helper for project2
    enabled_module = EnabledModule.new
    enabled_module.project_id = project2.id
    enabled_module.name = "ai_helper"
    enabled_module.save!

    response = @provider.project_members(project_ids: [ project1.id, project2.id ])

    assert_equal 2, response[:projects].size
    assert(response[:projects].all? { |p| p.key?(:members) })
  end

  def test_project_members_reads_all_projects_scope_setting_once
    AiHelperSetting.expects(:all_projects_scope?).at_most_once.returns(true)

    response = @provider.project_members(project_ids: [ 1, 2 ])

    assert_equal 2, response[:projects].size
  end

  def test_project_members_with_invalid_project_id
    response = @provider.project_members(project_ids: [ 999 ])

    assert_equal "error", response.status
  end

  def test_project_enabled_modules_with_invalid_project_id
    assert_raises(ActiveRecord::RecordNotFound) do
      @provider.project_enabled_modules(project_id: 999)
    end
  end

  def test_list_project_activities_with_date_range
    project = Project.find(1)

    response = @provider.list_project_activities(project_id: project.id)

    assert_equal "success", response.status
    assert response.value.key?(:activities)
  end

  def test_list_project_activities_with_invalid_project_id
    response = @provider.list_project_activities(project_id: 999)

    assert_equal "error", response.status
    assert_match(/not found/i, response.error)
  end

  def test_list_project_activities_with_invalid_author_id
    project = Project.find(1)

    assert_raises(ActiveRecord::RecordNotFound) do
      @provider.list_project_activities(project_id: project.id, author_id: 999)
    end
  end

  def test_list_project_activities_without_project_id_spans_multiple_projects
    project1 = Project.find(1)
    project2 = Project.find(2)
    EnabledModule.create!(project_id: project2.id, name: "ai_helper")

    issue1 = Issue.create!(
      project: project1, tracker: Tracker.find(1), subject: "Cross Project Activity 1",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )
    issue2 = Issue.create!(
      project: project2, tracker: Tracker.find(1), subject: "Cross Project Activity 2",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    titles = response.value[:activities].map { |a| a[:event_title] }
    assert(titles.any? { |t| t.include?("Cross Project Activity 1") })
    assert(titles.any? { |t| t.include?("Cross Project Activity 2") })

    datetimes = response.value[:activities].map { |a| a[:event_datetime] }
    assert_equal datetimes, datetimes.sort.reverse
  ensure
    issue1&.destroy
    issue2&.destroy
  end

  def test_list_project_activities_without_project_id_applies_limit_after_project_filter
    project1 = Project.find(1)
    excluded_project = Project.find(3) # ai_helper module not enabled
    tracker = Tracker.find(1)
    excluded_project.trackers << tracker unless excluded_project.trackers.include?(tracker)

    accessible_issue_a = Issue.create!(
      project: project1, tracker: tracker, subject: "Limit Order Accessible A",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )
    accessible_issue_b = Issue.create!(
      project: project1, tracker: tracker, subject: "Limit Order Accessible B",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )
    # Created after the accessible issues, so they would sort ahead of them by
    # event_datetime if the project filter were (incorrectly) applied after the limit
    # instead of before it.
    excluded_issue_a = Issue.create!(
      project: excluded_project, tracker: tracker, subject: "Limit Order Excluded A",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )
    excluded_issue_b = Issue.create!(
      project: excluded_project, tracker: tracker, subject: "Limit Order Excluded B",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: nil, limit: 2)

    assert_equal "success", response.status
    titles = response.value[:activities].map { |a| a[:event_title] }
    assert_equal 2, titles.size
    assert(titles.any? { |t| t.include?("Limit Order Accessible A") })
    assert(titles.any? { |t| t.include?("Limit Order Accessible B") })
  ensure
    accessible_issue_a&.destroy
    accessible_issue_b&.destroy
    excluded_issue_a&.destroy
    excluded_issue_b&.destroy
  end

  def test_list_project_activities_without_project_id_respects_author_id_filter
    project1 = Project.find(1)
    project2 = Project.find(2)
    EnabledModule.create!(project_id: project2.id, name: "ai_helper")
    author = User.find(2)
    other_author = User.find(1)

    matching_issue = Issue.create!(
      project: project2, tracker: Tracker.find(1), subject: "Cross Project Author Match",
      author: author, status: IssueStatus.first, priority: IssuePriority.first
    )
    other_issue = Issue.create!(
      project: project1, tracker: Tracker.find(1), subject: "Cross Project Author Mismatch",
      author: other_author, status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: nil, author_id: author.id)

    assert_equal "success", response.status
    titles = response.value[:activities].map { |a| a[:event_title] }
    assert(titles.any? { |t| t.include?("Cross Project Author Match") })
    assert_not(titles.any? { |t| t.include?("Cross Project Author Mismatch") })
  ensure
    matching_issue&.destroy
    other_issue&.destroy
  end

  def test_list_project_activities_without_project_id_excludes_projects_without_permission
    previous_user = User.current
    User.current = User.find(2) # jsmith, a member of project 1 but not of the private_project created below
    Role.find(1).add_permission!(:view_ai_helper)

    private_project = Project.create!(
      name: "Private No Access #{Time.now.to_i}#{rand(10000)}",
      identifier: "private-no-access-#{Time.now.to_i}#{rand(10000)}",
      is_public: false
    )
    tracker = Tracker.find(1)
    private_project.trackers << tracker unless private_project.trackers.include?(tracker)
    EnabledModule.create!(project_id: private_project.id, name: "ai_helper")
    hidden_issue = Issue.create!(
      project: private_project, tracker: tracker, subject: "Hidden No Permission Activity",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    titles = response.value[:activities].map { |a| a[:event_title] }
    assert_not(titles.any? { |t| t.include?("Hidden No Permission Activity") })
  ensure
    User.current = previous_user
    hidden_issue&.destroy
    private_project&.destroy
  end

  def test_list_project_activities_without_project_id_excludes_ai_helper_disabled_project
    project_without_ai_helper = Project.find(3) # eCookbook Subproject 1: ai_helper module not enabled
    tracker = Tracker.find(1)
    project_without_ai_helper.trackers << tracker unless project_without_ai_helper.trackers.include?(tracker)
    issue = Issue.create!(
      project: project_without_ai_helper, tracker: tracker, subject: "No AI Helper Module Activity",
      author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    titles = response.value[:activities].map { |a| a[:event_title] }
    assert_not(titles.any? { |t| t.include?("No AI Helper Module Activity") })
  ensure
    issue&.destroy
  end

  def test_list_project_activities_without_project_id_and_no_accessible_projects_returns_empty
    EnabledModule.where(project_id: 1, name: "ai_helper").destroy_all

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    assert_equal [], response.value[:activities]
  end

  def test_list_project_activities_includes_user_id
    project = Project.find(1)
    issue = Issue.create!(
      project: project, tracker: Tracker.find(1), subject: "User Id Field Activity",
      author: User.find(2), status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: project.id)

    assert_equal "success", response.status
    activity = response.value[:activities].find { |a| a[:event_title].to_s.include?("User Id Field Activity") }

    assert_not_nil activity
    assert_equal issue.author.id, activity[:user_id]
  ensure
    issue&.destroy
  end

  def test_list_project_activities_with_author_id_matches_user_id
    project = Project.find(1)
    author = User.find(2)
    issue = Issue.create!(
      project: project, tracker: Tracker.find(1), subject: "Author Filter Activity",
      author: author, status: IssueStatus.first, priority: IssuePriority.first
    )

    response = @provider.list_project_activities(project_id: project.id, author_id: author.id)

    assert_equal "success", response.status
    activities = response.value[:activities]

    assert(activities.any?)
    assert(activities.all? { |a| a[:user_id] == author.id })
  ensure
    issue&.destroy
  end

  def test_list_project_activities_user_id_is_nil_when_author_unknown
    project = Project.find(1)
    document = Document.create!(project: project, title: "Doc Without Attachment Activity", category: DocumentCategory.first)

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    activity = response.value[:activities].find { |a| a[:event_title].to_s.include?("Doc Without Attachment Activity") }

    assert_not_nil activity
    assert_nil activity[:user_id]
  ensure
    document&.destroy
  end

  def test_list_project_activities_user_id_is_nil_for_changeset_with_unmapped_committer
    repository = Repository.find(10) # belongs to project 1
    changeset = Changeset.create!(
      repository: repository,
      revision: "unmapped-committer-#{Time.now.to_i}#{rand(10000)}",
      committer: "Unmapped Committer <unmapped@example.com>",
      committed_on: Time.current,
      commit_date: Time.zone.today,
      comments: "Changeset Without Mapped User Activity",
      user: nil
    )

    response = @provider.list_project_activities(project_id: nil)

    assert_equal "success", response.status
    activity = response.value[:activities].find { |a| a[:event_title].to_s.include?("Changeset Without Mapped User Activity") }

    assert_not_nil activity
    assert_nil activity[:user_id]
  ensure
    changeset&.destroy
  end

  def test_list_project_activities_description_mentions_optional_project_id_and_user_id
    schema = list_project_activities_schema

    assert_match(/omit/i, schema[:function][:description])
    assert_match(/user_id/i, schema[:function][:description])
    assert_match(/omit/i, schema[:function][:parameters][:properties][:project_id][:description])
  end

  def test_list_project_activities_description_states_event_url_is_a_relative_path
    schema = list_project_activities_schema

    assert_includes schema[:function][:description], "on this Redmine host, including any sub-URI prefix"
    assert_not_includes schema[:function][:description], "relative to the Redmine root"
  end

  def test_list_project_activities_limit_description_states_the_actual_default
    schema = list_project_activities_schema
    limit_description = schema[:function][:parameters][:properties][:limit][:description]

    assert_match(/100/, limit_description)
    assert_no_match(/all activities/i, limit_description)
  end

  def test_accessible_projects_excludes_inaccessible_projects
    accessible_ids = @provider.accessible_projects.map(&:id)

    assert_includes accessible_ids, 1 # ai_helper enabled and visible
    assert_not_includes accessible_ids, 3 # ai_helper module not enabled
  end

  context "list_projects with all_projects_scope" do
    setup do
      EnabledModule.where(project_id: 3, name: "ai_helper").destroy_all
    end

    should "exclude module-disabled projects when all_projects_scope is OFF" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(false)

      ids = @provider.list_projects.map { |p| p[:id] }
      assert_not_includes ids, 3
    end

    should "include module-disabled but visible projects when all_projects_scope is ON" do
      AiHelperSetting.stubs(:all_projects_scope?).returns(true)

      ids = @provider.list_projects.map { |p| p[:id] }
      assert_includes ids, 3
    end
  end

  def test_event_project_id_prefers_the_foreign_key_over_the_association
    project = Project.find(1)
    issue = Issue.create!(
      project: project, tracker: Tracker.find(1), subject: "Event Project Id Activity",
      author: User.find(2), status: IssueStatus.first, priority: IssuePriority.first
    )

    assert_equal project.id, @provider.event_project_id(issue)
  ensure
    issue&.destroy
  end

  def test_event_project_id_falls_back_to_the_association
    event = Struct.new(:project).new(Project.find(1))

    assert_equal 1, @provider.event_project_id(event)
  end

  def test_event_project_id_is_nil_without_a_project
    event = Struct.new(:project).new(nil)

    assert_nil @provider.event_project_id(event)
  end

  def test_list_projects_includes_required_fields
    response = @provider.list_projects()

    response.each do |project_data|
      assert project_data.key?(:id)
      assert project_data.key?(:name)
    end
  end

  def test_read_project_includes_detailed_information
    project = Project.find(1)

    response = @provider.read_project(project_id: project.id)

    assert_equal project.id, response[:id]
    assert_equal project.name, response[:name]
  end

  def test_project_members_includes_member_details
    project = Project.find(1)

    response = @provider.project_members(project_ids: [ project.id ])
    project_data = response[:projects].first

    assert project_data.key?(:members)
    assert_kind_of Array, project_data[:members]
  end

  def test_read_project_without_permission
    project = Project.find(1)
    User.current = User.find(6) # User without permission

    assert_raises(RuntimeError, "You don't have permission to view this project") do
      @provider.read_project(project_id: project.id)
    end
  end

  def test_read_project_with_subprojects
    project = Project.find(1)

    response = @provider.read_project(project_id: project.id)

    assert response.key?(:subprojects)
    assert_kind_of Array, response[:subprojects]
  end

  def test_read_project_includes_custom_fields
    project = Project.find(1)
    custom_field = ProjectCustomField.create!(name: "Contract Type", field_format: "string", is_for_all: true)
    project.custom_field_values = { custom_field.id => "Enterprise" }
    project.save!

    response = @provider.read_project(project_id: project.id)

    assert response.key?(:custom_fields)
    field_data = response[:custom_fields].find { |f| f[:id] == custom_field.id }
    assert_equal custom_field.name, field_data[:name]
    assert_equal "Enterprise", field_data[:value]

    custom_field.destroy
  end

  def test_project_members_permission_check
    project = Project.find(1)
    User.current = User.find(6) # User without permission

    response = @provider.project_members(project_ids: [ project.id ])
    # When user has no permission, accessible projects are filtered out, resulting in empty list
    assert_equal [], response[:projects]
  end

  def test_project_enabled_modules_permission_check
    project = Project.find(1)
    User.current = User.find(6) # User without permission

    result = @provider.project_enabled_modules(project_id: project.id)

    assert_kind_of RedmineAiHelper::ToolResponse, result
    assert_equal "error", result.status
    assert_equal "You don't have permission to view this project", result.error
  end

  def test_list_project_activities_permission_check
    project = Project.find(1)
    User.current = User.find(6) # User without permission

    result = @provider.list_project_activities(project_id: project.id)

    assert_kind_of RedmineAiHelper::ToolResponse, result
    assert_equal "error", result.status
    assert_equal "You don't have permission to view this project", result.error
  end

  context "list_project_activities project and hours fields" do
    setup do
      @project = Project.find(1)
      @user = User.find(1)
    end

    should "include project with id and name in every activity" do
      Issue.create!(
        project: @project, tracker: Tracker.find(1), subject: "Project Field Test",
        author: @user, status: IssueStatus.first, priority: IssuePriority.first
      )

      response = @provider.list_project_activities(project_id: @project.id)
      activities = response.value[:activities]

      assert(activities.all? { |a| a.key?(:project) && a[:project]&.key?(:id) && a[:project].key?(:name) },
             "Every activity must include a project hash with id and name")
    ensure
      Issue.where(subject: "Project Field Test")&.destroy_all
    end

    should "include hours for time_entries activities and nil for others" do
      time_entry = TimeEntry.create!(
        project: @project, user: @user, activity: TimeEntryActivity.first,
        hours: 3.5, spent_on: Date.current, comments: "Hours Field Test"
      )

      response = @provider.list_project_activities(project_id: @project.id, event_types: [ "time_entries" ])
      te_activities = response.value[:activities]

      assert(te_activities.any?, "Expected at least one time_entry activity")
      assert(te_activities.all? { |a| a[:hours].is_a?(Numeric) && a[:hours] > 0 },
             "time_entries activities must have a positive numeric hours value")

      Issue.create!(
        project: @project, tracker: Tracker.find(1), subject: "Non Time Entry Hours Test",
        author: @user, status: IssueStatus.first, priority: IssuePriority.first
      )
      issue_response = @provider.list_project_activities(project_id: @project.id, event_types: [ "issues" ])
      non_te = issue_response.value[:activities]

      assert(non_te.all? { |a| a[:hours].nil? },
             "Non-time_entries activities must have nil hours")
    ensure
      time_entry&.destroy
      Issue.where(subject: "Non Time Entry Hours Test")&.destroy_all
    end

    should "not scale query count with the number of distinct projects in results (protects ADR-033 batch load)" do
      project2 = Project.find(2)
      EnabledModule.find_or_create_by!(project_id: project2.id, name: "ai_helper")
      role = Role.find(2)
      role.add_permission!(:view_ai_helper) unless role.allowed_to?(:view_ai_helper)

      issue_a = Issue.create!(project: @project, tracker: Tracker.find(1), subject: "Batch Query Test A",
        author: @user, status: IssueStatus.first, priority: IssuePriority.first)

      count_with_one_project = count_queries { @provider.list_project_activities(event_types: [ "issues" ]) }

      issue_b = Issue.create!(project: project2, tracker: Tracker.find(1), subject: "Batch Query Test B",
        author: @user, status: IssueStatus.first, priority: IssuePriority.first)

      count_with_two_projects = count_queries { @provider.list_project_activities(event_types: [ "issues" ]) }

      assert_equal count_with_one_project, count_with_two_projects,
        "Adding an activity from a second distinct project must not add extra queries; got #{count_with_one_project} -> #{count_with_two_projects}"
    ensure
      issue_a&.destroy
      issue_b&.destroy
    end
  end

  context "list_project_activities event_types filter" do
    setup do
      @project = Project.find(1)
      @user = User.find(1)
    end

    should "return only activities of the specified single event type" do
      response = @provider.list_project_activities(project_id: @project.id, event_types: [ "issues" ])

      assert_equal "success", response.status
      activities = response.value[:activities]
      assert(activities.all? { |a| a[:event_type].start_with?("issue") },
             "Expected all activities to start with 'issue', got: #{activities.map { |a| a[:event_type] }.uniq.inspect}")
    end

    should "return activities matching any of the specified event types (OR condition)" do
      response = @provider.list_project_activities(project_id: @project.id, event_types: [ "issues", "news" ])

      assert_equal "success", response.status
      activities = response.value[:activities]
      assert(activities.all? { |a| a[:event_type].start_with?("issue") || a[:event_type] == "news" },
             "Expected only issues or news, got: #{activities.map { |a| a[:event_type] }.uniq.inspect}")
    end

    should "return an error when event_types contains an unknown value" do
      response = @provider.list_project_activities(project_id: @project.id, event_types: [ "nonexistent_type" ])

      assert_equal "error", response.status
      assert_match(/nonexistent_type/, response.error)
    end

    should "return an error naming only the unknown values when event_types mixes valid and invalid values" do
      response = @provider.list_project_activities(project_id: @project.id, event_types: [ "issues", "nonexistent_type" ])

      assert_equal "error", response.status
      assert_match(/Unknown event_types: nonexistent_type\./, response.error)
    end

    should "return all activity types when event_types is omitted (non-regression)" do
      Issue.create!(
        project: @project, tracker: Tracker.find(1), subject: "Event Types Omitted Test",
        author: @user, status: IssueStatus.first, priority: IssuePriority.first
      )

      response = @provider.list_project_activities(project_id: @project.id)

      assert_equal "success", response.status
      activities = response.value[:activities]
      assert(activities.any?, "Expected at least one activity when event_types is omitted")
    ensure
      Issue.where(subject: "Event Types Omitted Test")&.destroy_all
    end
  end

  def test_get_metrics
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)

    assert metrics.key?(:project_info)
    assert metrics.key?(:period)
    assert metrics.key?(:issue_statistics)
    assert metrics.key?(:timing_metrics)
    assert metrics.key?(:workload_metrics)
    assert metrics.key?(:quality_metrics)
    assert metrics.key?(:progress_metrics)
    assert metrics.key?(:member_metrics)

    # Test project_info structure
    project_info = metrics[:project_info]

    assert_equal project.id, project_info[:id]
    assert_equal project.name, project_info[:name]
    assert_equal project.identifier, project_info[:identifier]

    # Test issue_statistics structure
    issue_stats = metrics[:issue_statistics]

    assert issue_stats.key?(:total_issues)
    assert issue_stats.key?(:open_issues)
    assert issue_stats.key?(:closed_issues)
    assert issue_stats.key?(:by_priority)
    assert issue_stats.key?(:by_tracker)
    assert issue_stats.key?(:by_status)
    assert issue_stats.key?(:by_assigned_to)
    assert issue_stats.key?(:by_author)
  end

  def test_get_metrics_with_version_filter
    project = Project.find(1)
    version = project.versions.first

    metrics = @provider.get_metrics(project_id: project.id, version_id: version.id)

    assert_equal version.id, metrics[:period][:version_id]
  end

  def test_get_metrics_with_date_range
    project = Project.find(1)
    start_date = "2025-01-01"
    end_date = "2025-12-31"

    metrics = @provider.get_metrics(
      project_id: project.id,
      start_date: start_date,
      end_date: end_date
    )

    assert_equal Date.parse(start_date), metrics[:period][:start_date]
    assert_equal Date.parse(end_date), metrics[:period][:end_date]
  end

  def test_get_metrics_includes_repository_metrics
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)

    assert metrics[:repository_metrics]
    assert metrics[:repository_metrics].key?(:repository_available)
  end

  # Runs the block as a non-admin member holding only the given permissions.
  def as_member(permissions)
    member, role = login_as_project_member(permissions, project: Project.find(1))
    yield member, role
  end

  def test_get_metrics_counts_only_issues_visible_to_the_user
    private_issue = Issue.create!(project: Project.find(1), tracker_id: 1, status_id: 1, priority_id: 4,
                                  subject: "VPRIV-METRICS hidden", author_id: 2, is_private: true)
    as_member([]) do |_member, _role|
      visible = Project.find(1).issues.visible(User.current)
      assert_not_includes visible.map(&:id), private_issue.id, "precondition"

      metrics = @provider.get_metrics(project_id: 1)

      assert_equal visible.count, metrics[:issue_statistics][:total_issues]
      assert_not_includes metrics.to_json, "VPRIV-METRICS"
    end
  end

  def test_get_metrics_with_a_date_range_counts_only_visible_issues
    private_issue = Issue.create!(project: Project.find(1), tracker_id: 1, status_id: 1, priority_id: 4,
                                  subject: "VPRIV-RANGE hidden", author_id: 2, is_private: true)
    Issue.create!(project: Project.find(1), tracker_id: 1, status_id: 1, priority_id: 4, subject: "VPRIV-RANGE shown", author_id: 2)
    as_member([]) do
      visible_in_range = Project.find(1).issues.visible(User.current).where(created_on: 1.day.ago..1.day.from_now)
      assert_not_includes visible_in_range.map(&:id), private_issue.id, "precondition"
      assert_operator visible_in_range.count, :>, 0, "the searched range must contain visible issues"

      metrics = @provider.get_metrics(project_id: 1, start_date: 1.day.ago.to_date.to_s, end_date: 1.day.from_now.to_date.to_s)

      assert_equal visible_in_range.count, metrics[:issue_statistics][:total_issues]
      assert_not_includes metrics.to_json, "VPRIV-RANGE"
    end
  end

  def test_get_metrics_with_a_version_counts_only_visible_issues
    version = Project.find(1).versions.first
    private_issue = Issue.create!(project: Project.find(1), tracker_id: 1, status_id: 1, priority_id: 4,
                                  subject: "VPRIV-VERSION hidden", author_id: 2, is_private: true)
    shown_issue = Issue.create!(project: Project.find(1), tracker_id: 1, status_id: 1, priority_id: 4,
                                subject: "VPRIV-VERSION shown", author_id: 2)
    # update_columns: the version may not be selectable through validation (for example a closed version)
    Issue.where(id: [ private_issue.id, shown_issue.id ]).update_all(fixed_version_id: version.id)
    as_member([]) do
      visible_in_version = Project.find(1).issues.visible(User.current).where(fixed_version_id: version.id)
      assert_not_includes visible_in_version.map(&:id), private_issue.id, "precondition"
      assert_operator visible_in_version.count, :>, 0

      metrics = @provider.get_metrics(project_id: 1, version_id: version.id)

      assert_equal visible_in_version.count, metrics[:issue_statistics][:total_issues]
    end
  end

  def test_get_metrics_does_not_compute_repository_metrics_without_view_changesets
    RedmineAiHelper::ProjectMetricsCalculator.any_instance.expects(:calculate_repository_metrics).never
    as_member([]) { @provider.get_metrics(project_id: 1) }
  end

  def test_get_metrics_with_every_permission_has_the_keys_of_an_administrator
    User.current = User.find(1)
    admin_keys = @provider.get_metrics(project_id: 1).keys
    as_member([ :view_time_entries, :view_changesets ]) do
      assert_equal admin_keys, @provider.get_metrics(project_id: 1).keys
    end
  end

  def test_get_metrics_omits_spent_time_figures_without_view_time_entries
    as_member([]) do
      metrics = @provider.get_metrics(project_id: 1)

      RedmineAiHelper::ProjectMetricsCalculator::SPENT_TIME_WORKLOAD_KEYS.each do |key|
        assert_not metrics[:workload_metrics].key?(key), "#{key} must be omitted"
      end
      assert metrics[:workload_metrics].key?(:total_estimated_hours)
      assert metrics[:workload_metrics].key?(:issues_with_estimates)
      assert_not metrics.key?(:estimation_accuracy_metrics)
    end
  end

  def test_get_metrics_keeps_spent_time_figures_with_view_time_entries
    as_member([ :view_time_entries ]) do
      metrics = @provider.get_metrics(project_id: 1)

      RedmineAiHelper::ProjectMetricsCalculator::SPENT_TIME_WORKLOAD_KEYS.each do |key|
        assert metrics[:workload_metrics].key?(key), "#{key} must be present"
      end
      assert metrics.key?(:estimation_accuracy_metrics)
    end
  end

  def test_get_metrics_omits_repository_metrics_without_view_changesets
    as_member([]) do
      assert_not @provider.get_metrics(project_id: 1).key?(:repository_metrics)
    end
  end

  def test_get_metrics_keeps_repository_metrics_with_view_changesets
    as_member([ :view_changesets ]) do
      assert @provider.get_metrics(project_id: 1).key?(:repository_metrics)
    end
  end

  def test_read_project_hides_a_role_restricted_custom_field
    field = ProjectCustomField.create!(name: "VPRIV restricted", field_format: "string", visible: false, role_ids: [ 1 ])
    Project.find(1).update!(custom_field_values: { field.id.to_s => "secret value" })
    as_member([]) do
      response = @provider.read_project(project_id: 1)
      assert_not_includes response[:custom_fields].map { |f| f[:id] }, field.id
    end
  end

  def test_read_project_shows_a_role_restricted_custom_field_to_that_role
    field = ProjectCustomField.create!(name: "VPRIV restricted", field_format: "string", visible: false, role_ids: [ 1 ])
    Project.find(1).update!(custom_field_values: { field.id.to_s => "secret value" })
    as_member([]) do |member, _role|
      Member.find_by(user_id: member.id, project_id: 1).member_roles.create!(role: Role.find(1))
      User.current = User.find(member.id)
      response = @provider.read_project(project_id: 1)
      assert_includes response[:custom_fields].map { |f| f[:id] }, field.id
    end
  end

  def test_get_metrics_invalid_project
    assert_raises(ActiveRecord::RecordNotFound) do
      @provider.get_metrics(project_id: 999)
    end
  end

  def test_get_metrics_without_permission
    project = Project.find(1)
    User.current = User.find(6) # User without permission

    assert_raises(RuntimeError, "You don't have permission to view this project") do
      @provider.get_metrics(project_id: project.id)
    end
  end

  def test_get_metrics_timing_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    timing_metrics = metrics[:timing_metrics]

    assert timing_metrics.key?(:average_resolution_time_days)
    assert timing_metrics.key?(:median_resolution_time_days)
    assert timing_metrics.key?(:min_resolution_time_days)
    assert timing_metrics.key?(:max_resolution_time_days)
    assert timing_metrics.key?(:overdue_issues_count)
    assert timing_metrics.key?(:issues_with_due_date)
    assert timing_metrics.key?(:resolution_time_distribution)
  end

  def test_get_metrics_workload_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    workload_metrics = metrics[:workload_metrics]

    assert workload_metrics.key?(:total_estimated_hours)
    assert workload_metrics.key?(:total_spent_hours)
    assert workload_metrics.key?(:estimation_accuracy)
    assert workload_metrics.key?(:issues_with_estimates)
    assert workload_metrics.key?(:issues_with_time_entries)
    assert workload_metrics.key?(:estimated_vs_actual_details)
    assert workload_metrics.key?(:average_estimation_variance)
  end

  def test_get_metrics_quality_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    quality_metrics = metrics[:quality_metrics]

    assert quality_metrics.key?(:by_tracker)
    assert quality_metrics.key?(:tracker_ratios)
    assert quality_metrics.key?(:reopened_issues_count)
    assert quality_metrics.key?(:reopened_ratio)
  end

  def test_get_metrics_progress_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    progress_metrics = metrics[:progress_metrics]

    assert progress_metrics.key?(:average_completion_percentage)
    assert progress_metrics.key?(:issues_with_progress)
    assert progress_metrics.key?(:completion_distribution)

    completion_dist = progress_metrics[:completion_distribution]

    assert completion_dist.key?(:not_started)
    assert completion_dist.key?(:in_progress)
    assert completion_dist.key?(:completed)
  end

  def test_progress_metrics_closed_issue_with_zero_done_ratio_not_counted_as_not_started
    project = Project.find(1)
    closed_status = IssueStatus.find_by!(is_closed: true)

    # Create a closed issue with done_ratio = 0
    closed_issue = Issue.new(
      project: project,
      tracker: project.trackers.first,
      author: User.find(1),
      subject: "Closed issue with zero progress",
      status: closed_status,
      done_ratio: 0
    )
    closed_issue.save!

    metrics = @provider.get_metrics(project_id: project.id)
    completion_dist = metrics[:progress_metrics][:completion_distribution]

    # The closed issue should not appear in not_started
    open_issues_with_zero_ratio = project.issues.reload.select { |i| !i.status.is_closed? && (i.done_ratio || 0) == 0 }

    assert_equal open_issues_with_zero_ratio.count, completion_dist[:not_started]
  end

  def test_progress_metrics_closed_issue_counted_as_completed
    project = Project.find(1)
    closed_status = IssueStatus.find_by!(is_closed: true)

    # Create a closed issue with done_ratio = 50 (not 100)
    closed_issue = Issue.new(
      project: project,
      tracker: project.trackers.first,
      author: User.find(1),
      subject: "Closed issue with partial progress",
      status: closed_status,
      done_ratio: 50
    )
    closed_issue.save!

    metrics = @provider.get_metrics(project_id: project.id)
    completion_dist = metrics[:progress_metrics][:completion_distribution]

    # The closed issue should appear in completed, not in_progress
    all_issues = project.issues.includes(:status).reload.to_a
    expected_completed = all_issues.select { |i| i.status.is_closed? || (i.done_ratio || 0) == 100 }.count

    assert_equal expected_completed, completion_dist[:completed]

    # in_progress should not include the closed issue
    expected_in_progress = all_issues.select { |i| !i.status.is_closed? && (r = (i.done_ratio || 0); r > 0 && r < 100) }.count

    assert_equal expected_in_progress, completion_dist[:in_progress]
  end

  def test_progress_metrics_average_completion_treats_closed_as_100
    project = Project.find(1)
    closed_status = IssueStatus.find_by!(is_closed: true)
    open_status = IssueStatus.find_by!(is_closed: false)

    # Remove existing issues to have a controlled set
    project.issues.destroy_all

    Issue.create!(
      project: project,
      tracker: project.trackers.first,
      author: User.find(1),
      subject: "Open issue 0%",
      status: open_status,
      done_ratio: 0
    )
    Issue.create!(
      project: project,
      tracker: project.trackers.first,
      author: User.find(1),
      subject: "Closed issue 0%",
      status: closed_status,
      done_ratio: 0
    )

    metrics = @provider.get_metrics(project_id: project.id)
    progress_metrics = metrics[:progress_metrics]

    # total_done_ratio = 0 (open) + 100 (closed) = 100, average = 100/2 = 50.0
    assert_in_delta(50.0, progress_metrics[:average_completion_percentage])
    # issues_with_progress: closed issue counts as having progress
    assert_equal 1, progress_metrics[:issues_with_progress]
  end

  def test_get_metrics_member_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    member_metrics = metrics[:member_metrics]

    assert member_metrics.key?(:members_workload)
    assert member_metrics.key?(:unassigned_issues)
    assert member_metrics.key?(:total_active_members)
    assert member_metrics.key?(:workload_balance)

    if member_metrics[:members_workload].any?
      workload = member_metrics[:members_workload].first

      assert workload.key?(:user_name)
      assert workload.key?(:user_id)
      assert workload.key?(:assigned_issues)
      assert workload.key?(:average_progress)
    end

    workload_balance = member_metrics[:workload_balance]
    if workload_balance.is_a?(Hash)
      assert workload_balance.key?(:average_issues_per_member)
      assert workload_balance.key?(:workload_variance)
      assert workload_balance.key?(:max_workload)
      assert workload_balance.key?(:min_workload)
    end
  end

  context "project_members extension (memberships)" do
    setup do
      @project5 = Project.find(5)
      EnabledModule.create!(project_id: @project5.id, name: "ai_helper") unless @project5.module_enabled?(:ai_helper)
      @previous_user = User.current
      User.current = User.find(1)
    end

    teardown do
      User.current = @previous_user
    end

    should "return groups with type group and nil login" do
      response = @provider.project_members(project_ids: [ @project5.id ])

      group_member = response[:projects][0][:members].find { |m| m[:user_id] == 10 }
      assert_not_nil group_member, "group A Team (user_id 10) must appear in the members list"
      assert_equal "group", group_member[:type]
      assert_nil group_member[:login]
      assert_equal "A Team", group_member[:user_name]
    end

    should "return locked users with status locked" do
      response = @provider.project_members(project_ids: [ 1 ])

      locked_member = response[:projects][0][:members].find { |m| m[:user_id] == 5 }
      assert_not_nil locked_member, "locked user 5 must appear in the members list"
      assert_equal "locked", locked_member[:status]
      assert_equal "user", locked_member[:type]
    end

    should "return the Member shape from contracts/member_tools.md" do
      response = @provider.project_members(project_ids: [ @project5.id ])

      member = response[:projects][0][:members].find { |m| m[:user_id] == 2 }
      membership = @project5.memberships.find_by(user_id: 2)
      assert_equal membership.id, member[:member_id]
      assert_equal "active", member[:status]
      assert_equal "user", member[:type]
      assert_kind_of TrueClass, member[:deletable]
      assert(member[:roles].all? { |r| r.key?(:inherited) })
      assert(member[:roles].all? { |r| r.key?(:inherited_from) })
      assert(member[:roles].all? { |r| r.key?(:editable) })
      # Existing keys keep their names and meanings
      assert_equal membership.user.login, member[:login]
      assert_equal membership.user.name, member[:user_name]
      assert_equal membership.roles.map(&:id).sort, member[:roles].map { |r| r[:id] }.sort
    end

    should "mark inherited roles with inherited, inherited_from and editable false" do
      # Member 7 (user 8 in project 5) holds both roles inherited from group A Team
      response = @provider.project_members(project_ids: [ @project5.id ])

      member = response[:projects][0][:members].find { |m| m[:user_id] == 8 }
      assert_not_nil member
      assert_not_empty member[:roles]
      assert member[:roles].all? { |r| r[:inherited] == true },
        "all roles of user 8 in project 5 are inherited, got: #{member[:roles].inspect}"
      assert_equal [ "A Team" ], member[:roles].map { |r| r[:inherited_from] }.uniq
      assert(member[:roles].all? { |r| r[:editable] == false })
    end

    should "mark direct roles as not inherited and editable by a manager" do
      response = @provider.project_members(project_ids: [ @project5.id ])

      member = response[:projects][0][:members].find { |m| m[:user_id] == 2 }
      roles = member[:roles].sort_by { |r| r[:id] }
      assert(roles.all? { |r| r[:inherited] == false })
      assert(roles.all? { |r| r[:inherited_from].nil? })
      assert(roles.all? { |r| r[:editable] == true })
    end

    should "mark members with inherited roles as not deletable" do
      response = @provider.project_members(project_ids: [ @project5.id ])

      member = response[:projects][0][:members].find { |m| m[:user_id] == 8 }
      assert_equal false, member[:deletable]
    end

    should "raise on an unknown principal status read back from the database" do
      principal = Principal.new
      principal.stubs(:status).returns(99)

      error = assert_raises(RuntimeError) { @provider.send(:principal_status, principal) }

      assert_equal "Unknown principal status: 99", error.message
    end

    should "keep the outer shape and only return accessible projects" do
      # Project 3 has no ai_helper module and the scope is off, so it must not appear
      response = @provider.project_members(project_ids: [ @project5.id, 3 ])

      assert_equal 1, response[:projects].size
      entry = response[:projects][0]
      assert_equal @project5.id, entry[:project_id]
      assert_equal @project5.name, entry[:project_name]
      assert entry.key?(:members)
    end
  end

  context "capable_project_props" do
    setup do
      @previous_user = User.current
      Role.find(1).add_permission!(:view_ai_helper)
      User.current = User.find(2) # jsmith: Manager in project 1, holds add_project globally
    end

    teardown do
      User.current = @previous_user
    end

    should "return an error for a new project when the user cannot create projects" do
      User.current = User.find(4) # rhill: no membership, no global add_project

      result = @provider.capable_project_props

      assert result[:error].present?
      assert_match(/add_project|projects\/create/, result[:error])
    end

    should "return the props for a new project" do
      result = @provider.capable_project_props

      assert_nil result[:project_id]
      assert_equal true, result[:top_level_allowed]
      # No fixture role has add_subprojects, so the only allowed parent is the top level
      assert_equal [], result[:allowed_parents]
      assert_equal true, result[:can_set_is_public]
      assert_equal true, result[:can_set_inherit_members]
      assert_equal true, result[:can_select_modules]
      assert_includes result[:available_modules], "issue_tracking"
      assert_includes result[:available_modules], "ai_helper"
      # The defaults are whatever Redmine puts on a fresh Project
      defaults = Project.new
      assert_equal defaults.enabled_module_names.sort, result[:enabled_modules].sort
      assert_equal defaults.is_public, result[:default_is_public]
      # Trackers: the Redmine defaults are marked as assigned, all trackers are listed
      assert_equal(Tracker.sorted.pluck(:id), result[:trackers].map { |t| t[:id] })
      assert_equal defaults.tracker_ids.sort, result[:trackers].select { |t| t[:assigned] }.map { |t| t[:id] }.sort
    end

    should "return the shape of the project custom fields for a new project" do
      custom_field = ProjectCustomField.create!(name: "Contract Type", field_format: "list", is_for_all: true, possible_values: [ "Enterprise", "Community" ])
      custom_field2 = ProjectCustomField.create!(name: "Region", field_format: "list", is_for_all: true, possible_values: [ "EU", "US" ], default_value: "EU")

      result = @provider.capable_project_props

      fields = result[:custom_fields]
      contract = fields.find { |f| f[:id] == custom_field.id }
      assert_equal "Contract Type", contract[:name]
      assert_equal "list", contract[:field_format]
      assert_equal false, contract[:is_required]
      assert_equal false, contract[:multiple]
      assert_equal [ { value: "Enterprise", label: "Enterprise" }, { value: "Community", label: "Community" } ], contract[:possible_values]
      list_field = fields.find { |f| f[:id] == custom_field2.id }
      assert_equal [ { value: "EU", label: "EU" }, { value: "US", label: "US" } ], list_field[:possible_values]
      assert_equal "EU", list_field[:default_value]

      custom_field.destroy
      custom_field2.destroy
    end

    should "return the sequential identifier when the setting is on" do
      Setting.stubs(:sequential_project_identifiers?).returns(true)

      result = @provider.capable_project_props

      assert_equal Project.next_identifier, result[:sequential_identifier]
    end

    should "return a null sequential identifier when the setting is off" do
      Setting.stubs(:sequential_project_identifiers?).returns(false)

      result = @provider.capable_project_props

      assert_nil result[:sequential_identifier]
    end

    should "return the current state for an existing project" do
      result = @provider.capable_project_props(project_id: 1)

      assert_equal 1, result[:project_id]
      assert_equal EnabledModule.where(project_id: 1).pluck(:name).sort, result[:enabled_modules].sort
      assert_equal Project.find(1).is_public, result[:default_is_public]
      assert_equal(Project.find(1).tracker_ids, result[:trackers].select { |t| t[:assigned] }.map { |t| t[:id] })
      assert_equal true, result[:can_set_is_public] # Manager holds select_project_publicity
    end

    should "reject an existing project when the user lacks edit_project" do
      Role.find(2).add_permission!(:view_ai_helper)
      Role.find(2).remove_permission!(:edit_project)
      User.current = User.find(3) # dlopper: Developer in project 1

      result = @provider.capable_project_props(project_id: 1)

      assert_equal({ error: "Permission denied: edit_project on project 1" }, result)
    end

    should "filter allowed parents by AI Helper access" do
      other = Project.create!(name: "Allowed But Inaccessible", identifier: "allowed-inaccessible", is_public: true)
      Role.non_member.add_permission!(:add_subprojects)

      AiHelperSetting.stubs(:all_projects_scope?).returns(false)
      result = @provider.capable_project_props(project_id: 1)
      assert_not_includes result[:allowed_parents].map { |p| p[:id] }, other.id

      # Redmine itself allows it: only the AI Helper access rule removes it above
      assert_includes Project.find(1).allowed_parents(User.current).map { |p| p&.id }, other.id

      AiHelperSetting.stubs(:all_projects_scope?).returns(true)
      result = @provider.capable_project_props(project_id: 1)
      assert_includes result[:allowed_parents].map { |p| p[:id] }, other.id
    end

    should "report false for the flags the role does not grant" do
      Project.stubs(:default_member_role).returns(Role.create!(name: "Flagless", permissions: [ :view_issues ]))
      User.current = User.find(2)

      result = @provider.capable_project_props

      assert_equal false, result[:can_set_is_public]
      assert_equal false, result[:can_set_inherit_members]
      assert_equal false, result[:can_select_modules]
    end

    should "list only AI Helper accessible projects as allowed parents" do
      EnabledModule.create!(project_id: 2, name: "ai_helper") unless Project.find(2).module_enabled?(:ai_helper)
      Role.find(1).add_permission!(:add_subprojects)
      Role.find(2).add_permission!(:add_subprojects)
      Role.find(2).add_permission!(:view_ai_helper)
      # jsmith is a member of projects 1 and 2 (member_roles 1 and 3)

      result = @provider.capable_project_props(project_id: 1)

      parent_ids = result[:allowed_parents].map { |p| p[:id] }
      assert_includes parent_ids, 2
      assert_not_includes parent_ids, 3 # no ai_helper module on project 3
    end
  end

  def test_get_metrics_error_handling_invalid_date
    project = Project.find(1)

    assert_raises(Date::Error) do
      @provider.get_metrics(project_id: project.id, start_date: "invalid-date")
    end
  end

  def test_list_projects_with_dummy_parameter
    response = @provider.list_projects(dummy: "test")

    assert_kind_of Array, response
    assert_operator response.size, :>=, 1
  end

  def test_read_project_finds_by_name
    project = Project.find(1)

    response = @provider.read_project(project_name: project.name)

    assert_equal project.id, response[:id]
    assert_equal project.name, response[:name]
  end

  def test_read_project_finds_by_identifier
    project = Project.find(1)

    response = @provider.read_project(project_identifier: project.identifier)

    assert_equal project.id, response[:id]
    assert_equal project.identifier, response[:identifier]
  end

  def test_read_project_not_found_by_name
    assert_raises(RuntimeError, "Project not found") do
      @provider.read_project(project_name: "nonexistent_project")
    end
  end

  def test_read_project_not_found_by_identifier
    assert_raises(RuntimeError, "Project not found") do
      @provider.read_project(project_identifier: "nonexistent_identifier")
    end
  end

  def test_list_project_activities_with_author
    project = Project.find(1)
    author = User.find(1)

    response = @provider.list_project_activities(project_id: project.id, author_id: author.id)

    assert_equal "success", response.status
    assert response.value.key?(:activities)
  end

  def test_list_project_activities_with_limit
    project = Project.find(1)

    response = @provider.list_project_activities(project_id: project.id, limit: 5)

    assert_equal "success", response.status
    activities = response.value[:activities]

    assert_operator activities.size, :<=, 5
  end

  def test_project_enabled_modules_structure
    project = Project.find(1)

    response = @provider.project_enabled_modules(project_id: project.id)

    assert_equal project.id, response[:project_id]
    assert_kind_of Array, response[:enabled_modules]

    if response[:enabled_modules].any?
      module_info = response[:enabled_modules].first

      assert module_info.key?(:name)
    end
  end

  def test_get_metrics_includes_new_priority_a_metrics
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)

    assert metrics.key?(:update_frequency_metrics)
    assert metrics.key?(:estimation_accuracy_metrics)
    assert metrics.key?(:attachment_metrics)
  end

  def test_get_metrics_update_frequency_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    update_metrics = metrics[:update_frequency_metrics]

    assert update_metrics.key?(:average_updates_per_ticket)
    assert update_metrics.key?(:total_updates)
    assert update_metrics.key?(:update_recency_distribution)
    assert update_metrics.key?(:actively_updated_tickets)
    assert update_metrics.key?(:active_update_ratio)

    recency_dist = update_metrics[:update_recency_distribution]

    assert recency_dist.key?(:within_1_week)
    assert recency_dist.key?(:within_1_month)
    assert recency_dist.key?(:over_1_month)

    assert_kind_of Numeric, update_metrics[:average_updates_per_ticket]
    assert_kind_of Integer, update_metrics[:total_updates]
    assert_kind_of Integer, update_metrics[:actively_updated_tickets]
    assert_kind_of Numeric, update_metrics[:active_update_ratio]
  end

  def test_get_metrics_estimation_accuracy_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    accuracy_metrics = metrics[:estimation_accuracy_metrics]

    assert accuracy_metrics.key?(:accuracy_data_available)

    if accuracy_metrics[:accuracy_data_available]
      assert accuracy_metrics.key?(:average_accuracy_percentage)
      assert accuracy_metrics.key?(:estimation_ratios)
      assert accuracy_metrics.key?(:accuracy_by_tracker)
      assert accuracy_metrics.key?(:accuracy_by_assignee)
      assert accuracy_metrics.key?(:total_analyzed_issues)

      estimation_ratios = accuracy_metrics[:estimation_ratios]

      assert estimation_ratios.key?(:overestimated_count)
      assert estimation_ratios.key?(:underestimated_count)
      assert estimation_ratios.key?(:accurate_count)
      assert estimation_ratios.key?(:overestimated_ratio)
      assert estimation_ratios.key?(:underestimated_ratio)
      assert estimation_ratios.key?(:accurate_ratio)

      assert_kind_of Numeric, accuracy_metrics[:average_accuracy_percentage]
      assert_kind_of Integer, accuracy_metrics[:total_analyzed_issues]
    else
      assert_equal false, accuracy_metrics[:accuracy_data_available]
    end
  end

  def test_get_metrics_attachment_metrics_structure
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    attachment_metrics = metrics[:attachment_metrics]

    assert attachment_metrics.key?(:attachments_available)

    if attachment_metrics[:attachments_available]
      assert attachment_metrics.key?(:document_attachment_rate)
      assert attachment_metrics.key?(:total_attachments)
      assert attachment_metrics.key?(:average_attachments_per_ticket)
      assert attachment_metrics.key?(:average_attachments_per_ticket_with_attachments)
      assert attachment_metrics.key?(:file_type_distribution)
      assert attachment_metrics.key?(:file_size_statistics)

      file_size_stats = attachment_metrics[:file_size_statistics]

      assert file_size_stats.key?(:total_size_mb)
      assert file_size_stats.key?(:average_size_kb)
      assert file_size_stats.key?(:large_files_count)
      assert file_size_stats.key?(:large_files_ratio)

      assert_kind_of Numeric, attachment_metrics[:document_attachment_rate]
      assert_kind_of Integer, attachment_metrics[:total_attachments]
      assert_kind_of Numeric, attachment_metrics[:average_attachments_per_ticket]
      assert_kind_of Hash, attachment_metrics[:file_type_distribution]
    else
      assert_equal false, attachment_metrics[:attachments_available]
    end
  end

  def test_get_metrics_update_frequency_with_test_data
    project = Project.find(1)
    issue = project.issues.first

    original_journal_count = issue.journals.count

    journal1 = Journal.new(
      journalized: issue,
      user: User.find(1),
      notes: "Test update 1",
      created_on: 5.days.ago
    )
    journal1.save!

    journal2 = Journal.new(
      journalized: issue,
      user: User.find(1),
      notes: "Test update 2",
      created_on: 2.days.ago
    )
    journal2.save!

    issue.reload

    metrics = @provider.get_metrics(project_id: project.id)
    update_metrics = metrics[:update_frequency_metrics]

    assert_operator update_metrics[:total_updates], :>=, original_journal_count + 2
    assert_operator update_metrics[:average_updates_per_ticket], :>, 0
    assert_operator update_metrics[:actively_updated_tickets], :>=, 1

    journal1.destroy
    journal2.destroy
  end

  def test_get_metrics_estimation_accuracy_with_test_data
    project = Project.find(1)
    issue = project.issues.first

    issue.update!(estimated_hours: 10.0)

    time_entry = TimeEntry.new(
      project: project,
      issue: issue,
      user: User.find(1),
      activity: TimeEntryActivity.first,
      hours: 12.0,
      spent_on: Date.current
    )
    time_entry.save!

    metrics = @provider.get_metrics(project_id: project.id)
    accuracy_metrics = metrics[:estimation_accuracy_metrics]

    if accuracy_metrics[:accuracy_data_available]
      assert_operator accuracy_metrics[:total_analyzed_issues], :>=, 1
      assert_operator accuracy_metrics[:average_accuracy_percentage], :>, 0
      assert_operator accuracy_metrics[:estimation_ratios][:underestimated_count], :>=, 1
    end

    time_entry.destroy
    issue.update!(estimated_hours: nil)
  end

  def test_get_metrics_attachment_with_test_data
    project = Project.find(1)
    issue = project.issues.first

    attachment = Attachment.new(
      container: issue,
      file: StringIO.new("test content"),
      filename: "test_document.pdf",
      author: User.find(1),
      filesize: 5000,
      content_type: "application/pdf"
    )
    attachment.save!

    metrics = @provider.get_metrics(project_id: project.id)
    attachment_metrics = metrics[:attachment_metrics]

    if attachment_metrics[:attachments_available]
      assert_operator attachment_metrics[:total_attachments], :>=, 1
      assert_operator attachment_metrics[:document_attachment_rate], :>, 0
      assert_operator attachment_metrics[:file_type_distribution]["PDF"], :>=, 1 if attachment_metrics[:file_type_distribution]["PDF"]

      assert_operator attachment_metrics[:file_size_statistics][:total_size_mb], :>, 0
    end

    attachment.destroy
  end

  def test_get_metrics_update_frequency_edge_cases
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)
    update_metrics = metrics[:update_frequency_metrics]

    assert_operator update_metrics[:average_updates_per_ticket], :>=, 0
    assert_operator update_metrics[:total_updates], :>=, 0
    assert_operator update_metrics[:active_update_ratio], :>=, 0
    assert_operator update_metrics[:active_update_ratio], :<=, 100
  end

  def test_get_metrics_estimation_accuracy_no_data
    project = Project.find(1)

    project.issues.each do |issue|
      issue.update!(estimated_hours: nil)
      issue.time_entries.destroy_all
    end

    metrics = @provider.get_metrics(project_id: project.id)
    accuracy_metrics = metrics[:estimation_accuracy_metrics]

    assert_equal false, accuracy_metrics[:accuracy_data_available]
  end

  def test_get_metrics_attachment_no_data
    project = Project.find(1)

    project.issues.each do |issue|
      issue.attachments.destroy_all
    end

    metrics = @provider.get_metrics(project_id: project.id)
    attachment_metrics = metrics[:attachment_metrics]

    assert_equal false, attachment_metrics[:attachments_available]
  end

  def test_get_metrics_with_version_excludes_repository_metrics
    project = Project.find(1)
    version = project.versions.first

    metrics = @provider.get_metrics(project_id: project.id, version_id: version.id)

    # Repository metrics should be empty when version is specified
    assert_equal({}, metrics[:repository_metrics])
  end

  def test_get_metrics_without_version_includes_repository_metrics
    project = Project.find(1)

    metrics = @provider.get_metrics(project_id: project.id)

    # Repository metrics should be present when version is NOT specified
    assert metrics[:repository_metrics][:repository_available]
    assert metrics[:repository_metrics][:total_commits]
  end

  private

  def list_project_activities_schema
    RedmineAiHelper::Tools::ProjectTools.function_schemas.to_openai_format.find do |f|
      f[:function][:name].end_with?("__list_project_activities")
    end
  end
end

# Needs the fixtures of every activity provider, so it is kept apart from ProjectToolsTest.
class ProjectToolsActivityUrlTest < ActiveSupport::TestCase
  fixtures :projects, :projects_trackers, :trackers, :users, :email_addresses, :roles, :members, :member_roles,
           :enabled_modules, :issues, :issue_statuses, :enumerations, :issue_categories, :journals, :journal_details,
           :repositories, :changesets, :news, :documents, :attachments, :versions, :wikis, :wiki_pages,
           :wiki_contents, :wiki_content_versions, :boards, :messages, :time_entries

  # Stand-in for an activity event registered by another plugin.
  FakeEvent = Struct.new(:id, :event_type, :event_url)

  def setup
    enable_ai_helper_module
    User.current = User.find(1)
    @provider = RedmineAiHelper::Tools::ProjectTools.new
  end

  def teardown
    User.current = nil
  end

  def activities(**options)
    @provider.list_project_activities(
      project_id: 1, start_date: Date.new(2000, 1, 1), end_date: Date.new(2100, 1, 1), limit: 1000, **options
    ).value[:activities]
  end

  def assert_event_url(expected, event_type, id)
    activity = activities.find { |a| a[:event_type] == event_type && a[:id] == id }

    assert_not_nil activity, "#{event_type} #{id} is not listed"
    assert_equal expected, activity[:event_url]
  end

  context "event_url of list_project_activities" do
    {
      [ "issue", 1 ] => "/issues/1",
      [ "issue-note", 2 ] => "/issues/1#change-2",
      [ "changeset", 100 ] => "/projects/ecookbook/repository/10/revisions/1",
      [ "news", 1 ] => "/news/1",
      [ "document", 1 ] => "/documents/1",
      [ "attachment", 2 ] => "/attachments/2/document.txt",
      [ "wiki-page", 1 ] => "/projects/ecookbook/wiki/CookBook_documentation/1",
      [ "message", 1 ] => "/boards/1/topics/1",
      [ "reply", 2 ] => "/boards/1/topics/1?r=2#message-2",
      [ "time-entry", 1 ] => "/projects/ecookbook/time_entries?issue_id=1"
    }.each do |(event_type, id), expected|
      should "be the activity page path for #{event_type}" do
        assert_event_url expected, event_type, id
      end
    end

    should "omit issue_id for a time entry without an issue" do
      entry = TimeEntry.create!(project: Project.find(1), user: User.find(1), activity: TimeEntryActivity.first,
                                hours: 1.0, spent_on: Date.current)

      assert_event_url "/projects/ecookbook/time_entries", "time-entry", entry.id
    end

    should "be the issue page path for a journal that closes the issue" do
      detail = JournalDetail.new(property: "attr", prop_key: "status_id", old_value: "1", value: "5")
      journal = Journal.create!(journalized: Issue.find(1), user: User.find(1), details: [ detail ])

      assert_event_url "/issues/1#change-#{journal.id}", "issue-closed", journal.id
    end

    should "include the sub-URI prefix" do
      config = Rails.application.routes.instance_variable_get(:@config)
      original = config.relative_url_root
      config.relative_url_root = "/sub"

      assert_event_url "/sub/issues/1", "issue", 1
    ensure
      config.relative_url_root = original if config
    end

    should "be a String for every activity" do
      list = activities

      assert_not_empty list
      list.each { |a| assert_kind_of String, a[:event_url], "#{a[:event_type]} #{a[:id]}" }
    end

    should "not carry record columns into the result" do
      project_description = Project.find(1).description
      issue_description = Issue.find(1).description
      list = activities(event_types: [ "time_entries", "changesets", "wiki_edits" ])
      types = list.map { |a| a[:event_type] }

      assert_predicate project_description, :present?
      assert_predicate issue_description, :present?
      [ "time-entry", "changeset", "wiki-page" ].each { |type| assert_includes types, type }
      json = list.to_json

      assert_not_includes json, project_description
      assert_not_includes json, issue_description
    end
  end

  context "activity_event_path" do
    should "return a String event_url as is" do
      assert_equal "/custom/path", @provider.activity_event_path(FakeEvent.new(7, "custom", "/custom/path"))
    end

    [ nil, 123 ].each do |value|
      should "raise ArgumentError for #{value.inspect}" do
        event = FakeEvent.new(7, "custom-type", value)
        error = assert_raises(ArgumentError) { @provider.activity_event_path(event) }

        assert_includes error.message, "FakeEvent 7"
        assert_includes error.message, "custom-type"
        assert_includes error.message, value.class.name
      end
    end

    should "raise without record columns when no route matches the Hash" do
      issue = Issue.find(1)
      event = FakeEvent.new(7, "custom-type", { controller: "nonexistent", action: "x", issue: issue })

      error = assert_raises(ActionController::UrlGenerationError) { @provider.activity_event_path(event) }

      assert_predicate issue.description, :present?
      assert_includes error.message, "FakeEvent 7"
      assert_includes error.message, "custom-type"
      assert_includes error.message, "[:action, :controller, :issue]"
      assert_not_includes error.full_message, issue.description
      assert_nil error.cause
    end
  end
end
