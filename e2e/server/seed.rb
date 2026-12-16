# frozen_string_literal: true

# Seeds the E2E database without any LLM call (FR-010, R-008, data-model.md
# "Seed data"). All text is short fixed English (FR-014).
#
# Model profiles are NOT seeded: the scenarios create them through the admin
# UI per provider (FR-009).

require_relative "e2e_boot"

# Fixed local password of the E2E admin and the E2E user. The server listens on
# 127.0.0.1 only and the database is recreated at every run.
E2E_PASSWORD = "e2e-local-password-1"

# Permissions of the E2E user's role. view_ai_helper authorizes every action
# the scenarios use of AiHelperController / AiHelperDashboardController (the
# health report history needs no more); the others are the Redmine permissions
# the actions check on top of it (issue, sub-issue and wiki access
# and the data behind the health report). settings_ai_helper is deliberately
# NOT given: the E2E user must run features, not configure them (FR-010a).
E2E_ROLE_PERMISSIONS = %i[
  view_ai_helper
  view_issues add_issues edit_issues add_issue_notes manage_subtasks
  view_wiki_pages edit_wiki_pages view_wiki_edits
  view_time_entries
].freeze

# Mail would only try to reach a non-existent SMTP server.
Setting.notified_events = []

# Gives a user the fixed E2E password and saves it.
def save_with_e2e_password!(user)
  user.password = E2E_PASSWORD
  user.password_confirmation = E2E_PASSWORD
  user.must_change_passwd = false
  user.save!
  user
end

admin = User.find_by!(login: "admin")
admin.language = "en"
save_with_e2e_password!(admin)

user = save_with_e2e_password!(
  User.new(login: "e2e-user", firstname: "E2E", lastname: "User", mail: "e2e-user@example.net",
           language: "en", admin: false)
)

role = Role.create!(name: "E2E AI User", assignable: true, issues_visibility: "all",
                    permissions: E2E_ROLE_PERMISSIONS)

project = Project.create!(name: "E2E Project", identifier: "e2e-project", is_public: false,
                          enabled_module_names: %w[issue_tracking wiki ai_helper],
                          tracker_ids: Tracker.pluck(:id))
Member.create!(project: project, principal: user, role_ids: [ role.id ])

issue = Issue.create!(project: project, tracker: project.trackers.first, author: admin,
                      subject: "Login page shows an error",
                      description: "The login page shows an error after a wrong password. Please check it.",
                      priority: IssuePriority.default)
Journal.create!(journalized: issue, user: admin, notes: "I could reproduce this on the staging server.")

# Enabling the wiki module creates the wiki; a missing one is a setup error.
wiki = project.wiki or raise "the wiki module did not create a wiki for #{project.identifier}"
page = WikiPage.new(wiki: wiki, title: "E2E_Page")
page.content = WikiContent.new(text: "h1. E2E Page\n\nThis page describes how to reset a password.", author: admin)
page.save!

AiHelperProjectSetting.settings(project).update!(
  assignment_suggestion_instructions: "Assign issues about the login page to E2E User.",
  issue_draft_instructions: "Keep replies short and polite."
)

metrics = ->(total, closed) { [ { time_period: "last_month", metrics: { issue_statistics: { total_count: total, closed_count: closed } } } ].to_json }
AiHelperHealthReport.create!(project: project, user: admin, created_at: 14.days.ago,
                             health_report: "# Project health\n\nThree issues are open.", metrics: metrics.call(3, 0))
AiHelperHealthReport.create!(project: project, user: admin, created_at: 7.days.ago,
                             health_report: "# Project health\n\nTwo issues are open and one is closed.", metrics: metrics.call(3, 1))

AiHelperCustomCommand.create!(name: "e2e-echo", description: "E2E command",
                              prompt: "Answer in one short sentence: {input}",
                              command_type: :project, project_id: project.id, user_id: admin.id)
