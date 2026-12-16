# frozen_string_literal: true

# Boots the Redmine application for the Playwright E2E suite (R-001, R-002).
#
# The application runs in the development environment, but every location that
# is normally shared with the developer's own Redmine (database, schema dump,
# log, secret, attachments) is moved under e2e/.run/ BEFORE
# Rails.application.initialize! is called. The Redmine core files (database,
# schema dump, Redmine log, secret, attachments) are not touched. The plugin
# still reads config/ai_helper/config.yml of the Redmine root: with a `logger:`
# section the plugin log goes to the root's log directory, and with Langfuse
# configured traces are sent (ADR-087).
#
# Loaded by prepare_db.rb, seed.rb and config.ru.

require "fileutils"
require "securerandom"

# Absolute path of the plugin's e2e/ directory.
E2E_DIR = File.expand_path("..", __dir__)
# Directory recreated at every run; holds everything the E2E Redmine writes.
E2E_RUN_DIR = File.join(E2E_DIR, ".run")
# Redmine root (<root>/plugins/<name>/e2e -> three levels up).
E2E_REDMINE_ROOT = File.expand_path("../../..", E2E_DIR)

E2E_DB_PATH = File.join(E2E_RUN_DIR, "db", "e2e.sqlite3")

FileUtils.mkdir_p(%w[db log files thumbnails].map { |dir| File.join(E2E_RUN_DIR, dir) })

ENV["RAILS_ENV"] = "development"
ENV["RACK_ENV"] = "development"
ENV["DB"] = "sqlite3"
ENV["DB_NAME"] = E2E_DB_PATH
# DatabaseTasks#schema_dump_path reads SCHEMA first; redmine:plugins:migrate
# dumps the schema unconditionally (R-002).
ENV["SCHEMA"] = File.join(E2E_RUN_DIR, "db", "schema.rb")
ENV["REDMINE_LANG"] ||= "en"

require File.join(E2E_REDMINE_ROOT, "config", "application")

# The resolved database file must be the E2E file; a shared database.yml
# setting must never leak through.
resolved_db = Rails.application.config.database_configuration.fetch("development").fetch("database")
raise "E2E database resolved to #{resolved_db}, expected #{E2E_DB_PATH}" unless resolved_db == E2E_DB_PATH

Rails.application.configure do
  config.logger = ActiveSupport::Logger.new(File.join(E2E_RUN_DIR, "log", "redmine.log"))
  config.secret_key_base = SecureRandom.hex(64)
  config.active_record.dump_schema_after_migration = false
  # The model profile form posts its API key as "access_key", which Redmine's
  # own list does not match (R-009 point 2).
  config.filter_parameters << :access_key
  config.to_prepare do
    Attachment.storage_path = File.join(E2E_RUN_DIR, "files")
    Attachment.thumbnails_storage_path = File.join(E2E_RUN_DIR, "thumbnails")
  end
end

Rails.application.initialize!

require_relative "llm_call_recorder"
