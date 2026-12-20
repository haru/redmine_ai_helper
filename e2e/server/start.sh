#!/usr/bin/env bash
# Starts the isolated E2E Redmine on 127.0.0.1:4000 (R-003).
#
# Deletes and recreates e2e/.run/, prepares and seeds the database, then
# replaces itself with puma so that Playwright's webServer stops puma directly.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
e2e_dir="$(dirname "$script_dir")"
plugin_root="$(dirname "$e2e_dir")"
redmine_root="$(cd "$plugin_root/../.." && pwd)"

case "$e2e_dir" in
  */plugins/*/e2e) ;;
  *) echo "unexpected E2E directory: $e2e_dir" >&2; exit 1 ;;
esac

# Fail at once, before touching anything, when port 4000 is taken by any
# process (Playwright's own check only notices a server that answers the URL
# below with a success status).
if (exec 3<>/dev/tcp/127.0.0.1/4000) 2>/dev/null; then
  echo "port 4000 is already in use; the E2E Redmine was not started and the other process was left running" >&2
  exit 1
fi

rm -rf "$e2e_dir/.run"
mkdir -p "$e2e_dir/.run"

cd "$redmine_root"
bundle exec ruby "$script_dir/prepare_db.rb"
bundle exec ruby "$script_dir/seed.rb"

exec bundle exec puma -e development -b tcp://127.0.0.1:4000 "$script_dir/config.ru"
