# Custom command model for AI Helper
#
# Stores custom commands that expand shortcuts into full prompts.
# Commands can be scoped to global, project, or user level with different priorities.
#
# @example Create a global command
#   AiHelperCustomCommand.create!(
#     name: 'summarize',
#     prompt: 'Please summarize: {input}',
#     command_type: :global,
#     user_id: current_user.id
#   )
#
# @example Find and expand a command
#   cmd = AiHelperCustomCommand.find_command(name: 'summarize', user: user, project: project)
#   expanded = cmd.expand(input: 'some text', user: user, project: project)
class AiHelperCustomCommand < ApplicationRecord
  # Enum definitions
  enum :command_type, { global: 0, project: 1, user: 2 }
  enum :user_scope, { common: 0, project_limited: 1 }

  # Associations
  belongs_to :project, optional: true
  belongs_to :user

  # Callbacks
  before_save :normalize_name

  # Validations
  validates :name, presence: true,
                   length: { maximum: 50 },
                   format: { with: /\A[a-zA-Z0-9_-]+\z/ }
  validates :description, length: { maximum: 200 }
  validates :prompt, presence: true
  validates :command_type, presence: true
  validates :user_scope, presence: true, if: :user?

  # Custom validations
  validate :validate_command_type_constraints
  validate :validate_unique_command_name

  # Scopes
  scope :global_commands, -> { where(command_type: :global) }
  scope :project_commands, ->(project_id) {
          where(command_type: :project, project_id: project_id)
        }
  scope :user_common_commands, ->(user_id) {
          where(command_type: :user, user_id: user_id, user_scope: :common)
        }
  scope :user_project_commands, ->(user_id, project_id) {
          where(command_type: :user, user_id: user_id, user_scope: :project_limited, project_id: project_id)
        }

  # Class methods
  def self.available_for(user:, project: nil)
    conditions = []
    params = []

    # Global commands
    conditions << "(command_type = ?)"
    params << command_types[:global]

    # Project commands (when project is specified)
    if project
      conditions << "(command_type = ? AND project_id = ?)"
      params << command_types[:project]
      params << project.id
    end

    # User's common commands
    conditions << "(command_type = ? AND user_id = ? AND user_scope = ?)"
    params << command_types[:user]
    params << user.id
    params << user_scopes[:common]

    # User's project-limited commands (when project is specified)
    if project
      conditions << "(command_type = ? AND user_id = ? AND user_scope = ? AND project_id = ?)"
      params << command_types[:user]
      params << user.id
      params << user_scopes[:project_limited]
      params << project.id
    end

    where(conditions.join(" OR "), *params)
  end

  # Command types the user may choose in the form for the given project context.
  #
  # Each type is judged by {#permitted_for?} on a new command of that type, so
  # the form offers exactly what {#permitted_for?} accepts on create.
  #
  # @param user [User] The current user
  # @param project [Project, nil] The project of the URL, if any
  # @return [Array<String>] Permitted command types
  def self.selectable_command_types(user:, project:)
    command_types.keys.select do |type|
      new(command_type: type, user_scope: :common, project: project).permitted_for?(user)
    end
  end

  # User scopes the user may choose in the form for the given project context.
  #
  # @param user [User] The current user
  # @param project [Project, nil] The project of the URL, if any
  # @return [Array<String>] Permitted user scopes
  def self.selectable_user_scopes(user:, project:)
    user_scopes.keys.select do |scope|
      new(command_type: :user, user_scope: scope, project: project).permitted_for?(user)
    end
  end

  # Find a command by name with priority-based resolution
  #
  # Commands are searched in priority order:
  # 1. User's project-limited commands (if project specified)
  # 2. User's common commands
  # 3. Project commands (if project specified)
  # 4. Global commands
  #
  # @param name [String] Command name (case-insensitive)
  # @param user [User] Current user
  # @param project [Project, nil] Current project (optional)
  # @return [AiHelperCustomCommand, nil] The found command or nil
  def self.find_command(name:, user:, project: nil)
    normalized_name = name.downcase

    # Priority 1: User's project-limited commands
    if project
      command = where(
        command_type: :user,
        user_id: user.id,
        user_scope: :project_limited,
        project_id: project.id,
        name: normalized_name
      ).first
      return command if command
    end

    # Priority 2: User's common commands
    command = where(
      command_type: :user,
      user_id: user.id,
      user_scope: :common,
      name: normalized_name
    ).first
    return command if command

    # Priority 3: Project commands
    if project
      command = where(
        command_type: :project,
        project_id: project.id,
        name: normalized_name
      ).first
      return command if command
    end

    # Priority 4: Global commands
    where(
      command_type: :global,
      name: normalized_name
    ).first
  end

  # Instance methods
  def expand(input: "", user:, project: nil, datetime: Time.current)
    result = prompt.dup

    # Expand variables
    result.gsub!("{input}", input.to_s)
    result.gsub!("{user_name}", user.name.to_s)
    result.gsub!("{project_name}", project ? project.name.to_s : "")
    result.gsub!("{datetime}", datetime.strftime("%Y-%m-%d %H:%M:%S"))

    result
  end

  # Whether the user may have a command in this state (type, scope and project).
  #
  # This is the single place that decides what a user may create; it is asked
  # about the state a command would have after a save, so a change of type or
  # scope is judged by the state it would end up in.
  #
  # - global: the manage_ai_helper_global_custom_commands permission in any project
  # - project, and user with the project_limited scope: view_ai_helper in the
  #   command's project (false without a project)
  # - user with the common scope: any logged-in user
  #
  # @param user [User] The user to check
  # @return [Boolean] true if the user may have a command in this state
  # @raise [ArgumentError] if the command type or the user scope is unknown
  def permitted_for?(user)
    case command_type&.to_sym
    when :global
      user.allowed_to?(:manage_ai_helper_global_custom_commands, nil, global: true)
    when :project
      permitted_in_project?(user)
    when :user
      case user_scope&.to_sym
      when :common
        user.logged?
      when :project_limited
        permitted_in_project?(user)
      else
        raise ArgumentError, "Unknown user scope: #{user_scope.inspect}"
      end
    else
      raise ArgumentError, "Unknown command type: #{command_type.inspect}"
    end
  end

  # Whether the command has the type (and, for a user command, the scope) that
  # {#permitted_for?} needs. Rails casts a blank enum value to nil, and such a
  # command fails validation, so it is not judged for permission.
  #
  # @return [Boolean] true if {#permitted_for?} can judge this command
  def authorizable?
    return false if command_type.blank?

    !user? || user_scope.present?
  end

  # Whether the command belongs to a project: a project command, or a user
  # command limited to a project. Such a command is handled only from its own
  # project's URL.
  #
  # @return [Boolean] true if the command belongs to a project
  def project_bound?
    project? || (user? && project_limited?)
  end

  # Whether the user may edit or delete this command.
  #
  # Administrators always may. Anyone else must be the creator and must still
  # be permitted to have a command in this state (see {#permitted_for?}), so a
  # creator who lost the permission can no longer change or delete it. The
  # creator of a command that is not {#authorizable?} (a stored user command
  # without a scope) may always repair or delete it; the update is judged again
  # on the new state.
  #
  # @param user [User, nil] The user to check
  # @return [Boolean] true if the user may edit or delete the command
  def editable_by?(user)
    return false unless user
    return true if user.admin?
    return false unless user_id == user.id

    !authorizable? || permitted_for?(user)
  end

  private

  # @param user [User] The user to check
  # @return [Boolean] true if the command has a project and the user holds view_ai_helper in it
  def permitted_in_project?(user)
    RedmineAiHelper::Util::PermissionChecker.module_enabled?(project: project, user: user)
  end

  def normalize_name
    self.name = name.downcase if name.present?
  end

  def validate_command_type_constraints
    case command_type&.to_sym
    when :global
      # Global commands don't have project_id constraints
    when :project
      if project_id.blank?
        errors.add(:project, :required_for_project_command)
      end
    when :user
      if user_scope&.to_sym == :project_limited && project_id.blank?
        errors.add(:project, :required_for_project_limited)
      end
    end
  end

  def validate_unique_command_name
    return if name.blank?

    normalized_name = name.downcase

    scope = self.class.where.not(id: id)

    case command_type&.to_sym
    when :global
      if scope.exists?(command_type: :global, name: normalized_name)
        errors.add(:name, :taken)
      end
    when :project
      if scope.exists?(command_type: :project, project_id: project_id, name: normalized_name)
        errors.add(:name, :taken)
      end
    when :user
      if user_scope&.to_sym == :common
        if scope.exists?(command_type: :user, user_id: user_id, user_scope: :common, name: normalized_name)
          errors.add(:name, :taken)
        end
      elsif user_scope&.to_sym == :project_limited
        if scope.exists?(command_type: :user, user_id: user_id, user_scope: :project_limited, project_id: project_id, name: normalized_name)
          errors.add(:name, :taken)
        end
      end
    end
  end
end
