# ADR-082: Return activity event_url as a path relative to the Redmine root

**Date**: 2026-12-10
**Status**: Accepted

## Context

`list_project_activities` put the `event_url` of each activity into its result unchanged. For
Redmine's activity providers that value is a routing Hash, and for time entries, changesets and wiki
edits some of its values are whole records (`Project`, `Issue`). Serializing the result therefore
wrote every column of those records into it (issue #586):

- the result was much larger than needed;
- by reading the code, not by reproducing it: the subject and description of an issue the user
  cannot see could be exposed through a time entry;
- a column holding invalid UTF-8, such as a binary column added to the issues table, made the JSON
  conversion fail.

The plugin's other tools return links as relative path strings.

## Decision

The tool calls `event.event_url` without arguments and converts the value:

- a Hash is passed to `url_for` with `only_path: true`;
- a String is returned as is;
- anything else raises `ArgumentError`.

A Hash that matches no route raises `ActionController::UrlGenerationError`. Neither error is rescued
in the tool, and no activity is dropped or given a substitute value. The existing handlers of the
chat and MCP paths report the failed tool call.

## Consequences

- `event_url` equals the link on Redmine's activity page, including anchors and query strings, and
  holds only IDs and identifiers.
- The output format changes from a Hash to a String. The old form is not returned alongside.
- No absolute URL is returned, so an MCP client outside Redmine has to add the host itself. This is
  true of the other tools too.
- One activity with an unusable `event_url`, for example from another plugin, fails the whole call.

## Alternatives Considered

- **Build each path with a named route helper per activity type**: it would copy each model's
  `acts_as_event :url` definition, drift when Redmine changes it, and not handle activity types
  registered by other plugins.
- **Keep the Hash and replace the records with IDs**: the records would no longer leak, but the LLM
  could not use the value as a link.
- **Call `event.event_url(only_path: true)`**: a Proc that returns a String would raise
  `NoMethodError`.
- **Pass any value to `url_for`**: `nil` would fail differently or produce an unintended value,
  because there is no current request.
