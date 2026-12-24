#!/usr/bin/env bash
# Prints the mark that follows the version of this build: nothing on GitHub Actions, "-local" when the
# clean checkout matches its Git upstream, and "-dirty" when it differs or Git cannot tell.
set -euo pipefail

[[ -z ${GITHUB_ACTIONS:-} ]] || exit 0

cd "$(dirname "$0")/.."
# The first check covers a source download inside another repository.
if top=$(git rev-parse --show-toplevel 2>/dev/null) && [[ $top -ef . ]] &&
  head=$(git rev-parse HEAD 2>/dev/null) &&
  upstream=$(git rev-parse '@{upstream}' 2>/dev/null) && [[ $head == "$upstream" ]] &&
  status=$(git --no-optional-locks status --porcelain --untracked-files=normal 2>/dev/null) && [[ -z $status ]]; then
  echo "-local"
else
  echo "-dirty"
fi
