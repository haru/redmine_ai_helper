---
title: Finding Row-Order Dependent Tests
type: howto
sources: [S074, S075, S077]
updated: 2026-12-11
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
- To prove one query's order comes from its own `ORDER BY`, enable the pragma
  for a single test: turn it on at the start of the test, `skip` with a reason
  when the adapter is not SQLite (the pragma does not exist on MySQL or
  PostgreSQL), and reset it to `OFF` in `teardown` so other tests are not
  affected. The vector content-analyzer's pragma tests arrange the rows in the
  expected order and let only the `ORDER BY` produce it; because SQLite returns
  equal sort keys in id order, the `id` tie-break is checked through the
  generated SQL (S077).

## Known case in plugin code

`IssueJson#generate_issue_data` read `issue.journals` without an order, so
comments could reach the LLM out of chronological order; the legacy prompt
snapshot test failed under the pragma for this reason. Tracked in issue #597
(S075); fixed by ordering the journals with
`reorder(:created_on, :id)` (#598). The same unordered read in
`IssueContentAnalyzer#build_prompt` — the vector content analysis used by
vector data creation and the similar-issue query — was fixed the same way
(issue #599, S077). Both now use the order of
`Issue#visible_journals_with_index`, and the whole-suite check under the pragma
was run for #599 (tasks T014, S077).

The other readers of `issue.journals` in the plugin were checked for #599 and
left unchanged because their result does not depend on row order:
`IssueReadAgent#select_note_candidates` sorts by `[created_on, id]` itself,
`ProjectMetricsCalculator` only counts or aggregates status changes, and
`ProjectTools` only preloads `journals` (S077). Vector data that already exists
is not rebuilt automatically; an administrator who wants the new order runs
`vector:destroy`, then `vector:generate` / `vector:regist` (S077). See
[Issue AI Features](./issue-ai-features.md).

## Related

- [Plugin Overview](./plugin-overview.md)
