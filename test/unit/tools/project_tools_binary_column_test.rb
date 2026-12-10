# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)

# Reproduces issue #586: a binary column on issues whose value is not valid UTF-8.
class ProjectToolsBinaryColumnTest < ActiveSupport::TestCase
  # The test adds a column, and MySQL commits DDL implicitly, so it cannot be rolled back.
  self.use_transactional_tests = false

  fixtures :projects, :enabled_modules, :users, :trackers, :projects_trackers, :issues, :issue_statuses,
           :enumerations, :time_entries

  INVALID_UTF8 = "\xD6\xD3\xC1\xD2\xA9".b

  def setup
    ActiveRecord::Base.connection.add_column(:issues, :z_timestamp, :binary)
    Issue.reset_column_information
    Issue.where(id: 1).update_all(z_timestamp: INVALID_UTF8)
    @enabled_module = EnabledModule.create!(project_id: 1, name: "ai_helper")
    User.current = User.find(1)
  end

  def teardown
    errors = []
    [
      -> { remove_binary_column },
      -> { Issue.reset_column_information },
      -> { @enabled_module&.destroy! },
      -> { User.current = nil }
    ].each do |release|
      release.call
    rescue StandardError => e
      errors << e
    end
    raise errors.first if errors.size == 1
    raise errors.map { |e| "#{e.class}: #{e.message}" }.join("\n") if errors.any?
  end

  should "list activities although an issue holds invalid UTF-8 in a binary column" do
    assert_equal INVALID_UTF8.bytes, Issue.find(1).z_timestamp.bytes

    klass = RedmineAiHelper::Tools::ProjectTools.tool_classes.find { |c| c.new.name.end_with?("list_project_activities") }
    result = RedmineAiHelper::Mcp::ToolAdapter.call_ruby_tool(
      klass, { project_id: 1, event_types: [ "time_entries" ], start_date: "2007-01-01", end_date: "2008-01-01" }
    )

    assert_equal false, result[:isError], result[:content][0][:text]
    activities = JSON.parse(result[:content][0][:text])["value"]["activities"]

    assert(activities.any? { |a| a["id"] == 1 && a["event_type"] == "time-entry" })
  end

  private

  def remove_binary_column
    connection = ActiveRecord::Base.connection
    connection.remove_column(:issues, :z_timestamp) if connection.column_exists?(:issues, :z_timestamp)
  end
end
