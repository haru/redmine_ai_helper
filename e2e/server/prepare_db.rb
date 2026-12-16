# frozen_string_literal: true

# Creates and migrates the E2E database in-process (R-002).
#
# Running `bundle exec rake ...` instead would let Rails write
# log/development.log and db/schema.rb of the developer's Redmine; here the
# boot file has already moved the log, the schema dump and the database under
# e2e/.run/.

require_relative "e2e_boot"
require "rake"

Rails.application.load_tasks
# config/environment.rb would call initialize! a second time; the application
# is already initialized by e2e_boot.rb.
Rake::Task["environment"].clear

Rake::Task["db:migrate"].invoke
Rake::Task["redmine:plugins:migrate"].invoke

# Models loaded during initialize! cached the columns of the still-empty
# database; the default data needs the migrated columns.
ActiveRecord::Base.descendants.each(&:reset_column_information)

Rake::Task["redmine:load_default_data"].invoke
