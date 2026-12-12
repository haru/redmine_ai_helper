# frozen_string_literal: true

# Deletes the cached issue summaries. They were built from issue data that
# included notes and fields not every viewer may see (GHSA-62wm-j2xx-55c8) and
# are shared across viewers. Deleted summaries are not rebuilt automatically:
# a summary is generated again when a user asks for it. Wiki page summaries are
# not affected.
class DeleteIssueSummaryCaches < ActiveRecord::Migration[7.2]
  # Migration-local model, so this migration does not depend on the application model.
  class SummaryCache < ActiveRecord::Base
    self.table_name = "ai_helper_summary_caches"
  end

  # Remove every cached issue summary.
  # @return [void]
  def up
    SummaryCache.where(object_class: "Issue").delete_all
  end

  # Deleted caches cannot be restored; a summary is generated again on demand.
  # @return [void]
  def down
    # Nothing to restore.
  end
end
