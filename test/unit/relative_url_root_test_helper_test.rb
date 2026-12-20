# frozen_string_literal: true

require_relative "../test_helper"

class RelativeUrlRootTestHelperTest < ActiveSupport::TestCase
  should "set both the relative root and the route script name inside the block and restore them" do
    before_root = Redmine::Utils.relative_url_root
    before_script = Rails.application.routes.default_url_options[:script_name]

    with_relative_url_root("/redmine") do
      assert_equal "/redmine", Redmine::Utils.relative_url_root
      assert_equal "/redmine/", Rails.application.routes.url_helpers.home_path
    end

    assert_equal before_root, Redmine::Utils.relative_url_root
    assert before_script == Rails.application.routes.default_url_options[:script_name]
  end

  should "restore both values when the block raises" do
    options = Rails.application.routes.default_url_options
    before_root = ActionController::Base.relative_url_root
    before_script = options[:script_name]
    options[:script_name] = "/before"

    begin
      assert_raises(RuntimeError) { with_relative_url_root("/redmine") { raise "boom" } }

      assert_equal [ before_root ], [ ActionController::Base.relative_url_root ]
      assert_equal "/before", options[:script_name]
    ensure
      before_script.nil? ? options.delete(:script_name) : options[:script_name] = before_script
    end
  end

  should "remove the script name key when it was absent before the block" do
    options = Rails.application.routes.default_url_options
    saved = options.delete(:script_name)

    begin
      with_relative_url_root("/redmine") { assert_equal "/redmine", options[:script_name] }

      assert_not options.key?(:script_name)
    ensure
      options[:script_name] = saved unless saved.nil?
    end
  end

  should "restore a nil relative root as nil, not as an empty string" do
    saved = ActionController::Base.relative_url_root
    ActionController::Base.relative_url_root = nil

    begin
      with_relative_url_root("/redmine") { assert_equal "/redmine", Redmine::Utils.relative_url_root }

      assert_nil ActionController::Base.relative_url_root
    ensure
      ActionController::Base.relative_url_root = saved
    end
  end

  should "restore the script name even when restoring the relative root raises" do
    options = Rails.application.routes.default_url_options
    options[:script_name] = "/before"
    Redmine::Utils.stubs(:relative_url_root=).returns(nil).then.raises(RuntimeError, "restore failed")

    begin
      error = assert_raises(RuntimeError) { with_relative_url_root("/redmine") { :ran } }

      assert_equal "restore failed", error.message
      assert_equal "/before", options[:script_name]
    ensure
      options.delete(:script_name)
    end
  end

  [ nil, :sym, "redmine", "/redmine/", "" ].each do |bad|
    should "raise ArgumentError for #{bad.inspect}" do
      options = Rails.application.routes.default_url_options
      before_root = ActionController::Base.relative_url_root
      before_options = options.dup

      assert_raises(ArgumentError) { with_relative_url_root(bad) { flunk "block must not run" } }

      assert_equal [ before_root ], [ ActionController::Base.relative_url_root ]
      assert_equal before_options, options
    end
  end
end
