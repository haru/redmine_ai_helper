# frozen_string_literal: true

require "redmine_ai_helper/base_tools"

module RedmineAiHelper
  module Tools
    # UserTools is a specialized tool for handling Redmine user-related queries.
    class UserTools < RedmineAiHelper::BaseTools
      # Allowed status values and the User status each one selects.
      STATUSES = {
        "active" => User::STATUS_ACTIVE,
        "registered" => User::STATUS_REGISTERED,
        "locked" => User::STATUS_LOCKED
      }.freeze
      # Statuses that only an administrator may list.
      ADMIN_ONLY_STATUSES = %w[registered locked].freeze
      # The limit used when none is given.
      DEFAULT_LIMIT = 100
      # The largest limit accepted. A much larger number does not fit the database's LIMIT.
      MAX_LIMIT = (2**31) - 1
      # Keys accepted in query.
      QUERY_KEYS = %i[limit status date_fields sort].freeze
      # Keys accepted in sort.
      SORT_KEYS = %i[field_name order].freeze
      # Keys accepted in a date_fields element.
      DATE_FIELD_KEYS = %i[field_name operator value].freeze
      # Allowed sort.field_name values.
      SORT_FIELDS = %w[id login firstname lastname created_on last_login_on].freeze
      # Allowed sort.order values.
      SORT_ORDERS = %w[asc desc].freeze
      # Allowed date_fields[].field_name values and the SQL column each one selects.
      DATE_FIELD_COLUMNS = {
        "created_on" => "#{User.table_name}.created_on",
        "last_login_on" => "#{User.table_name}.last_login_on"
      }.freeze
      # Allowed date_fields[].operator values and the SQL operator each one selects.
      DATE_OPERATORS = { "=" => "=", "!=" => "!=", ">" => ">", "<" => "<", ">=" => ">=", "<=" => "<=" }.freeze
      # Operators that also match users whose date is empty.
      NULL_INCLUSIVE_OPERATORS = %w[< <=].freeze

      define_function :list_users, description: "Returns the users visible to the current user, filtered by status (default 'active') and optional date conditions. The user information includes the following items: id, login, firstname, lastname, created_on, last_login_on." do
        property :query, type: "object", description: "The query to filter the users.", required: true do
          property :limit, type: "integer", description: "The maximum number of users to return. The default is 100."
          property :status, type: "string", enum: [ "active", "locked", "registered" ], description: "The status of the users to return. The default is 'active'. 'registered' and 'locked' can only be listed by administrators."
          property :date_fields, type: "array", description: "The date fields to filter on." do
            item type: "object", description: "The date field" do
              property :field_name, type: "string", enum: [ "created_on", "last_login_on" ], description: "The date field to filter on.", required: true
              property :operator, type: "string", enum: [ "=", "!=", ">", "<", ">=", "<=" ], description: "The operator to use for the filter.", required: true
              property :value, type: "string", description: "The value to filter on.", required: true
            end
          end
          property :sort, type: "object", description: "The field to sort on." do
            property :field_name, type: "string", enum: [ "id", "login", "firstname", "lastname", "created_on", "last_login_on" ], description: "The field to sort on.", required: true
            property :order, type: "string", enum: [ "asc", "desc" ], description: "The order to sort in.", required: true
          end
        end
      end
      # Lists the users the current user can see that match the status and date
      # conditions.
      # @param query [Hash] The query to filter the users.
      # @option query [Integer] :limit The maximum number of users to return. The default is 100.
      # @option query [String] :status The status of the users to return. The default is 'active'.
      #   'registered' and 'locked' are for administrators only.
      # @option query [Array<Hash>] :date_fields The date fields to filter on.
      # @option query [String] :date_fields[].field_name The date field to filter on. Can be 'created_on' or 'last_login_on'.
      # @option query [String] :date_fields[].operator The operator to use for the filter. Can be '=', '!=', '>', '<', '>=', or '<='.
      # @option query [String] :date_fields[].value The value to filter on.
      # @option query [Hash] :sort The field to sort on.
      # @option query [String] :sort.field_name The field to sort on. Can be 'id', 'login', 'firstname', 'lastname', 'created_on', or 'last_login_on'.
      # @option query [String] :sort.order The order to sort in. Can be 'asc' or 'desc'.
      # @return [Hash] { users:, total: }, or { error: String } when an argument is refused.
      def list_users(query: {})
        user_errors_as_result do
          args = validate_query!(query)
          users = User.visible(User.current)
                      .where(type: "User")
                      .where(status: STATUSES.fetch(args[:status]))
                      .order(args[:sort][:field_name] => args[:sort][:order])
          users = filter_by_dates(users, args[:date_fields])

          count = users.count
          user_list = users.limit(args[:limit]).map { |user| user_attributes(user) }
          { users: user_list, total: count }
        end
      end

      define_function :find_user, description: "Returns a list of users that match the name or login. The user information includes the following items: id, login, firstname, lastname, created_on, last_login_on." do
        property :name, type: "string", description: "The user name to search for.", required: true
      end
      # Returns a list of users that match the name or login
      # @param name [String] The user name to search for.
      # @return [Hash] { users: }, or { error: String } when the name is refused.
      def find_user(name:)
        user_errors_as_result do
          validate_required!("name", name)
          validate_type!("name", name, String)
          # A blank name would match every user.
          refuse_type!("name", name, "non-blank String") if name.blank?

          needle = name.downcase
          users = User.visible(User.current).filter { |user|
            user.login.downcase.include?(needle) || user.name.downcase.include?(needle)
          }
          { users: users.map { |user| user_attributes(user) } }
        end
      end

      private

      # The user attributes returned by the tools.
      # @param user [User]
      # @return [Hash]
      def user_attributes(user)
        {
          id: user.id,
          login: user.login,
          firstname: user.firstname,
          lastname: user.lastname,
          created_on: user.created_on,
          last_login_on: user.last_login_on
        }
      end

      # Adds the validated date conditions. The column and operator texts come from
      # the constants, never from the caller; the value is a bind parameter.
      # @param users [ActiveRecord::Relation]
      # @param date_fields [Array<Hash>] the result of {#validate_date_fields!}
      # @return [ActiveRecord::Relation]
      def filter_by_dates(users, date_fields)
        date_fields.reduce(users) do |relation, date_field|
          column = DATE_FIELD_COLUMNS.fetch(date_field[:field_name])
          operator = DATE_OPERATORS.fetch(date_field[:operator])
          condition = "#{column} #{operator} ?"
          condition += " OR #{column} IS NULL" if NULL_INCLUSIVE_OPERATORS.include?(operator)
          relation.where(condition, date_field[:value])
        end
      end

      # Checks every list_users argument before any query runs and fills in the defaults.
      # @param query [Object] the query argument given by the caller
      # @return [Hash] :limit, :status, :date_fields and :sort
      # @raise [BaseTools::UserError] for the first argument that does not match the schema
      def validate_query!(query)
        validate_required!("query", query)
        validate_type!("query", query, Hash)
        query = deep_symbolize_hash(query)
        validate_keys!("query", query, QUERY_KEYS)

        {
          limit: validate_limit!(query[:limit]),
          status: validate_status!(query[:status]),
          date_fields: validate_date_fields!(query[:date_fields]),
          sort: validate_sort!(query[:sort])
        }
      end

      # @param limit [Object] the limit argument given by the caller
      # @return [Integer] the limit, 100 when omitted
      # @raise [BaseTools::UserError] when the limit is not an Integer from 1 to MAX_LIMIT
      def validate_limit!(limit)
        return DEFAULT_LIMIT if limit.nil?

        refuse_type!("limit", limit, "positive Integer") unless limit.is_a?(Integer) && limit.positive?
        raise UserError, "Invalid limit: #{describe_value(limit)}. Allowed: 1 to #{MAX_LIMIT}" if limit > MAX_LIMIT

        limit
      end

      # @param status [Object] the status argument given by the caller
      # @return [String] the status, "active" when omitted
      # @raise [BaseTools::UserError] when the status is not allowed, or the current
      #   user is not an administrator and asks for a status only they may list
      def validate_status!(status)
        return "active" if status.nil?

        validate_allowed!("status", status, STATUSES.keys)
        if ADMIN_ONLY_STATUSES.include?(status) && !User.current.admin?
          raise UserError, "Permission denied: status #{status.inspect} can only be listed by administrators"
        end

        status
      end

      # @param sort [Object] the sort argument given by the caller
      # @return [Hash] :field_name and :order
      # @raise [BaseTools::UserError] when the sort does not match the schema
      def validate_sort!(sort)
        return { field_name: "last_login_on", order: "desc" } if sort.nil?

        validate_type!("sort", sort, Hash)
        validate_keys!("sort", sort, SORT_KEYS)
        validate_allowed!("sort.field_name", sort[:field_name], SORT_FIELDS)
        validate_allowed!("sort.order", sort[:order], SORT_ORDERS)
        sort
      end

      # @param date_fields [Object] the date_fields argument given by the caller
      # @return [Array<Hash>] the validated date conditions
      # @raise [BaseTools::UserError] when the argument does not match the schema
      def validate_date_fields!(date_fields)
        return [] if date_fields.nil?

        validate_type!("date_fields", date_fields, Array)
        date_fields.each_with_index { |date_field, index| validate_date_field!("date_fields[#{index}]", date_field) }
      end

      # @param path [String] the argument path used in the error message
      # @param date_field [Object] one element of date_fields
      # @raise [BaseTools::UserError] when the element does not match the schema
      def validate_date_field!(path, date_field)
        validate_type!(path, date_field, Hash)
        validate_keys!(path, date_field, DATE_FIELD_KEYS)
        validate_allowed!("#{path}.field_name", date_field[:field_name], DATE_FIELD_COLUMNS.keys)
        validate_allowed!("#{path}.operator", date_field[:operator], DATE_OPERATORS.keys)
        validate_required!("#{path}.value", date_field[:value])
        validate_type!("#{path}.value", date_field[:value], String)
      end

      # Refuses a key the schema does not declare, so that a mistyped filter is
      # not silently ignored.
      # @param path [String] the argument path used in the error message
      # @param hash [Hash] the symbol-keyed argument
      # @param allowed [Array<Symbol>] the declared keys
      # @return [void]
      # @raise [BaseTools::UserError] for the first undeclared key
      def validate_keys!(path, hash, allowed)
        unknown = (hash.keys - allowed).first
        return if unknown.nil?

        raise UserError, "Invalid #{path}: unknown key #{describe_value(unknown.to_s)}. Allowed: #{allowed.join(", ")}"
      end

      # @param path [String] the argument path used in the error message
      # @param value [Object] the argument given by the caller
      # @return [void]
      # @raise [BaseTools::UserError] when the value is nil
      def validate_required!(path, value)
        raise UserError, "Missing #{path}" if value.nil?
      end

      # @param path [String] the argument path used in the error message
      # @param value [Object] the argument given by the caller
      # @param type [Class] the required class
      # @return [void]
      # @raise [BaseTools::UserError] when the value is not an instance of type
      def validate_type!(path, value, type)
        refuse_type!(path, value, type.name) unless value.is_a?(type)
      end

      # @param path [String] the argument path used in the error message
      # @param value [Object] the refused value
      # @param expected [String] what the argument must be
      # @return [void]
      # @raise [BaseTools::UserError] always
      def refuse_type!(path, value, expected)
        raise UserError, "Invalid #{path}: expected #{expected}, got #{describe_value(value)}"
      end

      # @param path [String] the argument path used in the error message
      # @param value [Object] the argument given by the caller
      # @param allowed [Array<String>] the accepted values
      # @return [void]
      # @raise [BaseTools::UserError] when the value is nil or not in the allowed list
      def validate_allowed!(path, value, allowed)
        validate_required!(path, value)
        return if allowed.include?(value)

        raise UserError, "Invalid #{path}: #{describe_value(value)}. Allowed: #{allowed.join(", ")}"
      end
    end
  end
end
