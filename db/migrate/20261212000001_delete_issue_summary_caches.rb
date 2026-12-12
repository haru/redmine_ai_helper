# frozen_string_literal: true

# Deletes the cached issue summaries. They were built from issue data that
# included notes and fields not every viewer may see (GHSA-62wm-j2xx-55c8) and
# are shared across viewers, so they are regenerated with the fixed builder.
# Wiki page summaries are not affected.
class DeleteIssueSummaryCaches < ActiveRecord::Migration[7.2]
  # Remove every cached issue summary.
  # @return [void]
  def up
    AiHelperSummaryCache.where(object_class: "Issue").delete_all
  end

  # Deleted caches cannot be restored and are regenerated on demand.
  # @return [void]
  def down
    # Nothing to restore.
  end
end
