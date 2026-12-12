require File.expand_path("../../../test_helper", __FILE__)

class RedmineAiHelper::Vector::IssueContentAnalyzerTest < ActiveSupport::TestCase
  include RedmineAiHelper::TestSupport::ConnectionErrors
  fixtures :projects, :issues, :issue_statuses, :trackers, :enumerations, :users, :journals, :members, :member_roles, :roles, :enabled_modules

  def prompt_for(viewer)
    @analyzer.send(:build_prompt, @issue.reload, "Output JSON.", viewer: viewer)
  end

  context "IssueContentAnalyzer" do
    setup do
      @issue = Issue.find(1)
      @mock_llm_provider = mock("llm_provider")
      @mock_llm_provider.stubs(:model_name).returns("gpt-4")
      @mock_llm_provider.stubs(:create_chat)
      @mock_llm_provider.stubs(:supports_structured_output?).returns(false)
      @mock_logger = mock("logger")
      @mock_logger.stubs(:debug)
      @mock_logger.stubs(:info)
      @mock_logger.stubs(:warn)
      @mock_logger.stubs(:error)
    end

    context "#analyze" do
      should "analyze issue and return summary and keywords" do
        valid_response = {
          "summary" => "This issue is about a bug in the login system. The user cannot log in due to a session timeout error.",
          "keywords" => [ "login", "session timeout", "authentication", "bug" ]
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(valid_response)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_predicate result[:summary], :present?
        assert_kind_of Array, result[:keywords]
        assert_equal 4, result[:keywords].length
        assert_includes result[:keywords], "login"
        assert_includes result[:keywords], "session timeout"
      end

      should "parse valid JSON response from LLM" do
        valid_json = {
          "summary" => "A test summary for the issue.",
          "keywords" => [ "keyword1", "keyword2", "keyword3" ]
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(valid_json)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "A test summary for the issue.", result[:summary]
        assert_equal [ "keyword1", "keyword2", "keyword3" ], result[:keywords]
      end

      should "parse JSON wrapped in markdown code block" do
        json_data = {
          "summary" => "This is a summary extracted from markdown.",
          "keywords" => [ "markdown", "code block", "json" ]
        }
        json_in_code_block = <<~RESPONSE
          Here is the analysis:

          ```json
          #{json_data.to_json}
          ```

          Let me know if you need more details.
        RESPONSE

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(json_in_code_block)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "This is a summary extracted from markdown.", result[:summary]
        assert_equal [ "markdown", "code block", "json" ], result[:keywords]
      end

      should "return empty result when LLM call fails" do
        [ RubyLLM::ServerError.new("API error"), build_connection_error(:refused), build_connection_error(:read_timeout) ].each do |error|
          analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
          analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
          analyzer.stubs(:call_llm).raises(error)

          result = analyzer.analyze(@issue, viewer: nil)

          assert_equal "", result[:summary], "for #{error.class}"
          assert_equal [], result[:keywords], "for #{error.class}"
        end
      end

      should "raise a Faraday error that RubyLLM 2.2 never lets through" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).raises(Faraday::ConnectionFailed.new("raw"))

        assert_raises(Faraday::ConnectionFailed) { analyzer.analyze(@issue, viewer: nil) }
      end

      should "raise errors from the LLM call that are not API or network errors" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).raises(RubyLLM::ConfigurationError.new("missing API key"))

        assert_raises(RubyLLM::ConfigurationError) { analyzer.analyze(@issue, viewer: nil) }
      end

      should "raise errors from reading the attachments instead of returning an empty result" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).raises(EncodingError.new("attachment #9 is not valid UTF-8"))
        analyzer.expects(:call_llm).never

        assert_raises(EncodingError) { analyzer.analyze(@issue, viewer: nil) }
      end

      should "return empty result when response is not valid JSON" do
        invalid_response = "This is not JSON, just plain text response from the LLM."

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(invalid_response)
        RedmineAiHelper::Util::StructuredOutputHelper.stubs(:parse).raises(StandardError.new("Failed to parse JSON"))

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "", result[:summary]
        assert_equal [], result[:keywords]
      end

      should "return empty result when JSON is missing required fields" do
        incomplete_json = {
          "other_field" => "some value"
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(incomplete_json)

        result = analyzer.analyze(@issue, viewer: nil)

        # Should still return a valid structure with empty/default values
        assert_equal "", result[:summary]
        assert_equal [], result[:keywords]
      end

      should "handle empty keywords array in response" do
        response_data = {
          "summary" => "A summary without keywords.",
          "keywords" => []
        }

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(response_data.to_json)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "A summary without keywords.", result[:summary]
        assert_equal [], result[:keywords]
      end

      should "fall back to empty_result when summary is null (type violation)" do
        response_data = {
          "summary" => nil,
          "keywords" => [ "keyword1" ]
        }

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(response_data.to_json)

        result = analyzer.analyze(@issue, viewer: nil)

        # null summary is a schema type violation; regeneration fails, so the
        # existing StandardError rescue returns empty_result (research R7).
        assert_equal "", result[:summary]
        assert_equal [], result[:keywords]
      end

      should "conform a schema-deviant response (undeclared keys stripped)" do
        # Response contains an undeclared key plus the required fields
        deviant_response = {
          "summary" => "Conformed summary.",
          "keywords" => [ "kw1", "kw2" ],
          "undeclared_extra" => "should be removed"
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(deviant_response)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Conformed summary.", result[:summary]
        assert_equal [ "kw1", "kw2" ], result[:keywords]
      end
    end

    context "#build_prompt" do
      should "build prompt with issue data" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_kind_of String, prompt, "Prompt should be a string"
        assert_includes prompt, @issue.subject, "Prompt should contain issue subject"
      end

      should "include issue description in prompt" do
        @issue.description = "This is a detailed description of the bug."
        @issue.save!

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_includes prompt, @issue.description, "Prompt should contain issue description"
      end

      should "include journal notes in prompt when present" do
        journal = Journal.new(
          journalized: @issue,
          user: User.find(1),
          notes: "This is a comment on the issue."
        )
        journal.save!

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_includes prompt, "This is a comment on the issue.", "Prompt should contain journal notes"
      end

      should "handle issue with no description" do
        @issue.description = nil
        @issue.save!

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_kind_of String, prompt, "Prompt should still be a string"
        assert_includes prompt, @issue.subject, "Prompt should contain issue subject"
      end

      should "handle issue with no journals" do
        @issue.journals.destroy_all

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_kind_of String, prompt, "Prompt should still be a string"
      end

      should "include format instructions in prompt" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        prompt = analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_includes prompt, "Output JSON with summary and keywords fields.", "Prompt should contain format instructions"
      end
    end

    context "journal note order in #build_prompt" do
      setup do
        @base_time = Time.utc(2026, 1, 1, 12, 0, 0)
        @analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        @analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
      end

      teardown do
        if sqlite_adapter?
          ActiveRecord::Base.connection.execute("PRAGMA reverse_unordered_selects = OFF")
        end
      end

      should "order notes oldest first in the prompt when they were created newest first" do
        create_note("VJORD-C newest note", @base_time)
        create_note("VJORD-B middle note", @base_time - 1.day)
        create_note("VJORD-A oldest note", @base_time - 2.days)

        prompt = @analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_equal [ "VJORD-A", "VJORD-B", "VJORD-C" ], prompt.scan(/VJORD-[A-Z]/)
      end

      should "order notes with equal created_on by ascending id" do
        reverse_unordered_reads!
        lower = create_note("VJORD-LOW first note", @base_time)
        higher = create_note("VJORD-HIGH second note", @base_time)
        assert_operator lower.id, :<, higher.id, "precondition: the first inserted journal must have the lower id"

        queries = []
        subscriber = ->(*, payload) { queries << payload[:sql] }
        prompt = ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
          @analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)
        end

        assert_equal [ "VJORD-LOW", "VJORD-HIGH" ], prompt.scan(/VJORD-(?:LOW|HIGH)/)
        # Row order alone cannot prove the tie-break (SQLite returns equal keys in id order),
        # so the generated ORDER BY clause is asserted as well.
        journal_queries = queries.select { |q| q.include?('FROM "journals"') && q.include?("ORDER BY") }
        assert_not_empty journal_queries, "the journals query must be found"
        assert journal_queries.all? { |q| q =~ /ORDER BY "journals"\."created_on" ASC, "journals"\."id" ASC/ },
          "journals must be ordered by created_on then id: #{journal_queries.inspect}"
      end

      should "exclude a journal without notes and order the remaining notes oldest first" do
        create_note("VJORD-B last real note", @base_time)
        create_note("", @base_time - 1.day)
        create_note("VJORD-A first real note", @base_time - 2.days)

        prompt = @analyzer.send(:build_prompt, @issue, "Output JSON with summary and keywords fields.", viewer: nil)

        assert_includes prompt, '"VJORD-A first real note","VJORD-B last real note"'
        assert_not_includes prompt, '""', "a journal without notes must not reach the prompt"
      end
    end

    context "viewer" do
      setup do
        @analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        @analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        @base_time = Time.utc(2026, 1, 1, 12, 0, 0)
        @other = User.find(2)
        @viewer, @role = create_project_member([], project: @issue.project)
        @issue.journals.destroy_all
        create_issue_note(@issue, "VVIEW-FOREIGN private", user: @other, private_notes: true)
        create_issue_note(@issue, "VVIEW-OWN private", user: @viewer, private_notes: true)
        create_issue_note(@issue, "VVIEW-PUBLIC note", user: @other)
      end

      should "drop every private note when the viewer is nil" do
        prompt = prompt_for(nil)
        assert_includes prompt, "VVIEW-PUBLIC"
        assert_not_includes prompt, "VVIEW-FOREIGN"
        assert_not_includes prompt, "VVIEW-OWN"
      end

      should "keep the viewer's own private note and drop others' for a User" do
        prompt = prompt_for(User.find(@viewer.id))
        assert_includes prompt, "VVIEW-OWN"
        assert_includes prompt, "VVIEW-PUBLIC"
        assert_not_includes prompt, "VVIEW-FOREIGN"
      end

      should "keep others' private notes for a User with view_private_notes" do
        @role.add_permission!(:view_private_notes)
        assert_includes prompt_for(User.find(@viewer.id)), "VVIEW-FOREIGN"
      end

      should "order a User's notes oldest first" do
        @issue.journals.destroy_all
        create_journal_note(@issue, "VVORD-B later", @base_time)
        create_journal_note(@issue, "VVORD-A earlier", @base_time - 1.day)
        assert_equal [ "VVORD-A", "VVORD-B" ], prompt_for(@other).scan(/VVORD-[A-Z]/)
      end

      should "raise ArgumentError for a viewer of another type before any LLM call" do
        @analyzer.expects(:call_llm).never
        assert_raises(ArgumentError) { @analyzer.analyze(@issue, viewer: "admin") }
      end

      should "raise ArgumentError when the viewer keyword is omitted" do
        assert_raises(ArgumentError) { @analyzer.analyze(@issue) }
      end
    end

    context "#initialize" do
      should "use provided LLM provider" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)

        assert_equal @mock_llm_provider, analyzer.instance_variable_get(:@llm_provider)
      end

      should "create default LLM provider when not provided" do
        mock_provider = mock("llm_provider")
        RedmineAiHelper::LlmProvider.stubs(:get_llm_provider).returns(mock_provider)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new

        assert_equal mock_provider, analyzer.instance_variable_get(:@llm_provider)
      end
    end

    context "JSON_SCHEMA" do
      should "use correct JSON schema" do
        schema = RedmineAiHelper::Vector::IssueContentAnalyzer::JSON_SCHEMA

        assert_equal "object", schema[:type]
        assert schema[:properties].key?(:summary)
        assert schema[:properties].key?(:keywords)
        assert_equal "string", schema[:properties][:summary][:type]
        assert_equal "array", schema[:properties][:keywords][:type]
        assert_includes schema[:required], "summary"
        assert_includes schema[:required], "keywords"
      end
    end

    context "edge cases" do
      should "handle very long issue content" do
        long_description = "A" * 10000
        @issue.description = long_description
        @issue.save!

        valid_response = {
          "summary" => "Summary of long content.",
          "keywords" => [ "long", "content" ]
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(valid_response)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Summary of long content.", result[:summary]
        assert_equal [ "long", "content" ], result[:keywords]
      end

      should "handle issue with special characters in content" do
        @issue.subject = "Bug with special chars: <>\"'&"
        @issue.description = "Description with unicode: \u3042\u3044\u3046"
        @issue.save!

        valid_response = {
          "summary" => "Summary with special characters.",
          "keywords" => [ "unicode", "special chars" ]
        }.to_json

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(valid_response)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Summary with special characters.", result[:summary]
      end

      should "handle JSON response with extra whitespace" do
        response_data = {
          "summary" => "Summary with whitespace.",
          "keywords" => [ "test" ]
        }
        response_with_whitespace = "  \n  " + response_data.to_json + "  \n  "

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(response_with_whitespace)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Summary with whitespace.", result[:summary]
        assert_equal [ "test" ], result[:keywords]
      end

      should "handle malformed JSON in markdown code block" do
        malformed_json_in_block = <<~RESPONSE
          ```json
          { "summary": "unclosed string, "keywords": [] }
          ```
        RESPONSE

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(malformed_json_in_block)
        RedmineAiHelper::Util::StructuredOutputHelper.stubs(:parse).raises(StandardError.new("Failed to parse JSON"))

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "", result[:summary]
        assert_equal [], result[:keywords]
      end

      should "handle response with multiple JSON blocks and use first valid one" do
        first_block_data = {
          "summary" => "First block summary.",
          "keywords" => [ "first" ]
        }
        multiple_json_blocks = <<~RESPONSE
          ```json
          #{first_block_data.to_json}
          ```

          Some text in between.

          ```json
          {
            "summary": "Second block summary.",
            "keywords": ["second"]
          }
          ```
        RESPONSE

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:call_llm).returns(multiple_json_blocks)

        result = analyzer.analyze(@issue, viewer: nil)

        # Should use the first valid JSON block
        assert_equal "First block summary.", result[:summary]
        assert_equal [ "first" ], result[:keywords]
      end
    end

    context "analyze with attachments" do
      setup do
        @mock_attachment = mock("attachment")
        @mock_attachment.stubs(:filename).returns("document.pdf")
        @mock_attachment.stubs(:diskfile).returns("/path/to/document.pdf")
        @mock_attachment.stubs(:filesize).returns(1.megabyte)
        @issue.stubs(:attachments).returns([ @mock_attachment ])
      end

      should "pass attachment file paths to call_llm via with: parameter" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).with(@issue).returns([ "/path/to/document.pdf" ])

        valid_response = { "summary" => "Summary with attachment.", "keywords" => [ "pdf" ] }.to_json

        # Verify that call_llm is called with with: containing the attachment path
        analyzer.expects(:call_llm).with(
          anything,
          with: [ "/path/to/document.pdf" ],
          schema: nil
        ).returns(valid_response)

        analyzer.analyze(@issue, viewer: nil)
      end

      should "retain with: attachments when regenerating after a schema violation" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).with(@issue).returns([ "/path/to/document.pdf" ])

        # null summary is a schema type violation, triggering one regeneration
        deviant_response = { "summary" => nil, "keywords" => [ "kw" ] }.to_json
        fixed_response = { "summary" => "Fixed.", "keywords" => [ "kw" ] }.to_json
        analyzer.expects(:call_llm).with(anything, with: [ "/path/to/document.pdf" ], schema: nil).returns(deviant_response)
        analyzer.expects(:call_llm).with(anything, with: [ "/path/to/document.pdf" ]).returns(fixed_response)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Fixed.", result[:summary]
        assert_equal [ "kw" ], result[:keywords]
      end

      should "pass nil when no attachments exist" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).with(@issue).returns([])

        valid_response = { "summary" => "Summary.", "keywords" => [ "word" ] }.to_json

        # Verify that call_llm is called with with: nil (presence of empty array is nil)
        analyzer.expects(:call_llm).with(
          anything,
          with: nil,
          schema: nil
        ).returns(valid_response)

        analyzer.analyze(@issue, viewer: nil)
      end

      should "pass nil when attachment_send is disabled" do
        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        AiHelperSetting.stubs(:attachment_send_enabled?).returns(false)

        valid_response = { "summary" => "Summary.", "keywords" => [ "word" ] }.to_json

        # Verify that call_llm is called with with: nil when attachment_send is disabled
        analyzer.expects(:call_llm).with(
          anything,
          with: nil,
          schema: nil
        ).returns(valid_response)

        analyzer.analyze(@issue, viewer: nil)
      end
    end

    context "native structured output (US2)" do
      setup do
        @mock_chat = mock("chat_instance")
        @mock_chat.stubs(:add_message)
        @mock_response = mock("response")
        @mock_response.stubs(:content).returns({ "summary" => "Native summary.", "keywords" => [ "native" ] }.to_json)
        @mock_chat.stubs(:ask).returns(@mock_response)
      end

      should "pass schema to create_chat when supports_structured_output? is true" do
        @mock_llm_provider.stubs(:supports_structured_output?).returns(true)
        @mock_llm_provider.expects(:create_chat).with(schema: anything).returns(@mock_chat)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).returns([])

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Native summary.", result[:summary]
      end

      should "not pass schema to create_chat when supports_structured_output? is false" do
        @mock_llm_provider.stubs(:supports_structured_output?).returns(false)
        @mock_llm_provider.expects(:create_chat).with { |opts = {}| !opts.key?(:schema) }.returns(@mock_chat)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).returns([])

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Native summary.", result[:summary]
      end

      should "omit format instructions from the prompt in native mode" do
        @mock_llm_provider.stubs(:supports_structured_output?).returns(true)
        @mock_llm_provider.stubs(:create_chat).returns(@mock_chat)
        RedmineAiHelper::Util::StructuredOutputHelper.expects(:get_format_instructions).never

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).returns([])
        analyzer.expects(:build_prompt).with(@issue, "", viewer: nil).returns("prompt")

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Native summary.", result[:summary]
      end

      should "include format instructions in the prompt in fallback mode" do
        @mock_llm_provider.stubs(:supports_structured_output?).returns(false)
        @mock_llm_provider.stubs(:create_chat).returns(@mock_chat)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).returns([])
        instructions = RedmineAiHelper::Util::StructuredOutputHelper.get_format_instructions(
          RedmineAiHelper::Vector::IssueContentAnalyzer::JSON_SCHEMA
        )
        analyzer.expects(:build_prompt).with(@issue, instructions, viewer: nil).returns("prompt")
        @mock_response.stubs(:content).returns({ "summary" => "Fallback summary.", "keywords" => [ "fb" ] }.to_json)

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Fallback summary.", result[:summary]
      end

      should "maintain with: parameter in native mode" do
        @mock_llm_provider.stubs(:supports_structured_output?).returns(true)
        @mock_llm_provider.stubs(:create_chat).returns(@mock_chat)
        @mock_chat.unstub(:ask)
        @mock_chat.expects(:ask).with(anything, with: [ "/path/to/img.png" ]).returns(@mock_response)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)
        analyzer.stubs(:supported_attachment_paths).returns([ "/path/to/img.png" ])

        result = analyzer.analyze(@issue, viewer: nil)

        assert_equal "Native summary.", result[:summary]
      end
    end

    context "call_llm with with: parameter" do
      setup do
        @mock_chat = mock("chat_instance")
        @mock_response = mock("response")
        @mock_response.stubs(:content).returns('{"summary":"s","keywords":[]}')
        @mock_llm_provider.stubs(:create_chat).returns(@mock_chat)
      end

      should "pass with: parameter to chat_instance.ask when file paths given" do
        @mock_chat.stubs(:add_message)
        @mock_chat.expects(:ask).with("prompt text", with: [ "/path/to/file.pdf" ]).returns(@mock_response)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        messages = [ { role: "user", content: "prompt text" } ]
        analyzer.send(:call_llm, messages, with: [ "/path/to/file.pdf" ])
      end

      should "not include with: in ask options when with is nil" do
        @mock_chat.stubs(:add_message)
        # Expect ask to be called WITHOUT with: keyword
        @mock_chat.expects(:ask).with("prompt text").returns(@mock_response)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        messages = [ { role: "user", content: "prompt text" } ]
        analyzer.send(:call_llm, messages, with: nil)
      end

      should "maintain backward compatibility when called without with: argument" do
        @mock_chat.stubs(:add_message)
        @mock_chat.expects(:ask).with("prompt text").returns(@mock_response)

        analyzer = RedmineAiHelper::Vector::IssueContentAnalyzer.new(llm_provider: @mock_llm_provider)
        analyzer.stubs(:ai_helper_logger).returns(@mock_logger)

        messages = [ { role: "user", content: "prompt text" } ]
        analyzer.send(:call_llm, messages)
      end
    end
  end

  private

  def sqlite_adapter?
    ActiveRecord::Base.connection.adapter_name == "SQLite"
  end

  # Make the database return unordered reads in reverse so that only an
  # explicit ORDER BY can produce the expected order (see
  # wiki/pages/row-order-dependent-tests.md). Skips the calling test when the
  # adapter is not SQLite (the pragma does not exist on MySQL or PostgreSQL);
  # the context's teardown resets it.
  def reverse_unordered_reads!
    unless sqlite_adapter?
      skip("PRAGMA reverse_unordered_selects is available on SQLite only")
    end
    ActiveRecord::Base.connection.execute("PRAGMA reverse_unordered_selects = ON")
  end

  def create_note(note, created_on)
    create_journal_note(@issue, note, created_on)
  end
end
