# ADR-080: Check every user tool argument, build SQL from constants, and return only visible users

**Date**: 2026-12-09
**Status**: Accepted

## Context

`UserTools#list_users` interpolated `date_fields[].field_name` and `date_fields[].operator` into the SQL condition. The tool schema declares enums for both, but chat tool calls are not checked against it: `RubyLLM::Tool#call` only checks for missing required keywords and unknown keywords. The MCP endpoint does validate (`MCP::Server#call_tool`), so the injection was reachable from the chat (`IssueReadAgent`, `IssueWriteAgent`, `UserAgent`). Part of GHSA-qfgh-r97h-hmvj (finding 5).

Both `list_users` and `find_user` also searched all users without `Principal.visible`, so a non-administrator could learn about locked users, registered users and members of projects they cannot see.

## Decision

- Treat every argument of the two tools as unvalidated input. `list_users` checks the whole `query` against the schema's types and enums before any query runs, and stops at the first invalid argument. A key the schema does not declare is refused, not ignored, and `limit` has an upper bound (2**31 - 1) because a larger number fails in the database. `find_user` refuses a blank name, which would match everyone.
- The column name and the operator in the SQL condition come from frozen constants keyed by the allowed input strings (`DATE_FIELD_COLUMNS`, `DATE_OPERATORS`), never from the caller. The value stays a bind parameter. The comparison itself is unchanged, so allowed requests return what they returned before.
- A refusal is raised as `BaseTools::UserError` and returned as `{ error: message }` through `user_errors_as_result`. Refused values are cut to 100 characters. Database failures still raise.
- Both tools start from `User.visible(User.current)`, Redmine's own rule.
- A non-administrator who asks `list_users` for `locked` or `registered` users gets an error instead of an empty list.

## Consequences

- Positive: no caller string reaches the SQL text, and both tools apply the visibility rule of Redmine's profile page (`list_users` additionally lists only `User` records).
- Positive: a mistyped filter key no longer returns an unfiltered list that looks filtered.
- Positive: a wrong status, sort or limit no longer returns an empty list or raises inside the agent's tool loop; the model sees the reason and can retry.
- Negative: a `limit` sent as a string, which `Integer()` used to accept, is now refused.
- Negative: non-administrators see fewer users than before. This is the intended correction.

## Alternatives Considered

- **Arel predicates**: no string SQL at all, but Arel casts the value through the column type and applies the application time zone, while the database compared the raw string before. Results could change for values without a zone.
- **Check with `include?` and interpolate the input afterwards**: correct today, but the interpolated text would still come from the caller.
- **Silently leave out locked and registered users for non-administrators** (what `Principal.visible` does): rejected by the user, because the model would answer that no such user exists.
