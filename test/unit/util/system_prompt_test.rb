require File.expand_path("../../../test_helper", __FILE__)

class SystemPromptTest < ActiveSupport::TestCase
  fixtures :users, :projects, :issues, :repositories, :wiki_pages

  def setup
    @project = projects(:projects_001)
    @issue = issues(:issues_001)
    @wiki_page = wiki_pages(:wiki_pages_001)
    @repository = repositories(:repositories_001)
    @user = users(:users_001)
    User.current = @user
  end

  def test_prompt_with_project_page
    options = { controller_name: "projects", action_name: "show", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the information page for the project '#{@project.name}'/, prompt)
  end

  def test_prompt_with_issue_page
    options = { controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the detail page for issue ##{@issue.id}/, prompt)
  end

  def test_prompt_with_issue_index_page
    options = { controller_name: "issues", action_name: "index", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the issue list page./, prompt)
  end

  def test_prompt_with_issue_new_page
    options = { controller_name: "issues", action_name: "new", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the new page for the issue./, prompt)
  end

  def test_prompt_with_wiki_page
    options = { controller_name: "wiki", action_name: "show", content_id: @wiki_page.id, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the Wiki page titled '#{@wiki_page.title}'/, prompt)
  end

  def test_prompt_with_repository_page
    options = { controller_name: "repositories", action_name: "show", content_id: @repository.id, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the information page for the repository '#{@repository.name}'/, prompt)
  end

  def test_prompt_with_repository_entry_page
    options = { controller_name: "repositories", action_name: "entry", content_id: @repository.id, additional_info: { "path" => "path/to/file", "rev" => "123" }, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/The displayed file path is path\/to\/file. The revision is 123. The repository is '#{@repository.name}/, prompt)
  end

  def test_prompt_with_repository_diff_page
    options = { controller_name: "repositories", action_name: "diff", content_id: @repository.id, additional_info: { "rev" => "123", "rev_to" => "456", "path" => "path/to/file" }, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/diff page for the repository '#{@repository.name}/, prompt)
  end

  def test_prompt_with_repository_revision_page
    options = { controller_name: "repositories", action_name: "revision", content_id: @repository.id, additional_info: { "rev" => "123" }, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the revision information page for the repository '#{@repository.name}'/, prompt)
  end

  def test_prompt_with_repository_other_page
    options = { controller_name: "repositories", action_name: "other", project: @project, content_id: @repository.id }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the information page for the repository./, prompt)
  end

  def test_prompt_with_board_page
    options = { controller_name: "boards", action_name: "show", content_id: 1, project: @project }
    board = Board.find(1)
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/forum '#{board.name}'. The forum ID is #{board.id}/, prompt)
  end

  def test_prompt_with_board_index_page
    options = { controller_name: "boards", action_name: "index", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the forum list page./, prompt)
  end

  def test_prompot_with_board_index_page_with_board
    options = { controller_name: "boards", action_name: "index", project: @project, content_id: 1 }
    board = Board.find(1)
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/forum '#{board.name}'. The forum ID is #{board.id}/, prompt)
  end

  def test_prompt_with_board_other_page
    options = { controller_name: "boards", action_name: "other", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the page for the forum./, prompt)
  end

  def test_prompt_with_message_page
    options = { controller_name: "messages", action_name: "show", project: @project, content_id: 1 }
    message = Message.find(1)
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the page for the message '#{message.subject}'. The message ID is #{message.id}/, prompt)
  end

  def test_prompt_with_message_other_page
    options = { controller_name: "messages", action_name: "other", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the page for the message./, prompt)
  end

  def test_site_info_json
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new
    json = system_prompt.send(:site_info_json, project: @project)

    assert_match(/"title": "#{Setting.app_title}"/, json)
    assert_match(/"current_project": {/, json)
    assert_match(/"name": "#{@project.name}"/, json)
  end

  def test_prompt_with_version_page
    options = { controller_name: "versions", action_name: "show", project: @project, content_id: 1 }
    version = Version.find(1)
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/version '#{version.name}'. The version ID is #{version.id}/, prompt)
  end

  def test_prompt_with_version_other_page
    options = { controller_name: "versions", action_name: "other", project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    prompt = system_prompt.context_prompt

    assert_match(/This is the page for the version./, prompt)
  end

  context "issue reference format instructions" do
    should "always include the #NNNN issue reference instruction, regardless of channel" do
      options = { controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project }
      system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
      prompt = system_prompt.fixed_prompt

      assert_match(/#1549/, prompt, "instructions about #NNNN format should always be present")
    end

    should "include the instruction in both ja and en locales" do
      options = { controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project }

      ja_prompt = I18n.with_locale(:ja) { RedmineAiHelper::Util::SystemPrompt.new(options).fixed_prompt }
      en_prompt = I18n.with_locale(:en) { RedmineAiHelper::Util::SystemPrompt.new(options).fixed_prompt }

      assert_match(/#1549/, ja_prompt)
      assert_match(/#1549/, en_prompt)
    end
  end

  def test_fixed_prompt_excludes_variable_information
    options = { controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project }
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(options)
    fixed = system_prompt.fixed_prompt

    assert_no_match(/Redmine::VERSION|"current_project"/, fixed)
    assert_no_match(/The current time is/, fixed)
    assert_no_match(/currently being viewed/, fixed)
    assert_no_match(/#{Regexp.escape(@user.name)}/, fixed)
    assert_match(/Redmine AI Helper/, fixed)
  end

  def test_fixed_prompt_includes_additional_instructions
    AiHelperSetting.any_instance.stubs(:additional_instructions).returns("EXTRA INSTRUCTION")
    fixed = RedmineAiHelper::Util::SystemPrompt.new(project: @project).fixed_prompt

    assert_match(/EXTRA INSTRUCTION/, fixed)
  end

  def test_context_prompt_includes_time_site_page_and_user
    options = { controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project }
    context = RedmineAiHelper::Util::SystemPrompt.new(options).context_prompt

    assert_match(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}/, context)
    assert_match(/"current_project"/, context)
    assert_match(/detail page for issue ##{@issue.id}/, context)
    assert_match(/#{Regexp.escape(@user.name)}/, context)
  end

  def test_context_prompt_starts_with_reference_lead_in
    en = I18n.with_locale(:en) { RedmineAiHelper::Util::SystemPrompt.new(project: @project).context_prompt }
    ja = I18n.with_locale(:ja) { RedmineAiHelper::Util::SystemPrompt.new(project: @project).context_prompt }

    assert en.start_with?("The following is reference information for you.\n\n----")
    assert ja.start_with?("以下はあなたの参考知識です。\n\n----")
  end

  def test_fixed_prompt_is_identical_across_users_pages_and_time
    first = RedmineAiHelper::Util::SystemPrompt.new(controller_name: "issues", action_name: "show", content_id: @issue.id, project: @project)
    first_fixed = first.fixed_prompt
    first_context = first.context_prompt

    User.current = users(:users_002)
    later = Time.now.utc + 3600
    Time.stubs(:now).returns(later)
    second = RedmineAiHelper::Util::SystemPrompt.new(controller_name: "wiki", action_name: "show", content_id: @wiki_page.id, project: projects(:projects_002))

    assert_equal first_fixed, second.fixed_prompt
    assert_not_equal first_context, second.context_prompt
  end

  def test_context_prompt_is_memoized
    system_prompt = RedmineAiHelper::Util::SystemPrompt.new(project: @project)
    first = system_prompt.context_prompt
    later = Time.now.utc + 3600
    Time.stubs(:now).returns(later)

    assert_equal first, system_prompt.context_prompt
  end

  def fixed_prompt_for(locale)
    I18n.with_locale(locale) do
      RedmineAiHelper::Util::SystemPrompt.new(controller_name: "projects", action_name: "show", project: @project).fixed_prompt
    end
  end

  def test_fixed_prompt_example_has_root_path_under_subdirectory
    with_relative_url_root("/redmine") do
      assert_includes fixed_prompt_for(:en), "(e.g., /redmine/projects/redmine_ai_helper/wiki/WikiPage)"
      assert_includes fixed_prompt_for(:ja), "(例: /redmine/projects/redmine_ai_helper/wiki/WikiPage)"
    end
  end

  def test_fixed_prompt_example_unchanged_on_root_deployment
    assert_includes fixed_prompt_for(:en), "(e.g., /projects/redmine_ai_helper/wiki/WikiPage)"
    assert_includes fixed_prompt_for(:ja), "(例: /projects/redmine_ai_helper/wiki/WikiPage)"
  end

  def test_fixed_prompt_is_stable_across_per_request_inputs
    with_relative_url_root("/redmine") do
      first = RedmineAiHelper::Util::SystemPrompt.new(controller_name: "projects", action_name: "show", project: @project).fixed_prompt
      other = RedmineAiHelper::Util::SystemPrompt.new(controller_name: "issues", action_name: "show", content_id: @issue.id, project: projects(:projects_002)).fixed_prompt

      assert_equal first, other
    end
  end
end
