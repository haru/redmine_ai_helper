# frozen_string_literal: true

# Rack entry point of the E2E Redmine. Not the Redmine root's config.ru:
# e2e_boot.rb must configure the application before it is initialized.
require_relative "e2e_boot"

run Rails.application
