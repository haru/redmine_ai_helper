# SF-051: Spec omitted undeclared keys, upper bounds and blank input, and froze wrong tool descriptions

**Date**: 2026-12-09
**Feature**: specs/094-fix-list-users-sql (branch `094-fix-list-users-sql`)
**Artifact**: spec.md, contracts/user-tools-arguments.md
**Category**: scope-gap
**Related**: None

## Feedback

A review found inputs the spec did not cover, and tool descriptions that were wrong but fixed in place by the contract. The user asked for all findings to be fixed.

## What the AI Wrote

"`limit` is a positive integer." and "The tool schema (`define_function`) does not change."

## Correction

Undeclared keys and a blank `find_user` name are refused, `limit` is 1 to 2147483647, and the `list_users` and `status` descriptions state the real behaviour.

## Root Cause

The AI listed the allowed values of each declared argument and did not ask what happens outside the declared set (other keys, very large numbers, empty strings). It wrote "schema and descriptions unchanged" without reading the description text against the behaviour.

## Prevention

For each tool argument a spec validates, state what happens for an undeclared key, the largest accepted number and a blank string. Before writing that a description is unchanged, check that it is true after the change.

**Promoted to**: Not yet
