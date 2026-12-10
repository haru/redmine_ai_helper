# ADR-082: Return activity event_url as a path on the Redmine host

**Date**: 2026-12-10
**Status**: Accepted

## Context

`list_project_activities` put the `event_url` of each activity into its result unchanged. For
Redmine's activity providers that value is a routing Hash, and for time entries, changesets and wiki
edits some of its values are whole records (`Project`, `Issue`). Serializing the result therefore
wrote every column of those records into it (issue #586):

- the result was much larger than needed;
- found by code reading, not reproduced: the subject and description of an issue the user
  cannot see could be exposed through a time entry;
- a column holding invalid UTF-8, such as a binary column added to the issues table, made the JSON
  conversion fail.

The plugin's other tools return links as relative path strings.

## Decision

The tool calls `event.event_url` without arguments, as Redmine's activity page does, and converts the
value:

- a Hash is passed to `url_for` with `only_path: true`;
- a String is returned as is;
- anything else raises `ArgumentError`.

A Hash that matches no route raises `ActionController::UrlGenerationError`. Rails builds that
message by inspecting the whole Hash, so the tool rescues this one class around `url_for` only and
raises it again with the event's class, ID, event type and the Hash keys, without a cause. Neither
error is turned into a result, and no activity is dropped or given a substitute value.

The existing callers report the failure: `Mcp::ToolAdapter.call_ruby_tool` returns a result with
`isError: true`; in chat, `BaseAgent#dispatch` turns the whole agent task into
`TaskResponse.create_error`.

## Consequences

- `event_url` equals the link on Redmine's activity page, including anchors and query strings, when
  `relative_url_root` is configured to match the deployment. It starts with that sub-URI prefix and
  has no scheme or host.
- Records reach the result only as their route parameter. The path can still carry what Redmine puts
  into the route: IDs, identifiers, wiki page titles, attachment filenames and revisions.
- The output format changes from a Hash to a String. The old form is not returned alongside.
- No absolute URL is returned, so an MCP client outside Redmine has to add the scheme and host
  itself. This is true of the other tools too.
- One activity with an unusable `event_url`, for example from another plugin, fails the whole call.
  The message names its event type.

## Alternatives Considered

- **Build each path with a named route helper per activity type**: it would copy each model's
  `acts_as_event :url` definition, drift when Redmine changes it, and not handle activity types
  registered by other plugins.
- **Keep the Hash and replace the records with IDs**: the records would no longer leak, but the LLM
  could not use the value as a link.
- **Call `event.event_url(only_path: true)`**: an `event_url` that a plugin defines itself could
  return a different value than on the activity page; `only_path` is only needed for a Hash.
- **Pass any value to `url_for`**: the failure would depend on the value; `nil` raises a misleading
  `UrlGenerationError` and an Integer raises `NoMethodError`.
