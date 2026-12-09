require File.expand_path("../../../test_helper", __FILE__)

class UserToolsTest < ActiveSupport::TestCase
  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :issue_categories, :versions, :custom_fields, :custom_values, :groups_users, :members, :member_roles, :roles, :user_preferences
  include RedmineAiHelper::Tools

  context "UserTools" do
    setup do
      User.current = User.find(1)
      @provider = UserTools.new
      @users = User.where(status: User::STATUS_ACTIVE)
    end

    context "list users" do
      should "success by default" do
        result = @provider.list_users

        assert_equal @users.count, result[:total]
        assert_equal @users.map(&:id).sort, result[:users].map { |u| u[:id] }.sort
      end

      should "success with limit" do
        result = @provider.list_users(query: { limit: 5 })

        assert_equal 5, result[:users].size
      end

      should "success with status" do
        locked = User.where(status: User::STATUS_LOCKED)
        result = @provider.list_users(query: { status: "locked" })

        assert_equal locked.count, result[:users].size
      end

      should "success with date fields" do
        2.times { |i| @users[i].last_login_on = (i + 1).days.ago; @users[i].save! }
        result = @provider.list_users(query: { date_fields: [ { field_name: "last_login_on", operator: ">=", value: 1.year.ago.to_s } ] })

        assert_equal 2, result[:users].size

        @users.update_all(last_login_on: 1.day.ago)
        3.times { |i| @users[i].update_attribute(:last_login_on, (i + 2).years.ago) }
        @users[4].last_login_on = nil
        @users.each { |u| u.save! }
        result = @provider.list_users(query: { date_fields: [ { field_name: "last_login_on", operator: "<=", value: 1.year.ago.to_s } ] })

        assert_equal 4, result[:users].size
      end

      should "success with sort" do
        result = @provider.list_users(query: { sort: { field_name: "created_on", order: "asc" } })

        assert_equal(@users.order(:created_on).map(&:id), result[:users].map { |u| u[:id] })
      end

      should "handle string-key query from RubyLLM" do
        result = @provider.list_users(query: { "limit" => 3, "sort" => { "field_name" => "created_on", "order" => "asc" } })

        assert_equal 3, result[:users].size
        assert_equal(@users.order(:created_on).limit(3).map(&:id), result[:users].map { |u| u[:id] })
      end

      should "handle string-key date_fields from RubyLLM" do
        @users.update_all(last_login_on: 1.day.ago)
        result = @provider.list_users(query: { "date_fields" => [ { "field_name" => "last_login_on", "operator" => ">=", "value" => 1.year.ago.to_s } ] })

        assert_operator result[:users].size, :>, 0
      end
    end

    context "date_fields allowlist" do
      fields = "created_on, last_login_on"
      operators = "=, !=, >, <, >=, <="

      [ "1=1 OR created_on", "(SELECT 1)", "CREATED_ON", " created_on", "" ].each do |field_name|
        should "refuse field_name #{field_name.inspect}" do
          sqls = assert_refused("Invalid date_fields[0].field_name: #{field_name.inspect}. Allowed: #{fields}") do
            list_with_date_fields(date_field(field_name: field_name))
          end

          assert_no_sql_contains(sqls, field_name) if field_name.match?(/[ (]/)
        end
      end

      [ "= created_on OR 1=1 --", "LIKE", ">= " ].each do |operator|
        should "refuse operator #{operator.inspect}" do
          sqls = assert_refused("Invalid date_fields[0].operator: #{operator.inspect}. Allowed: #{operators}") do
            list_with_date_fields(date_field(operator: operator))
          end

          assert_no_sql_contains(sqls, operator) if operator.include?("--")
        end
      end

      should "refuse the whole request when one of two elements is invalid" do
        assert_refused("Invalid date_fields[1].operator: \"LIKE\". Allowed: #{operators}") do
          list_with_date_fields(date_field, date_field(operator: "LIKE"))
        end
      end

      should "refuse date_fields that is not an Array" do
        assert_refused("Invalid date_fields: expected Array, got {}") do
          @provider.list_users(query: { date_fields: {} })
        end
        assert_refused("Invalid date_fields: expected Array, got \"x\"") do
          @provider.list_users(query: { date_fields: "x" })
        end
        assert_refused("Invalid date_fields: expected Array, got false") do
          @provider.list_users(query: { date_fields: false })
        end
      end

      should "refuse an element that is not a Hash" do
        assert_refused("Invalid date_fields[0]: expected Hash, got 1") { list_with_date_fields(1) }
        assert_refused("Invalid date_fields[0]: expected Hash, got nil") { list_with_date_fields(nil) }
      end

      %i[field_name operator value].each do |key|
        should "refuse a missing or nil #{key}" do
          assert_refused("Missing date_fields[0].#{key}") { list_with_date_fields(date_field.except(key)) }
          assert_refused("Missing date_fields[0].#{key}") { list_with_date_fields(date_field.merge(key => nil)) }
        end
      end

      should "refuse a value that is not a String" do
        assert_refused("Invalid date_fields[0].value: expected String, got 1") do
          list_with_date_fields(date_field(value: 1))
        end
      end

      should "cut a long value to 100 characters" do
        assert_refused("Invalid date_fields[0].field_name: \"#{"a" * 97}...\". Allowed: #{fields}") do
          list_with_date_fields(date_field(field_name: "a" * 150))
        end
      end

      should "return the same users as today for every operator on both fields" do
        boundary = "2020-01-01 00:00:00"
        users = User.where(type: "User", status: User::STATUS_ACTIVE).order(:id).to_a
        times = [ Time.utc(2019, 1, 1), Time.utc(2020, 1, 1), Time.utc(2021, 1, 1), nil ]
        assert_operator users.size, :>=, times.size
        users.zip(times.cycle).each do |user, time|
          user.update_columns(last_login_on: time, created_on: time || Time.utc(2018, 1, 1))
        end
        never_logged_in = users[3]

        %w[created_on last_login_on].each do |field|
          [ "=", "!=", ">", "<", ">=", "<=" ].each do |operator|
            condition = "users.#{field} #{operator} ?"
            condition += " OR users.#{field} IS NULL" if [ "<", "<=" ].include?(operator)
            expected = User.where(type: "User", status: User::STATUS_ACTIVE).where(condition, boundary).map(&:id).sort

            result = list_with_date_fields(date_field(field_name: field, operator: operator, value: boundary))

            assert_equal expected, result[:users].map { |u| u[:id] }.sort, "#{field} #{operator}"
            assert_includes expected, never_logged_in.id if field == "last_login_on" && operator.start_with?("<")
          end
        end
      end
    end

    context "argument validation" do
      sort_field_list = "id, login, firstname, lastname, created_on, last_login_on"

      should "refuse a query that is not a Hash" do
        assert_refused("Missing query") { @provider.list_users(query: nil) }
        assert_refused("Invalid query: expected Hash, got \"x\"") { @provider.list_users(query: "x") }
        assert_refused("Invalid query: expected Hash, got []") { @provider.list_users(query: []) }
      end

      [ "5", 0, -1, 1.5, true, false ].each do |limit|
        should "refuse limit #{limit.inspect}" do
          assert_refused("Invalid limit: expected positive Integer, got #{limit.inspect}") do
            @provider.list_users(query: { limit: limit })
          end
        end
      end

      [ "deleted", "", "Active", 1, false ].each do |status|
        should "refuse status #{status.inspect}" do
          assert_refused("Invalid status: #{status.inspect}. Allowed: active, registered, locked") do
            @provider.list_users(query: { status: status })
          end
        end
      end

      should "refuse a sort that is not a Hash" do
        assert_refused("Invalid sort: expected Hash, got []") { @provider.list_users(query: { sort: [] }) }
        assert_refused("Invalid sort: expected Hash, got \"id\"") { @provider.list_users(query: { sort: "id" }) }
        assert_refused("Invalid sort: expected Hash, got false") { @provider.list_users(query: { sort: false }) }
      end

      [ "hashed_password", "" ].each do |field_name|
        should "refuse sort.field_name #{field_name.inspect}" do
          assert_refused("Invalid sort.field_name: #{field_name.inspect}. Allowed: #{sort_field_list}") do
            @provider.list_users(query: { sort: { field_name: field_name, order: "asc" } })
          end
        end
      end

      [ "up", "ASC" ].each do |order|
        should "refuse sort.order #{order.inspect}" do
          assert_refused("Invalid sort.order: #{order.inspect}. Allowed: asc, desc") do
            @provider.list_users(query: { sort: { field_name: "id", order: order } })
          end
        end
      end

      should "refuse a missing sort.field_name or sort.order" do
        assert_refused("Missing sort.field_name") { @provider.list_users(query: { sort: { order: "asc" } }) }
        assert_refused("Missing sort.order") { @provider.list_users(query: { sort: { field_name: "id" } }) }
      end

      should "refuse a find_user name that is not a String" do
        assert_refused("Missing name") { @provider.find_user(name: nil) }
        assert_refused("Invalid name: expected String, got 1") { @provider.find_user(name: 1) }
      end

      should "accept every allowed sort and a limit of one" do
        %w[id login firstname lastname created_on last_login_on].each do |field_name|
          %w[asc desc].each do |order|
            result = @provider.list_users(query: { limit: 1, sort: { field_name: field_name, order: order } })

            assert_equal 1, result[:users]&.size, "#{field_name} #{order}: #{result.inspect}"
          end
        end
      end
    end

    context "visibility" do
      setup do
        @colleague = visibility_member("colleague", Project.find(1))
        @outsider = visibility_member("outsider", Project.find(2))
        @locked = visibility_member("locked", Project.find(1), status: User::STATUS_LOCKED)
        @registered = visibility_member("registered", Project.find(1), status: User::STATUS_REGISTERED)
        assert_includes User.where(type: "User", status: User::STATUS_ACTIVE), @outsider
      end

      should "return only visible users to a non-admin limited to members of visible projects" do
        requester = log_in_member("members_of_visible_projects")

        listed = @provider.list_users
        listed_ids = listed[:users].map { |u| u[:id] }
        found_ids = find_visibility_ids

        [ listed_ids, found_ids ].each do |ids|
          assert_includes ids, requester.id
          assert_includes ids, @colleague.id
          assert_not_includes ids, @outsider.id
          assert_not_includes ids, @locked.id
          assert_not_includes ids, @registered.id
        end
        assert_equal User.visible(User.current).where(type: "User", status: User::STATUS_ACTIVE).count, listed[:total]
      end

      should "return other active users to a non-admin who sees all users" do
        log_in_member("all")

        listed_ids = @provider.list_users[:users].map { |u| u[:id] }
        found_ids = find_visibility_ids

        assert_includes listed_ids, @outsider.id
        assert_includes found_ids, @outsider.id
        assert_not_includes found_ids, @locked.id
        assert_not_includes found_ids, @registered.id
      end

      %w[locked registered].each do |status|
        should "refuse status #{status} for a non-admin" do
          log_in_member("all")

          assert_refused("Permission denied: status \"#{status}\" can only be listed by administrators") do
            @provider.list_users(query: { status: status })
          end
        end
      end

      should "accept status active for a non-admin" do
        log_in_member("members_of_visible_projects")

        result = @provider.list_users(query: { status: "active" })

        assert_includes result[:users].map { |u| u[:id] }, @colleague.id
      end

      should "return every user to an administrator" do
        found_ids = find_visibility_ids

        [ @colleague, @outsider, @locked, @registered ].each { |user| assert_includes found_ids, user.id }
        assert_includes @provider.list_users(query: { status: "locked" })[:users].map { |u| u[:id] }, @locked.id
        assert_includes @provider.list_users(query: { status: "registered" })[:users].map { |u| u[:id] }, @registered.id
      end
    end

    context "find user" do
      should "find user by name" do
        result = @provider.find_user(name: "admin")

        assert_equal 1, result[:users].size
        assert_equal "admin", result[:users].first[:login]
      end

      should "find user by login" do
        result = @provider.find_user(name: "admin")

        assert_equal 1, result[:users].size
        assert_equal "admin", result[:users].first[:login]
      end

      should "return error if name is not provided" do
        assert_raises(ArgumentError) do
          @provider.find_user()
        end
      end
    end
  end

  private

  # Runs the block and returns its value with the SQL it executed.
  def capture_sql
    sqls = []
    subscriber = ->(*, payload) { sqls << payload[:sql] }
    result = ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") { yield }
    [ result, sqls ]
  end

  # Asserts that the tool refused the call without querying users.
  # Returns the executed SQL.
  def assert_refused(message, &block)
    result, sqls = capture_sql(&block)

    assert_equal({ error: message }, result)
    assert_empty sqls.grep(/\busers\b/)
    sqls
  end

  def visibility_login_prefix
    "vis-"
  end

  # A user with the common login prefix who is a member of the project.
  def visibility_member(name, project, status: User::STATUS_ACTIVE)
    user = User.generate!(login: "#{visibility_login_prefix}#{name}")
    create_member_with_exact_permissions([ :view_issues ], project: project, user: user)
    user.update_column(:status, status)
    user
  end

  # Makes a new non-admin member of project 1 the current user.
  def log_in_member(users_visibility)
    user, _role = create_project_member([], users_visibility: users_visibility)
    user.update_column(:login, "#{visibility_login_prefix}requester")
    User.current = User.find(user.id)
  end

  def find_visibility_ids
    @provider.find_user(name: visibility_login_prefix)[:users].map { |u| u[:id] }
  end

  def assert_no_sql_contains(sqls, text)
    assert_empty(sqls.select { |sql| sql.include?(text) })
  end

  def date_field(field_name: "created_on", operator: ">=", value: "2000-01-01")
    { field_name: field_name, operator: operator, value: value }
  end

  def list_with_date_fields(*date_fields)
    @provider.list_users(query: { date_fields: date_fields })
  end
end
