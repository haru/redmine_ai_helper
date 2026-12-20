# frozen_string_literal: true

module RedmineAiHelper
  # Keeps API keys out of the Redmine log (GHSA-wrrm-62r6-qjpj).
  #
  # Redmine core filters only +:password+, +:salt+, +:token+,
  # +:twofa_totp_key+ and +/\Akey\z/+ (research R-002), so the model profile
  # key (+ai_helper_model_profile[access_key]+) and the Qdrant key
  # (+ai_helper_setting[vector_search_api_key]+) reached the request log in
  # plain text, and, at log level debug, the SQL log bind values and +#inspect+
  # as well. {.install} registers the two patterns for both log paths, so
  # installing the plugin is enough (FR-003); no administrator setup is needed.
  module SecretParameterFilter
    # Parameter name fragments matched with a partial match, the same way
    # Redmine core's +:token+ hides +max_tokens+ (research R-004). A symbol
    # compiles to an unanchored regexp in +ActiveSupport::ParameterFilter+,
    # so every parameter or attribute whose name contains one of these words
    # is hidden, in other plugins too.
    PATTERNS = %i[access_key api_key].freeze

    # Adds {PATTERNS} to the two filter lists, once each.
    #
    # - +Rails.application.config.filter_parameters+: +ActiveSupport.on_load+
    #   copies this list to +ActiveRecord::Base.filter_attributes+ only once,
    #   and +Rails::Application#env_config+ memoizes the very same Array object
    #   for the request log (research R-001). The entries are therefore
    #   appended in place (+concat+); reassigning with ++= would replace the
    #   Array and silently miss the memoized copy.
    # - +ActiveRecord::Base.filter_attributes+: assigns the union with
    #   {PATTERNS}. The setter resets the memoized +inspection_filter+, which
    #   the SQL log bind values and +#inspect+ read (research R-001).
    #
    # +init.rb+ runs this once per boot and again on every code reload in
    # development (+to_prepare+), so only missing entries are appended; the
    # lists never grow (research R-004).
    #
    # @return [nil]
    def self.install
      parameters = Rails.application.config.filter_parameters
      parameters.concat(PATTERNS - parameters)

      ActiveRecord::Base.filter_attributes = ActiveRecord::Base.filter_attributes | PATTERNS
      nil
    end
  end
end
