# frozen_string_literal: true

require File.expand_path("../../../test_helper", __FILE__)
require File.expand_path("../../../../db/migrate/20261212000001_delete_issue_summary_caches", __FILE__)

class DeleteIssueSummaryCachesTest < ActiveSupport::TestCase
  fixtures :issues, :projects, :users

  def migration
    DeleteIssueSummaryCaches.new
  end

  def create_cache(object_class, object_id)
    AiHelperSummaryCache.create!(object_class: object_class, object_id: object_id, content: "cached #{object_class}")
  end

  should "delete issue summary caches and keep wiki page caches" do
    create_cache("Issue", 1)
    create_cache("Issue", 2)
    wiki_cache = create_cache("WikiPage", 1)

    migration.up

    assert_equal 0, AiHelperSummaryCache.where(object_class: "Issue").count
    assert_equal [ wiki_cache.id ], AiHelperSummaryCache.where(object_class: "WikiPage").pluck(:id)
  end

  should "change nothing on down" do
    create_cache("Issue", 1)
    create_cache("WikiPage", 1)

    assert_no_difference "AiHelperSummaryCache.count" do
      migration.down
    end
  end
end
