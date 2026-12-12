require File.expand_path("../../../test_helper", __FILE__)

class RedmineAiHelper::Tools::VectorToolsTest < ActiveSupport::TestCase
  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :issue_categories, :versions, :custom_fields, :wikis, :wiki_pages, :members, :member_roles, :roles, :enabled_modules, :journals

  context "VectorTools" do
    setup do
      @vector_tools = RedmineAiHelper::Tools::VectorTools.new
      @mock_db = mock("vector_db")
      @mock_logger = mock("logger")
      @setting = mock("AiHelperSetting")
      @setting.stubs(:vector_search_enabled).returns(true)
      @setting.stubs(:all_projects_scope).returns(false)
      AiHelperSetting.stubs(:find_or_create).returns(@setting)
      @vector_tools.stubs(:ai_helper_logger).returns(@mock_logger)
      @mock_logger.stubs(:debug)
      @mock_logger.stubs(:error)
      User.current = User.find(1)
      Project.find(1).enable_module!(:ai_helper)
    end

    should "raise error if vector search is not enabled" do
      @setting.stubs(:vector_search_enabled).returns(false)
      assert_raises(RuntimeError, "The vector search functionality is not enabled.") do
        @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")
      end
    end

    should "raise error if k is out of range" do
      assert_raises(RuntimeError, "limit must be between 1 and 50.") do
        @vector_tools.ask_with_filter(query: "foo", k: 0, filter: {}, target: "issue")
      end
      assert_raises(RuntimeError, "limit must be between 1 and 50.") do
        @vector_tools.ask_with_filter(query: "foo", k: 51, filter: {}, target: "issue")
      end
    end

    should "call vector_db and return response when target is issue" do
      @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
      @mock_db.expects(:ask_with_filter).with(query: "foo bar", k: 10, filter: {}).returns([ { "issue_id" => 1 } ])
      result = @vector_tools.ask_with_filter(query: "foo bar", k: 10, filter: {}, target: "issue")

      assert_equal 1, result.first[:id]
    end

    should "handle string-key filter from RubyLLM" do
      string_key_filter = { "must" => [ { "key" => "project_id", "condition" => "match", "value" => "1" } ] }
      expected_filter = { must: [ { key: "project_id", match: { value: 1 } } ] }
      @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
      @mock_db.expects(:ask_with_filter).with(query: "test", k: 10, filter: expected_filter).returns([ { "issue_id" => 1 } ])
      result = @vector_tools.ask_with_filter(query: "test", k: 10, filter: string_key_filter, target: "issue")

      assert_equal 1, result.first[:id]
    end

    should "call vector_db and return response when target is wiki" do
      @vector_tools.stubs(:vector_db).with(target: "wiki").returns(@mock_db)
      @mock_db.expects(:ask_with_filter).with(query: "foo bar", k: 10, filter: {}).returns([ { "wiki_id" => 1 } ])
      result = @vector_tools.ask_with_filter(query: "foo bar", k: 10, filter: {}, target: "wiki")
      wiki = WikiPage.find_by(id: 1)

      assert_equal wiki.title, result.first[:title]
    end

    should "log and re-raise the original exception without converting its class" do
      @vector_tools.stubs(:vector_db).with(target: "issue").raises(StandardError.new("db error"))
      @mock_logger.expects(:error).at_least_once
      error = assert_raises(StandardError) do
        @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")
      end

      assert_equal "db error", error.message
    end

    context "ask_with_filter permission check" do
      setup do
        User.current = User.find(2)
      end

      should "filter out issues from projects where user lacks view_ai_helper permission" do
        issue = Issue.find(1)
        issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, issue.project).returns(false)
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "issue_id" => issue.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")

        assert_equal 0, result.length
      end

      should "return issues from projects where user has view_ai_helper permission" do
        issue = Issue.find(1)
        issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, issue.project).returns(true)
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "issue_id" => issue.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")

        assert_equal 1, result.length
      end

      should "filter out wiki pages from projects where user lacks view_ai_helper permission" do
        wiki = WikiPage.find(1)
        wiki.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, wiki.project).returns(false)
        @vector_tools.stubs(:vector_db).with(target: "wiki").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "wiki_id" => wiki.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "wiki")

        assert_equal 0, result.length
      end

      should "return wiki pages from projects where user has view_ai_helper permission" do
        wiki = WikiPage.find(1)
        wiki.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, wiki.project).returns(true)
        @vector_tools.stubs(:vector_db).with(target: "wiki").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "wiki_id" => wiki.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "wiki")

        assert_equal 1, result.length
        assert_equal wiki.title, result.first[:title]
      end
    end

    context "#create_filter" do
      should "convert filter items with _id to integer" do
        filter = [
          { key: "project_id", condition: "match", value: "123" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "project_id", match: { value: 123 } } ], result
      end

      should "convert filter items with other keys to string" do
        filter = [
          { key: "created_on", condition: "match", value: "2024-01-01" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "created_on", match: { value: "2024-01-01" } } ], result
      end

      should "handle lt/lte/gt/gte conditions" do
        filter = [
          { key: "priority_id", condition: "lt", value: "5" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "priority_id", range: { "lt" => 5 } } ], result
      end

      should "convert all valid items including match and range conditions without change (FR-007)" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: "project_id", condition: "match", value: "123" },
          { key: "priority_id", condition: "lt", value: "5" },
          { key: "created_on", condition: "gte", value: "2024-01-01" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal 3, result.length
        assert_equal({ key: "project_id", match: { value: 123 } }, result[0])
        assert_equal({ key: "priority_id", range: { "lt" => 5 } }, result[1])
        assert_equal({ key: "created_on", range: { "gte" => "2024-01-01" } }, result[2])
      end

      should "skip item with nil key without raising and keep valid items (FR-001, FR-003)" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: nil, condition: "match", value: "1" },
          { key: "project_id", condition: "match", value: "2" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "project_id", match: { value: 2 } } ], result
      end

      should "skip item with nil condition without raising (FR-002, FR-003)" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: "status_id", condition: nil, value: "1" },
          { key: "project_id", condition: "match", value: "5" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "project_id", match: { value: 5 } } ], result
      end

      should "skip item with nil value and avoid unintended 0 match for _id keys (FR-008)" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: "project_id", condition: "match", value: nil },
          { key: "tracker_id", condition: "match", value: "3" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "tracker_id", match: { value: 3 } } ], result
        assert(result.none? { |item| item[:key] == "project_id" && item[:match] && item[:match][:value] == 0 })
      end

      should "return empty array when all items are invalid without raising (FR-006)" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: nil, condition: "match", value: "1" },
          { key: "project_id", condition: nil, value: "2" },
          { key: "tracker_id", condition: "match", value: nil }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [], result
      end

      should "skip nil filter item without raising and keep valid items" do
        @mock_logger.stubs(:warn)
        filter = [
          nil,
          { key: "project_id", condition: "match", value: "2" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "project_id", match: { value: 2 } } ], result
      end

      should "warn with reason when filter item is nil" do
        @mock_logger.expects(:warn).with { |msg| msg.include?("nil") }
        @vector_tools.send(:create_filter, [ nil ])
      end

      should "skip item with unrecognized condition without raising" do
        @mock_logger.stubs(:warn)
        filter = [
          { key: "project_id", condition: "unknown", value: "1" },
          { key: "tracker_id", condition: "match", value: "3" }
        ]
        result = @vector_tools.send(:create_filter, filter)

        assert_equal [ { key: "tracker_id", match: { value: 3 } } ], result
      end

      should "warn with reason when condition is unrecognized" do
        @mock_logger.expects(:warn).with { |msg| msg.include?("condition") }
        @vector_tools.send(:create_filter, [ { key: "project_id", condition: "unknown", value: "1" } ])
      end

      context "skip logging (FR-004)" do
        should "warn with reason when key is nil (US2 AC1)" do
          @mock_logger.expects(:warn).with { |msg| msg.include?("key") }
          @vector_tools.send(:create_filter, [ { key: nil, condition: "match", value: "1" } ])
        end

        should "warn with reason when condition is nil (US2 AC2)" do
          @mock_logger.expects(:warn).with { |msg| msg.include?("condition") }
          @vector_tools.send(:create_filter, [ { key: "project_id", condition: nil, value: "1" } ])
        end

        should "warn with reason when value is nil (US2 AC3)" do
          @mock_logger.expects(:warn).with { |msg| msg.include?("value") }
          @vector_tools.send(:create_filter, [ { key: "project_id", condition: "match", value: nil } ])
        end
      end
    end

    context "#vector_db" do
      should "return IssueVectorDb for target issue" do
        RedmineAiHelper::Vector::IssueVectorDb.expects(:new).returns(:issue_db)
        @vector_tools.instance_variable_set(:@vector_db, nil)

        assert_equal :issue_db, @vector_tools.send(:vector_db, target: "issue")
      end

      should "return WikiVectorDb for target wiki" do
        RedmineAiHelper::Vector::WikiVectorDb.expects(:new).returns(:wiki_db)
        @vector_tools.instance_variable_set(:@vector_db, nil)

        assert_equal :wiki_db, @vector_tools.send(:vector_db, target: "wiki")
      end

      should "raise error for invalid target" do
        assert_raises(RuntimeError, "Invalid target: foo. Must be 'issue' or 'wiki'.") do
          @vector_tools.send(:vector_db, target: "foo")
        end
      end
    end

    should "vector_db_enabled? returns true if setting is enabled" do
      @setting.stubs(:vector_search_enabled).returns(true)

      assert_equal true, @vector_tools.send(:vector_db_enabled?)
    end

    should "vector_db_enabled? returns false if setting is disabled" do
      @setting.stubs(:vector_search_enabled).returns(false)

      assert_equal false, @vector_tools.send(:vector_db_enabled?)
    end

    context "#find_similar_issues" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)

        # Mock the IssueContentAnalyzer for hybrid query
        @mock_analyzer = mock("issue_content_analyzer")
        @mock_analyzer.stubs(:analyze).returns({
          summary: "Test summary",
          keywords: [ "keyword1", "keyword2" ]
        })
        RedmineAiHelper::Vector::IssueContentAnalyzer.stubs(:new).returns(@mock_analyzer)
      end

      should "raise error if vector search is not enabled" do
        @setting.stubs(:vector_search_enabled).returns(false)
        assert_raises(RuntimeError, "The vector search functionality is not enabled.") do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
        end
      end

      should "raise error if k is out of range" do
        assert_raises(RuntimeError, "limit must be between 1 and 50.") do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 0)
        end
        assert_raises(RuntimeError, "limit must be between 1 and 50.") do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 51)
        end
      end

      should "raise error if issue not found" do
        assert_raises(RuntimeError, "Issue not found with ID: 99999") do
          @vector_tools.find_similar_issues(issue_id: 99999, k: 10)
        end
      end

      should "raise error if issue not visible" do
        # Issue.find_by should return the issue, then visible? should return false
        Issue.stubs(:find_by).with(id: @issue.id).returns(@issue)
        @issue.stubs(:visible?).returns(false)
        assert_raises(RuntimeError, "Permission denied") do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
        end
      end

      should "raise error if vector search client not available" do
        @mock_db.stubs(:client).returns(false)
        assert_raises(RuntimeError, "Vector search is not enabled or configured") do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
        end
      end

      should "return similar issues successfully" do
        # Create another issue for similar results
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        # Mock vector search results
        mock_results = [
          {
            "payload" => {
              "issue_id" => @issue.id  # Current issue - should be filtered out
            },
            "score" => 1.0
          },
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 1, result.length
        assert_equal other_issue.id, result.first[:id]
        assert_in_delta(85.0, result.first[:similarity_score])
      end

      should "filter out issues from projects without ai_helper module" do
        # Issue 4 lives in project 2, a different project from the source issue's:
        # disabling the module here must not disable it for the source issue.
        other_issue = Issue.find(4)
        other_issue.project.disable_module!(:ai_helper)

        mock_results = [
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 0, result.length
      end

      should "filter out similar issues from projects where user lacks view_ai_helper permission" do
        other_issue = Issue.find(4) # project 2, not the source issue's project
        other_issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, other_issue.project).returns(false)

        mock_results = [
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.85
          }
        ]
        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 0, result.length
      end

      should "return similar issues from projects where user has view_ai_helper permission" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, other_issue.project).returns(true)

        mock_results = [
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.85
          }
        ]
        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 1, result.length
      end

      should "handle issues that cause generate_issue_data to fail" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        mock_results = [
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        # Mock generate_issue_data to raise an error
        @vector_tools.stubs(:generate_issue_data).raises(NoMethodError.new("undefined method `id' for nil:NilClass"))

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        # Should return empty array when generate_issue_data fails
        assert_equal 0, result.length
      end

      should "return empty array when no results from vector search" do
        @mock_db.expects(:similarity_search).returns([])

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 0, result.length
      end

      should "handle nil results from vector search" do
        @mock_db.expects(:similarity_search).returns(nil)

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 0, result.length
      end
    end

    context "#find_similar_issues with scope" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)

        @mock_analyzer = mock("issue_content_analyzer")
        @mock_analyzer.stubs(:analyze).returns({
          summary: "Test summary",
          keywords: [ "keyword1", "keyword2" ]
        })
        RedmineAiHelper::Vector::IssueContentAnalyzer.stubs(:new).returns(@mock_analyzer)
      end

      should "pass scope filter to similarity_search for scope current" do
        User.current.stubs(:allowed_to?).returns(true)
        @mock_db.expects(:similarity_search).with { |args|
          args[:filter] == { must: [ { key: "project_id", match: { value: @issue.project.id } } ] }
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10, scope: "current", project: @issue.project)
      end

      should "pass scope filter to similarity_search for scope with_subprojects" do
        @issue.project.descendants.active.each { |p| p.enable_module!(:ai_helper) }
        User.current.stubs(:allowed_to?).returns(true)

        @mock_db.expects(:similarity_search).with { |args|
          args[:filter].key?(:should) || args[:filter].key?(:must)
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10, scope: "with_subprojects", project: @issue.project)
      end

      should "pass scope filter to similarity_search for scope all" do
        Project.active.each { |p| p.enable_module!(:ai_helper) }
        User.current.stubs(:allowed_to?).returns(true)

        @mock_db.expects(:similarity_search).with { |args|
          args[:filter].key?(:should)
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10, scope: "all", project: @issue.project)
      end

      should "default to with_subprojects scope when scope not specified" do
        @issue.project.descendants.active.each { |p| p.enable_module!(:ai_helper) }
        User.current.stubs(:allowed_to?).returns(true)

        expected_ids = [ @issue.project.id ] + @issue.project.descendants.active.pluck(:id)
        @mock_db.expects(:similarity_search).with { |args|
          filter = args[:filter]
          if expected_ids.length == 1
            filter[:must].first[:match][:value] == expected_ids.first
          else
            filter_ids = filter[:should].map { |f| f[:match][:value] }
            expected_ids.all? { |id| filter_ids.include?(id) }
          end
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
      end
    end

    context "find_similar_issues with hybrid query" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)

        @mock_analyzer = mock("issue_content_analyzer")
        @analysis_result = {
          summary: "Test issue about login functionality",
          keywords: [ "authentication", "login", "session" ]
        }
      end

      should "perform similarity search with hybrid query" do
        # Mock the IssueContentAnalyzer to return analysis result
        RedmineAiHelper::Vector::IssueContentAnalyzer.expects(:new).returns(@mock_analyzer)
        @mock_analyzer.expects(:analyze).with(@issue, viewer: User.current).returns(@analysis_result)

        # Expect the query to be in hybrid format (Summary + Keywords + Title)
        expected_query_pattern = /Summary:.*Keywords:.*Title:/m
        @mock_db.expects(:similarity_search).with { |args|
          args[:question].match?(expected_query_pattern) && args[:k] == 10
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
      end

      should "include summary and keywords in query" do
        # Mock the IssueContentAnalyzer
        RedmineAiHelper::Vector::IssueContentAnalyzer.expects(:new).returns(@mock_analyzer)
        @mock_analyzer.expects(:analyze).with(@issue, viewer: User.current).returns(@analysis_result)

        # Capture the query passed to similarity_search
        captured_query = nil
        @mock_db.expects(:similarity_search).with { |args|
          captured_query = args[:question]
          true
        }.returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        # Verify the query contains summary, keywords, and title
        assert_includes captured_query, "Summary: Test issue about login functionality",
               "Query should include the summary"
        assert_includes captured_query, "Keywords: authentication, login, session",
               "Query should include the keywords"
        assert_includes captured_query, "Title: #{@issue.subject}",
               "Query should include the issue title"
      end

      should "raise the analyzer error instead of searching with the raw query" do
        # LLM API and network errors are handled inside IssueContentAnalyzer#analyze,
        # so anything it raises (e.g. an invalid attachment) must surface.
        mock_analyzer_that_fails = mock("failing_analyzer")
        RedmineAiHelper::Vector::IssueContentAnalyzer.expects(:new).returns(mock_analyzer_that_fails)
        mock_analyzer_that_fails.expects(:analyze).with(@issue, viewer: User.current).raises(EncodingError.new("attachment #9 is not valid UTF-8"))
        @mock_db.expects(:similarity_search).never

        assert_raises(EncodingError) { @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10) }
      end
    end

    context "find_similar_issues journal note order" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_db.stubs(:similarity_search).returns([])
        @setting.stubs(:attachment_send_enabled?).returns(true)
        @setting.stubs(:attachment_max_size_mb).returns(1)
        @mock_logger.stubs(:warn)
      end

      should "pass journal notes to the analysis prompt oldest first" do
        mock_provider = mock("llm_provider")
        mock_provider.stubs(:supports_structured_output?).returns(false)
        RedmineAiHelper::LlmProvider.stubs(:get_llm_provider).returns(mock_provider)

        base = Time.utc(2026, 1, 1, 12, 0, 0)
        create_journal_note(@issue, "VJORD-C newest note", base)
        create_journal_note(@issue, "VJORD-B middle note", base - 1.day)
        create_journal_note(@issue, "VJORD-A oldest note", base - 2.days)

        captured = capture_issue_content_analysis_prompt

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal [ "VJORD-A", "VJORD-B", "VJORD-C" ], captured[:prompt].scan(/VJORD-[A-Z]/)
      end
    end

    context "private notes for a member without view_private_notes" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        @member, = create_project_member([], project: @issue.project)
        User.current = User.find(@member.id)
        @other_issue = Issue.find(2)
        @other_issue.update_columns(project_id: @issue.project_id)
        create_issue_note(@issue, "VPRIV-QUERY foreign", user: User.find(2), private_notes: true)
        create_issue_note(@issue, "VPRIV-QUERY own", user: @member, private_notes: true)
        create_issue_note(@other_issue, "VPRIV-RESULT foreign", user: User.find(2), private_notes: true)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @setting.stubs(:attachment_send_enabled?).returns(true)
        @setting.stubs(:attachment_max_size_mb).returns(1)
        @mock_logger.stubs(:warn)
      end

      should "build the similarity query without another user's private note" do
        mock_provider = mock("llm_provider")
        mock_provider.stubs(:supports_structured_output?).returns(false)
        RedmineAiHelper::LlmProvider.stubs(:get_llm_provider).returns(mock_provider)
        captured = capture_issue_content_analysis_prompt
        @mock_db.stubs(:similarity_search).returns([])

        @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_includes captured[:prompt], "VPRIV-QUERY own"
        assert_not_includes captured[:prompt], "VPRIV-QUERY foreign"
      end

      should "return similar issue data without another user's private note" do
        RedmineAiHelper::Vector::IssueContentAnalyzer.stubs(:new).returns(stub(analyze: { summary: "s", keywords: [] }))
        @mock_db.stubs(:similarity_search).returns([ { "payload" => { "issue_id" => @other_issue.id }, "score" => 0.9 } ])

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal([ @other_issue.id ], result.map { |r| r[:id] })
        assert_not_includes result.to_json, "VPRIV-RESULT"
      end
    end

    context "ask_with_filter permission check with all_projects_scope" do
      setup do
        User.current = User.find(2)
      end

      should "exclude issues from a module-disabled, visible project when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        issue = Issue.find(1)
        issue.project.disable_module!(:ai_helper)
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "issue_id" => issue.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")

        assert_equal 0, result.length
      end

      should "include issues from a module-disabled, visible project when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        issue = Issue.find(1)
        issue.project.disable_module!(:ai_helper)
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "issue_id" => issue.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")

        assert_equal 1, result.length
      end

      should "exclude wiki pages from a module-disabled, visible project when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        wiki = WikiPage.find(1)
        wiki.project.disable_module!(:ai_helper)
        @vector_tools.stubs(:vector_db).with(target: "wiki").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "wiki_id" => wiki.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "wiki")

        assert_equal 0, result.length
      end

      should "include wiki pages from a module-disabled, visible project when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        wiki = WikiPage.find(1)
        wiki.project.disable_module!(:ai_helper)
        @vector_tools.stubs(:vector_db).with(target: "wiki").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "wiki_id" => wiki.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "wiki")

        assert_equal 1, result.length
      end

      should "exclude issues from a private project the user is not a member of when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        private_project = Project.create!(name: "Vector Private 3 #{Time.now.to_i}#{rand(10000)}", identifier: "vector-private-3-#{Time.now.to_i}#{rand(10000)}", is_public: false)
        tracker = Issue.find(1).tracker
        private_project.trackers << tracker unless private_project.trackers.include?(tracker)
        private_issue = Issue.create!(
          project: private_project, tracker: tracker, subject: "Private Non Member Vector Issue",
          author: User.find(1), status: IssueStatus.first, priority: IssuePriority.first
        )
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.expects(:ask_with_filter).returns([ { "issue_id" => private_issue.id } ])

        result = @vector_tools.ask_with_filter(query: "foo", k: 10, filter: {}, target: "issue")

        assert_equal 0, result.length
      ensure
        private_issue&.destroy
        private_project&.destroy
      end
    end

    context "#find_similar_issues permission check with all_projects_scope" do
      setup do
        @issue = Issue.find(1)
        @issue.project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)

        @mock_analyzer = mock("issue_content_analyzer")
        @mock_analyzer.stubs(:analyze).returns({ summary: "Test summary", keywords: [ "keyword1" ] })
        RedmineAiHelper::Vector::IssueContentAnalyzer.stubs(:new).returns(@mock_analyzer)
      end

      should "exclude similar issues from a module-disabled, visible project when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        other_issue = Issue.find(4) # project 2, not the source issue's project
        other_issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).returns([ { "payload" => { "issue_id" => other_issue.id }, "score" => 0.85 } ])

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 0, result.length
      end

      should "include similar issues from a module-disabled, visible project when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        other_issue = Issue.find(4) # project 2, not the source issue's project
        other_issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).returns([ { "payload" => { "issue_id" => other_issue.id }, "score" => 0.85 } ])

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal 1, result.length
      end

      # The source issue's own text becomes the embedding query, so it must be gated
      # by the data-access scope too, not only by Issue#visible?.
      should "reject a source issue from a module-disabled project when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        @issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).never

        assert_raises(RuntimeError) do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
        end
      end

      should "not build an embedding query for a source issue outside the data-access scope" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        @issue.project.disable_module!(:ai_helper)
        @vector_tools.expects(:build_hybrid_query).never

        assert_raises(RuntimeError) do
          @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)
        end
      end

      should "accept a source issue from a module-disabled, visible project when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        @issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).returns([])

        result = @vector_tools.find_similar_issues(issue_id: @issue.id, k: 10)

        assert_equal [], result
      end
    end

    context "#find_similar_issues_by_content permission check with all_projects_scope" do
      setup do
        @project = Project.find(1)
        @project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)
        @vector_tools.instance_variable_set(:@project, @project)
      end

      should "exclude issues by content from a module-disabled, visible project when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        other_issue = Issue.find(2)
        other_issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).returns([ { "payload" => { "issue_id" => other_issue.id }, "score" => 0.85 } ])

        result = @vector_tools.find_similar_issues_by_content(subject: "Test", description: "Test", k: 10)

        assert_equal 0, result.length
      end

      should "include issues by content from a module-disabled, visible project when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        other_issue = Issue.find(2)
        other_issue.project.disable_module!(:ai_helper)
        @mock_db.expects(:similarity_search).returns([ { "payload" => { "issue_id" => other_issue.id }, "score" => 0.85 } ])

        result = @vector_tools.find_similar_issues_by_content(subject: "Test", description: "Test", k: 10)

        assert_equal 1, result.length
      end
    end

    context "#collect_permitted_project_ids" do
      setup do
        @project = Project.find(1)
        @project.enable_module!(:ai_helper)
        @user = User.find(2) # jsmith: member of project 1 (role 1) and project 2 (role 2)
        @previous_user = User.current
        User.current = @user
        Role.find(1).add_permission!(:view_ai_helper)
        Role.find(2).add_permission!(:view_ai_helper)
      end

      teardown do
        User.current = @previous_user
      end

      should "return only current project id for scope current" do
        result = @vector_tools.send(:collect_permitted_project_ids, "current", @project)

        assert_equal [ @project.id ], result
      end

      should "return empty array when the project is not accessible for scope current" do
        Role.find(1).remove_permission!(:view_ai_helper)
        result = @vector_tools.send(:collect_permitted_project_ids, "current", @project)

        assert_equal [], result
      end

      should "return accessible project and subproject ids for scope with_subprojects" do
        # Public subprojects 3 and 4: add jsmith memberships (role 1 holds view_ai_helper)
        # so the module-enabled projects pass both visibility and permission checks.
        [ 3, 4 ].each do |pid|
          Project.find(pid).enable_module!(:ai_helper)
          Member.create!(user: @user, project: Project.find(pid), roles: [ Role.find(1) ])
        end

        result = @vector_tools.send(:collect_permitted_project_ids, "with_subprojects", @project)

        assert_includes result, @project.id
        assert_includes result, Project.find(3).id
        assert_includes result, Project.find(4).id
      end

      should "exclude subprojects where the member role lacks view_ai_helper" do
        subproject = Project.find(3)
        subproject.enable_module!(:ai_helper)
        no_ai_helper_role = Role.create!(name: "Vector No AI Helper", permissions: [ :view_project, :view_issues ])
        Member.create!(user: @user, project: subproject, roles: [ no_ai_helper_role ])

        result = @vector_tools.send(:collect_permitted_project_ids, "with_subprojects", @project)

        assert_includes result, @project.id
        assert_not_includes result, subproject.id
      end

      should "exclude private projects the user is not a member of from scope all even when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        private_project = Project.create!(name: "Vector Private #{Time.now.to_i}#{rand(10000)}", identifier: "vector-private-#{Time.now.to_i}#{rand(10000)}", is_public: false)

        result = @vector_tools.send(:collect_permitted_project_ids, "all", @project)

        assert_includes result, @project.id
        assert_includes result, Project.find(3).id
        assert_not_includes result, private_project.id
      ensure
        private_project&.destroy
      end

      should "include module-disabled visible projects for scope all when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        Project.find(3).disable_module!(:ai_helper)

        result = @vector_tools.send(:collect_permitted_project_ids, "all", @project)

        assert_includes result, Project.find(3).id
      end

      should "exclude module-disabled projects for scope all when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        Project.find(3).disable_module!(:ai_helper)

        result = @vector_tools.send(:collect_permitted_project_ids, "all", @project)

        assert_not_includes result, Project.find(3).id
      end

      should "include closed projects for scope all when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        closed = Project.find(3)
        closed.update_column(:status, Project::STATUS_CLOSED)

        # Closed projects are registered in the vector DB when all_projects_scope
        # is ON (VECTOR_SCOPE_PROJECT_STATUSES), so the scope candidate set must
        # include them too.
        result = @vector_tools.send(:collect_permitted_project_ids, "all", @project)

        assert_includes result, closed.id
      ensure
        closed&.update_column(:status, Project::STATUS_ACTIVE)
      end

      should "include closed subprojects for scope with_subprojects when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        subproject = Project.find(3)
        subproject.update_column(:status, Project::STATUS_CLOSED)

        result = @vector_tools.send(:collect_permitted_project_ids, "with_subprojects", @project)

        assert_includes result, subproject.id
      ensure
        subproject&.update_column(:status, Project::STATUS_ACTIVE)
      end

      should "exclude closed projects for scope all when all_projects_scope is OFF" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(false)
        closed = Project.find(3)
        closed.enable_module!(:ai_helper)
        closed.update_column(:status, Project::STATUS_CLOSED)

        # Legacy scope keeps the active-only candidate set (unchanged behavior).
        result = @vector_tools.send(:collect_permitted_project_ids, "all", @project)

        assert_not_includes result, closed.id
      ensure
        closed&.update_column(:status, Project::STATUS_ACTIVE)
      end

      should "raise ArgumentError for invalid scope" do
        assert_raises(ArgumentError) do
          @vector_tools.send(:collect_permitted_project_ids, "invalid", @project)
        end
      end
    end

    context "#build_scope_filter" do
      setup do
        @project = Project.find(1)
        @project.enable_module!(:ai_helper)
        @user = User.find(2) # jsmith
        @previous_user = User.current
        User.current = @user
        Role.find(1).add_permission!(:view_ai_helper)
      end

      teardown do
        User.current = @previous_user
      end

      should "return must filter with single project id for scope current" do
        result = @vector_tools.send(:build_scope_filter, "current", @project)
        expected = {
          must: [
            { key: "project_id", match: { value: @project.id } }
          ]
        }

        assert_equal expected, result
      end

      should "return nil when the project is not permitted for scope current" do
        Role.find(1).remove_permission!(:view_ai_helper)
        result = @vector_tools.send(:build_scope_filter, "current", @project)

        assert_nil result
      end

      should "return should filter with accessible subproject ids for scope with_subprojects" do
        [ 3, 4 ].each do |pid|
          Project.find(pid).enable_module!(:ai_helper)
          Member.create!(user: @user, project: Project.find(pid), roles: [ Role.find(1) ])
        end

        result = @vector_tools.send(:build_scope_filter, "with_subprojects", @project)

        assert result.key?(:should)
        result_ids = result[:should].map { |f| f[:match][:value] }

        [ @project.id, 3, 4 ].each { |id| assert_includes result_ids, id }
      end

      should "exclude private non-member projects from scope all even when all_projects_scope is ON" do
        AiHelperSetting.stubs(:all_projects_scope?).returns(true)
        Project.find(3).enable_module!(:ai_helper)
        Member.create!(user: @user, project: Project.find(3), roles: [ Role.find(1) ])
        private_project = Project.create!(name: "Vector Private 2 #{Time.now.to_i}#{rand(10000)}", identifier: "vector-private-2-#{Time.now.to_i}#{rand(10000)}", is_public: false)

        result = @vector_tools.send(:build_scope_filter, "all", @project)

        assert result.key?(:should)
        result_ids = result[:should].map { |f| f[:match][:value] }

        assert_includes result_ids, Project.find(3).id
        assert_not_includes result_ids, private_project.id
      ensure
        private_project&.destroy
      end

      should "return nil for scope all when no project is permitted" do
        Role.find(1).remove_permission!(:view_ai_helper)
        Role.find(2).remove_permission!(:view_ai_helper)

        result = @vector_tools.send(:build_scope_filter, "all", @project)

        assert_nil result
      end

      should "raise ArgumentError for invalid scope" do
        assert_raises(ArgumentError) do
          @vector_tools.send(:build_scope_filter, "invalid", @project)
        end
      end
    end

    context "#find_similar_issues_by_content" do
      setup do
        @project = Project.find(1)
        @project.enable_module!(:ai_helper)
        User.current = User.find(1)
        @mock_db = mock("vector_db")
        @vector_tools.stubs(:vector_db).with(target: "issue").returns(@mock_db)
        @mock_db.stubs(:client).returns(true)
        @mock_logger.stubs(:warn)
        @vector_tools.instance_variable_set(:@project, @project)
      end

      should "raise error if vector search is not enabled" do
        @setting.stubs(:vector_search_enabled).returns(false)
        assert_raises(RuntimeError, "Vector search is not enabled") do
          @vector_tools.find_similar_issues_by_content(subject: "Test subject", description: "Test description", k: 10)
        end
      end

      should "raise error if k is out of range" do
        assert_raises(RuntimeError, "Limit must be between 1 and 50") do
          @vector_tools.find_similar_issues_by_content(subject: "Test", description: "Test", k: 0)
        end
        assert_raises(RuntimeError, "Limit must be between 1 and 50") do
          @vector_tools.find_similar_issues_by_content(subject: "Test", description: "Test", k: 51)
        end
      end

      should "raise error if vector search client not available" do
        @mock_db.stubs(:client).returns(false)
        assert_raises(RuntimeError, "Vector search is not enabled or configured") do
          @vector_tools.find_similar_issues_by_content(subject: "Test", description: "Test", k: 10)
        end
      end

      should "return similar issues successfully" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        mock_results = [
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test subject",
          description: "Test description",
          k: 10
        )

        assert_equal 1, result.length
        assert_equal other_issue.id, result.first[:id]
        assert_in_delta(85.0, result.first[:similarity_score])
      end

      should "build content query correctly" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        expected_query_pattern = /Title:.*Test subject.*Description:.*Test description/m
        @mock_db.expects(:similarity_search).with { |args|
          args[:question].match?(expected_query_pattern) && args[:k] == 10
        }.returns([])

        @vector_tools.find_similar_issues_by_content(
          subject: "Test subject",
          description: "Test description",
          k: 10
        )
      end

      should "filter out issues from projects without ai_helper module" do
        other_issue = Issue.find(2)
        other_issue.project.disable_module!(:ai_helper)

        mock_results = [
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 0, result.length
      end

      should "filter out issues by content from projects where user lacks view_ai_helper permission" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, other_issue.project).returns(false)

        mock_results = [
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.85
          }
        ]
        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 0, result.length
      end

      should "return issues by content from projects where user has view_ai_helper permission" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)
        User.current.stubs(:allowed_to?).returns(true)
        User.current.stubs(:allowed_to?).with(:view_ai_helper, other_issue.project).returns(true)

        mock_results = [
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.85
          }
        ]
        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 1, result.length
      end

      should "filter out issues that are not visible" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)
        Issue.any_instance.stubs(:visible?).returns(false)

        mock_results = [
          {
            "payload" => {
              "issue_id" => other_issue.id
            },
            "score" => 0.85
          }
        ]

        @mock_db.expects(:similarity_search).returns(mock_results)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 0, result.length
      end

      should "return empty array when no results from vector search" do
        @mock_db.expects(:similarity_search).returns([])

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 0, result.length
      end

      should "handle nil results from vector search" do
        @mock_db.expects(:similarity_search).returns(nil)

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test",
          description: "Test",
          k: 10
        )

        assert_equal 0, result.length
      end

      should "work with only subject provided" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        @mock_db.expects(:similarity_search).with { |args|
          args[:question].include?("Title: Test subject") && args[:k] == 10
        }.returns([
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.75
          }
        ])

        result = @vector_tools.find_similar_issues_by_content(
          subject: "Test subject",
          description: "",
          k: 10
        )

        assert_equal 1, result.length
      end

      should "work with only description provided" do
        other_issue = Issue.find(2)
        other_issue.project.enable_module!(:ai_helper)

        @mock_db.expects(:similarity_search).with { |args|
          args[:question].include?("Description: Test description") && args[:k] == 10
        }.returns([
          {
            "payload" => { "issue_id" => other_issue.id },
            "score" => 0.75
          }
        ])

        result = @vector_tools.find_similar_issues_by_content(
          subject: "",
          description: "Test description",
          k: 10
        )

        assert_equal 1, result.length
      end
    end
  end
end
