#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SELECTOR="$SCRIPT_DIR/../.github/scripts/select-kurtosis-suites.sh"

assert_scope() {
  local name=$1
  local event=$2
  local expected=$3
  shift 3

  local actual
  actual=$(printf '%s\n' "$@" | bash "$SELECTOR" "$event")
  if [[ "$actual" != "$expected" ]]; then
    printf '%s\nexpected:\n%s\nactual:\n%s\n' "$name" "$expected" "$actual" >&2
    return 1
  fi
}

all=$'e2e=true\nstateless=true\nsequencer=true\nany=true'
e2e=$'e2e=true\nstateless=false\nsequencer=false\nany=true'
stateless=$'e2e=false\nstateless=true\nsequencer=false\nany=true'
sequencer=$'e2e=false\nstateless=false\nsequencer=true\nany=true'
e2e_stateless=$'e2e=true\nstateless=true\nsequencer=false\nany=true'

assert_scope "push runs all suites" push "$all"
assert_scope "empty pull request fails open" pull_request "$all"
assert_scope "e2e tests select e2e" pull_request "$e2e" tests/rpc_tests/main.go
assert_scope "stateless config selects stateless" pull_request "$stateless" .github/configs/kurtosis-stateless-e2e.yml
assert_scope "sequencer tests select sequencer" pull_request "$sequencer" tests/sequencer_tests/sequencer_rpc_test.sh
assert_scope "suite-local changes combine" pull_request "$e2e_stateless" tests/validator_tests.sh tests/stateless_tests/kurtosis_stateless_test.sh
assert_scope "shared helper runs all suites" pull_request "$all" tests/state_sync_test_utils.sh
assert_scope "workflow runs all suites" pull_request "$all" .github/workflows/kurtosis-e2e.yml
assert_scope "unknown path runs all suites" pull_request "$all" README.md
