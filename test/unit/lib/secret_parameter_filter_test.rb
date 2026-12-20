# frozen_string_literal: true

require_relative "../../test_helper"

class SecretParameterFilterTest < ActiveSupport::TestCase
  # The contexts below call .install, which mutates two global filter lists
  # (Rails.application.config.filter_parameters and
  # ActiveRecord::Base.filter_attributes). The teardown restores both, so the
  # plugin boot state is what every other test in the run sees, including the
  # contexts of this file that must run without a manual install (CRF-164).
  def setup
    @saved_filter_parameters = Rails.application.config.filter_parameters.dup
    @saved_filter_attributes = ActiveRecord::Base.filter_attributes&.dup
  end

  def teardown
    Rails.application.config.filter_parameters.replace(@saved_filter_parameters)
    ActiveRecord::Base.filter_attributes = @saved_filter_attributes
  end

  context "when the plugin has booted" do
    # C-1: no manual install in the test; init.rb registers the filters when
    # the plugin loads.
    should "have each pattern exactly once in both filter lists" do
      parameters = Rails.application.config.filter_parameters
      attributes = ActiveRecord::Base.filter_attributes

      assert_equal(1, parameters.count { |entry| entry == :access_key })
      assert_equal(1, parameters.count { |entry| entry == :api_key })
      assert_equal(1, attributes.count { |entry| entry == :access_key })
      assert_equal(1, attributes.count { |entry| entry == :api_key })
    end
  end

  context "when install is called a second time" do
    setup do
      RedmineAiHelper::SecretParameterFilter.install
      @first_parameters = Rails.application.config.filter_parameters
      @first_attributes = ActiveRecord::Base.filter_attributes
      @first_access_key_count = @first_parameters.count { |entry| entry == :access_key }
      @first_api_key_count = @first_parameters.count { |entry| entry == :api_key }
      @first_size = @first_parameters.size
      @first_attributes_size = @first_attributes.size
      RedmineAiHelper::SecretParameterFilter.install
    end

    # C-2: repeated calls are idempotent (research R-004); the list object is
    # kept because Rails::Application#env_config memoizes it (research R-001).
    should "leave the filter parameter list and its object unchanged" do
      parameters = Rails.application.config.filter_parameters

      assert_same @first_parameters, parameters
      assert_equal @first_size, parameters.size
      assert_equal(@first_access_key_count, parameters.count { |entry| entry == :access_key })
      assert_equal(@first_api_key_count, parameters.count { |entry| entry == :api_key })
    end

    should "leave the filter attribute list unchanged" do
      attributes = ActiveRecord::Base.filter_attributes

      assert_equal @first_attributes, attributes
      assert_equal @first_attributes_size, attributes.size
    end
  end

  context "parameter filter built from the installed list" do
    setup do
      RedmineAiHelper::SecretParameterFilter.install
      @filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
      @params = {
        "access_key" => "sk-request-secret-1",
        "vector_search_api_key" => "qdrant-request-secret-1",
        "other_access_key" => "s3-request-secret-1",
        "other_api_key" => "compat-request-secret-1",
        "llm_model" => "gpt-4o",
        "base_uri" => "https://api.example.com/v1",
        "name" => "Profile 1",
        "vector_search_uri" => "http://qdrant:6333",
        "embedding_model" => "text-embedding-3-small"
      }
      @filtered = @filter.filter(@params)
    end

    # C-3: symbols compile to an unanchored regexp, so any parameter whose
    # name contains a pattern is hidden (FR-004, FR-007).
    should "hide every parameter whose name contains a pattern" do
      assert_equal "[FILTERED]", @filtered["access_key"]
      assert_equal "[FILTERED]", @filtered["vector_search_api_key"]
      assert_equal "[FILTERED]", @filtered["other_access_key"]
      assert_equal "[FILTERED]", @filtered["other_api_key"]
    end

    should "keep non-secret parameters visible" do
      assert_equal "gpt-4o", @filtered["llm_model"]
      assert_equal "https://api.example.com/v1", @filtered["base_uri"]
      assert_equal "Profile 1", @filtered["name"]
      assert_equal "http://qdrant:6333", @filtered["vector_search_uri"]
      assert_equal "text-embedding-3-small", @filtered["embedding_model"]
    end
  end

  context "ActiveRecord inspection" do
    setup do
      RedmineAiHelper::SecretParameterFilter.install
      @profile = AiHelperModelProfile.new(name: "Inspect Profile", access_key: "sk-inspect-unique-42")
    end

    # C-4: the SQL log and #inspect both read
    # ActiveRecord::Base.inspection_filter (research R-001).
    should "hide the access key in #inspect" do
      assert_not_includes @profile.inspect, "sk-inspect-unique-42"
      assert_includes @profile.inspect, "[FILTERED]"
    end

    should "hide a matching attribute name through the inspection filter" do
      filtered = ActiveRecord::Base.inspection_filter.filter_param("other_api_key", "api-inspect-unique-7")

      assert_equal "[FILTERED]", filtered
    end
  end
end
