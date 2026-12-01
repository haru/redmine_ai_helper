# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require "redmine_ai_helper/util/time_entry_json"

# Damaged values are only assigned in memory and never saved, so these tests run
# on every database (PostgreSQL and MySQL reject invalid bytes on write).
class RedmineAiHelper::Util::TimeEntryJsonTest < ActiveSupport::TestCase
  fixtures :projects, :enabled_modules, :users, :members, :member_roles, :roles, :groups_users,
    :enumerations, :issues, :issue_statuses, :trackers

  # Minimal host of the module under test.
  class Formatter
    include RedmineAiHelper::Util::TimeEntryJson
  end

  # UTF-8 labelled text with a Latin-1 byte, and its expected replacement.
  DAMAGED = "cit\xE0"
  REPLACED = "cit\uFFFD"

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

  def damaged
    DAMAGED.dup
  end

  def format_entry(entry)
    @formatter.format_time_entry(entry)
  end

  def assert_untouched(value, original = DAMAGED)
    assert_equal original.b, value.b, "the source attribute must keep its bytes"
    assert_equal original.encoding, value.encoding, "the source attribute must keep its label"
  end

  def collect_strings(value, found = [])
    case value
    when String then found << value
    when Hash then value.each_value { |item| collect_strings(item, found) }
    when Array then value.each { |item| collect_strings(item, found) }
    end
    found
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
        comments: "Work",
        text_damaged: false
      }

      with_settings user_format: :firstname_lastname do
        assert_equal expected, format_entry(build_entry)
      end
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

      should "not mark the entry for a damaged hidden subject" do
        entry = build_entry
        entry.issue.subject = damaged
        assert_not entry.issue.visible?

        result = format_entry(entry)

        assert_equal({ id: 1 }, result[:issue])
        assert_equal false, result[:text_damaged]
      end
    end

    context "with damaged text" do
      should "replace and mark a damaged comment without changing the record" do
        entry = build_entry(comments: damaged)
        assert_not entry.comments.valid_encoding?

        result = format_entry(entry)

        assert_equal REPLACED, result[:comments]
        assert_equal true, result[:text_damaged]
        assert_untouched entry.comments
      end

      should "replace and mark a damaged issue subject" do
        entry = build_entry
        entry.issue.subject = damaged

        result = format_entry(entry)

        assert_equal REPLACED, result[:issue][:subject]
        assert_equal true, result[:text_damaged]
        assert_untouched entry.issue.subject
      end

      should "replace and mark a damaged project name" do
        entry = build_entry
        entry.project.name = damaged

        result = format_entry(entry)

        assert_equal REPLACED, result[:project][:name]
        assert_equal true, result[:text_damaged]
        assert_untouched entry.project.name
      end

      should "replace and mark a damaged activity name" do
        entry = build_entry
        entry.activity.name = damaged

        result = format_entry(entry)

        assert_equal REPLACED, result[:activity][:name]
        assert_equal true, result[:text_damaged]
        assert_untouched entry.activity.name
      end

      should "replace and mark a damaged user firstname" do
        entry = build_entry
        entry.user.firstname = damaged

        with_settings user_format: :firstname_lastname do
          result = format_entry(entry)

          assert_equal "#{REPLACED} Smith", result[:user][:name]
          assert_equal true, result[:text_damaged]
          assert_untouched entry.user.firstname
        end
      end

      should "return binary labelled valid UTF-8 as UTF-8 without a mark" do
        entry = build_entry(comments: "café".b)
        assert_equal Encoding::BINARY, entry.comments.encoding

        result = format_entry(entry)

        assert_equal "café", result[:comments]
        assert_equal Encoding::UTF_8, result[:comments].encoding
        assert_equal false, result[:text_damaged]
        assert_untouched entry.comments, "café".b
      end

      should "replace and mark invalid bytes labelled binary" do
        entry = build_entry(comments: DAMAGED.b)

        result = format_entry(entry)

        assert_equal REPLACED, result[:comments]
        assert_equal true, result[:text_damaged]
        assert_untouched entry.comments, DAMAGED.b
      end

      should "ignore damaged project and issue descriptions" do
        clean = format_entry(build_entry)
        entry = build_entry
        entry.project.description = damaged
        # Issue#description= normalizes line endings and rejects invalid bytes.
        entry.issue[:description] = damaged

        result = format_entry(entry)

        assert_equal clean, result
        assert_equal false, result[:text_damaged]
      end

      should "return only valid UTF-8 strings that can be serialized" do
        entry = build_entry(comments: DAMAGED.b)
        entry.issue.subject = damaged
        entry.project.name = damaged
        entry.activity.name = damaged
        entry.user.firstname = damaged
        entry.user.lastname = DAMAGED.b

        result = format_entry(entry)
        strings = collect_strings(result)

        assert_operator strings.size, :>=, 6, "spent_on, three names, subject and comment"
        strings.each do |string|
          assert_equal Encoding::UTF_8, string.encoding
          assert string.valid_encoding?, "invalid string: #{string.b.inspect}"
        end
        assert_nothing_raised { JSON.generate(result) }
      end

      should "raise ArgumentError for a value that is neither nil nor a String" do
        assert_raises(ArgumentError) { @formatter.send(:clean_time_entry_text, 5) }
      end
    end

    context "user names" do
      should "follow the lastname_comma_firstname format" do
        with_settings user_format: :lastname_comma_firstname do
          assert_equal "Smith, John", format_entry(build_entry)[:user][:name]
        end
      end

      should "follow the username format and mark a damaged login" do
        entry = build_entry
        entry.user.login = damaged

        with_settings user_format: :username do
          result = format_entry(entry)

          assert_equal REPLACED, result[:user][:name]
          assert_equal true, result[:text_damaged]
          assert_untouched entry.user.login
        end
      end

      should "not mark a damaged firstname that the name format does not use" do
        entry = build_entry
        entry.user.firstname = damaged

        with_settings user_format: :username do
          result = format_entry(entry)

          assert_equal "jsmith", result[:user][:name]
          assert_equal false, result[:text_damaged]
        end
      end

      should "join a binary labelled firstname with a UTF-8 lastname" do
        entry = build_entry
        entry.user.firstname = "Zoë".b
        entry.user.lastname = "Müller"
        assert_raises(Encoding::CompatibilityError) { entry.user.name(:firstname_lastname) }

        with_settings user_format: :firstname_lastname do
          result = format_entry(entry)

          assert_equal "Zoë Müller", result[:user][:name]
          assert_equal false, result[:text_damaged]
        end
      end

      should "clean a name that was already composed from damaged values" do
        entry = build_entry
        entry.user.firstname = damaged

        with_settings user_format: :firstname_lastname do
          assert_not entry.user.name.valid_encoding?, "the memoized name must be damaged"

          result = format_entry(entry)

          assert_equal "#{REPLACED} Smith", result[:user][:name]
          assert_equal true, result[:text_damaged]
        end
      end

      should "return the name of the anonymous user" do
        entry = build_entry(user: User.anonymous)

        result = format_entry(entry)

        assert_equal({ id: User.anonymous.id, name: User.anonymous.name }, result[:user])
        assert_equal false, result[:text_damaged]
      end
    end
  end
end
