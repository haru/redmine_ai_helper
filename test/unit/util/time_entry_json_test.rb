# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/util/time_entry_json"

class RedmineAiHelper::Util::TimeEntryJsonTest < ActiveSupport::TestCase
  fixtures :projects, :enabled_modules, :users, :members, :member_roles, :roles, :groups_users,
    :enumerations, :issues, :issue_statuses, :trackers

  # Minimal host of the module under test.
  class Formatter
    include RedmineAiHelper::Util::TimeEntryJson
  end

  setup do
    @formatter = Formatter.new
    @previous_user = User.current
    User.current = User.find(2)
  end

  teardown do
    User.current = @previous_user
  end

  def build_entry(**attributes)
    entry = FactoryBot.build(:time_entry, issue: Issue.find(1), **attributes)
    entry.id = 41
    entry
  end

  def format_entry(entry)
    @formatter.format_time_entry(entry)
  end

  context "format_time_entry" do
    should "return exactly the contract fields" do
      expected = {
        id: 41,
        spent_on: "2026-11-30",
        hours: 1.0,
        user: { id: 2, name: "John Smith" },
        project: { id: 1, name: "eCookbook" },
        issue: { id: 1, subject: Issue.find(1).subject },
        activity: { id: 9, name: "Design" },
        comments: "Work"
      }

      with_settings user_format: :firstname_lastname do
        assert_equal expected, format_entry(build_entry)
      end
    end

    should "serialize only the id and subject of the issue" do
      # A column that Redmine does not define (such as a binary column added to
      # the issues table) must never reach the result.
      assert_equal %i[id subject], format_entry(build_entry)[:issue].keys
    end

    should "return hours as a Float rounded to two decimals" do
      hours = format_entry(build_entry(hours: 0.383333))[:hours]

      assert_instance_of Float, hours
      assert_equal 0.38, hours
    end

    should "return a nil issue for an entry without issue" do
      result = format_entry(build_entry(issue: nil))

      assert result.key?(:issue)
      assert_nil result[:issue]
    end

    should "return a nil activity when the activity record is missing" do
      entry = build_entry
      entry.activity_id = 999_999
      result = format_entry(entry)

      assert result.key?(:activity)
      assert_nil result[:activity]
    end

    should "return nil comments when no comment is stored" do
      result = format_entry(build_entry(comments: nil))

      assert result.key?(:comments)
      assert_nil result[:comments]
    end

    should "keep an empty comment as an empty string" do
      assert_equal "", format_entry(build_entry(comments: ""))[:comments]
    end

    context "with an issue the user may not see" do
      setup do
        Role.find(1).update!(issues_visibility: "default")
        Issue.find(1).update_columns(is_private: true, author_id: 3, assigned_to_id: nil)
        User.current = User.find(2)
      end

      should "return the issue number only" do
        entry = build_entry
        assert_not entry.issue.visible?, "the issue must be hidden for this test"

        assert_equal({ id: 1 }, format_entry(entry)[:issue])
      end
    end

    context "user names" do
      should "follow the lastname_comma_firstname format" do
        with_settings user_format: :lastname_comma_firstname do
          assert_equal "Smith, John", format_entry(build_entry)[:user][:name]
        end
      end

      should "return the name of the anonymous user" do
        entry = build_entry(user: User.anonymous)

        result = format_entry(entry)

        assert_equal({ id: User.anonymous.id, name: User.anonymous.name }, result[:user])
      end
    end
  end
end
