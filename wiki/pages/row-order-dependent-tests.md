---
title: Finding Row-Order Dependent Tests
type: howto
sources: [S074, S075]
updated: 2026-12-10
---

# Finding Row-Order Dependent Tests

A query without ORDER BY may return rows in any order, so a test that compares
by position can pass for a long time and then fail on one CI job (S074). The
two failures that led to this page both appeared on PostgreSQL jobs (S074).

## Detecting them

SQLite's `PRAGMA reverse_unordered_selects = ON` returns unordered results in
reverse, which exposes such tests (S075). To run the whole plugin suite that
way, save this outside the repository and run it from the Redmine root with
`bundle exec ruby -I"lib:test" <file>` (S074):

```ruby
require File.expand_path("plugins/redmine_ai_helper/test/test_helper", Dir.pwd)
module ReverseUnordered
  def before_setup
    super
    ActiveRecord::Base.connection.execute("PRAGMA reverse_unordered_selects = ON")
  end
end
Minitest::Test.prepend(ReverseUnordered)
Dir[File.expand_path("plugins/redmine_ai_helper/test/**/*_test.rb", Dir.pwd)]
  .sort.each { |f| require f }
```

Run the whole suite when fixing one such failure: fixing only the test that
failed on CI left others to fail later (S074).

## Fixing them

- When the code under test defines no order, compare sorted values or match
  records by id (S074).
- When the code under test does order (the vector `regist` rake task orders by
  id), give the expected value the same order (S074).

## Known case in plugin code

`IssueJson#generate_issue_data` reads `issue.journals` without an order, so
comments can reach the LLM out of chronological order; the legacy prompt
snapshot test fails under the pragma for this reason. Tracked in issue #597,
open as of 2026-12-10 (S075). See [Issue AI Features](./issue-ai-features.md).

## Related

- [Plugin Overview](./plugin-overview.md)
