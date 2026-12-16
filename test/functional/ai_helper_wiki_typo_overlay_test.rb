# frozen_string_literal: true

require_relative "../test_helper"

class AiHelperWikiTypoOverlayTest < ActionController::TestCase
  tests WikiController

  fixtures :projects, :users, :email_addresses, :roles, :members, :member_roles, :enabled_modules,
           :wikis, :wiki_pages, :wiki_contents, :wiki_content_versions

  setup do
    @project = projects(:projects_001)
    User.current = User.find(1)
    @request.session[:user_id] = User.current.id
    EnabledModule.create!(project_id: @project.id, name: "ai_helper")
  end

  teardown do
    User.current = nil
  end

  test "wiki edit page typo overlay labels are built by TypoCheckLabels" do
    get :edit, params: { project_id: @project.identifier, id: "CookBook_documentation" }
    assert_response :success

    doc = Nokogiri::HTML(@response.body)
    overlay = doc.at_css("#ai-helper-wiki-typo-overlay")
    assert overlay, "expected the wiki typo overlay to be rendered"
    config = JSON.parse(overlay["data-config"])
    assert_equal RedmineAiHelper::Util::TypoCheckLabels.labels.stringify_keys, config["labels"]
    assert_equal "/projects/#{@project.identifier}/ai_helper/check_typos", config["endpoint"]
  end

  def completion_config
    doc = Nokogiri::HTML(@response.body)
    overlay = doc.at_css("#ai-helper-wiki-textarea-overlay")
    assert overlay, "expected the wiki completion overlay to be rendered"
    JSON.parse(overlay["data-config"])
  end

  context "wiki completion endpoint" do
    setup do
      user, _role = create_member_with_exact_permissions(
        %i[view_wiki_pages edit_wiki_pages view_ai_helper], project: @project
      )
      @request.session[:user_id] = user.id
      User.current = User.find(user.id)
    end

    should "render the page endpoint with the prefix for an existing page" do
      with_relative_url_root("/redmine") do
        get :edit, params: { project_id: @project.identifier, id: "Another_page" }
      end

      assert_response :success
      assert_equal "/redmine/projects/#{@project.identifier}/ai_helper/wiki/Another_page/suggest_completion",
                   completion_config["endpoint"]
    end

    should "render the page endpoint without a prefix on a root deployment" do
      get :edit, params: { project_id: @project.identifier, id: "Another_page" }

      assert_response :success
      assert_equal "/projects/#{@project.identifier}/ai_helper/wiki/Another_page/suggest_completion",
                   completion_config["endpoint"]
    end

    should "render the same endpoint for a section edit" do
      page = WikiPage.create!(wiki: @project.wiki, title: "Sectioned_page")
      page.content = WikiContent.new(text: "# First\n\nbody\n\n# Second\n\nbody", author: User.find(1))
      page.save!

      with_relative_url_root("/redmine") do
        get :edit, params: { project_id: @project.identifier, id: "Sectioned_page", section: 1 }
      end

      assert_response :success
      config = completion_config
      assert_equal true, config["isSectionEdit"]
      assert_equal "/redmine/projects/#{@project.identifier}/ai_helper/wiki/Sectioned_page/suggest_completion",
                   config["endpoint"]
    end

    should "encode a page name so that the route recognises the original name" do
      page_name = "日本語:a@b"
      WikiPage.create!(wiki: @project.wiki, title: page_name).tap do |page|
        page.content = WikiContent.new(text: "text", author: User.find(1))
        page.save!
      end

      get :edit, params: { project_id: @project.identifier, id: page_name }

      assert_response :success
      endpoint = completion_config["endpoint"]
      recognised = Rails.application.routes.recognize_path(endpoint, method: :post)
      assert_equal page_name, recognised[:page_name].dup.force_encoding(Encoding::UTF_8)
      assert_equal "suggest_wiki_completion", recognised[:action]
    end

    should "render the endpoint without a page name when the request has none" do
      with_relative_url_root("/redmine") { get :show, params: { project_id: @project.identifier } }

      assert_response :success
      assert_equal "/redmine/projects/#{@project.identifier}/ai_helper/wiki/suggest_completion",
                   completion_config["endpoint"]
    end

    should "no longer render the project identifier in any spelling" do
      get :edit, params: { project_id: @project.identifier, id: "Another_page" }

      assert_response :success
      config = completion_config
      assert_includes config.keys, "endpoint"
      %w[projectIdentifier project_identifier projectId project_id].each do |key|
        assert_not_includes config.keys, key
      end
    end
  end
end
