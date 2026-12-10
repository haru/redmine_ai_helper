# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require File.expand_path("../../../../db/migrate/20261209000000_remove_view_ai_helper_from_anonymous_role", __FILE__)

class RemoveViewAiHelperFromAnonymousRoleTest < ActiveSupport::TestCase
  fixtures :roles, :users

  def migration
    RemoveViewAiHelperFromAnonymousRole.new
  end

  def all_permissions
    Role.order(:id).map { |role| [ role.id, role.permissions ] }
  end

  def sql_during
    statements = []
    subscriber = ->(*, payload) { statements << payload[:sql] }
    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") { yield }
    statements
  end

  should "remove only view_ai_helper from the Anonymous role" do
    Role.anonymous.add_permission!(:view_ai_helper)
    Role.non_member.add_permission!(:view_ai_helper)
    before = Role.anonymous.permissions
    non_member = Role.non_member.permissions
    ordinary = Role.find(1).permissions

    migration.up

    assert_equal before - [ :view_ai_helper ], Role.anonymous.permissions
    assert_equal non_member, Role.non_member.permissions
    assert_equal ordinary, Role.find(1).permissions
  end

  should "not write the role when there is nothing to remove" do
    before = all_permissions

    statements = sql_during { migration.up }

    assert statements.any? { |sql| sql.match?(/\ASELECT\b.*\broles\b/im) }, "the role query was not captured"
    assert_empty statements.grep(/\AUPDATE\b.*\broles\b/im)
    assert_equal before, all_permissions
  end

  should "not restore the permission on down" do
    Role.anonymous.add_permission!(:view_ai_helper)
    migration.up
    before = all_permissions

    migration.down

    assert_equal before, all_permissions
    assert_not Role.anonymous.has_permission?(:view_ai_helper)
  end
end
