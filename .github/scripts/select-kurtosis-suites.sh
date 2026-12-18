#!/usr/bin/env bash

set -euo pipefail

event_name=${1:?event name is required}

e2e=false
stateless=false
sequencer=false
saw_path=false

select_all() {
  e2e=true
  stateless=true
  sequencer=true
}

if [[ "$event_name" != "pull_request" ]]; then
  select_all
else
  while IFS= read -r path; do
    [[ -z "$path" ]] && continue
    saw_path=true

    case "$path" in
      .github/configs/kurtosis-e2e.yml | configs/kurtosis-e2e.yml | tests/rpc_tests/* | tests/producer_planned_downtime/* | tests/checkpoint_monitor.sh | tests/evm_opcode_test.sh | tests/evm_test_helpers.sh | tests/kurtosis_smoke_test.sh | tests/milestone_monitor.sh | tests/validator_tests.sh)
        e2e=true
        ;;
      .github/configs/kurtosis-stateless-e2e.yml | configs/kurtosis-stateless-e2e.yml | tests/stateless_tests/*)
        stateless=true
        ;;
      .github/configs/kurtosis-sequencer-e2e.yml | configs/kurtosis-sequencer-e2e.yml | tests/sequencer_tests/*)
        sequencer=true
        ;;
      *)
        select_all
        ;;
    esac
  done

  if [[ "$saw_path" == false ]]; then
    select_all
  fi
fi

printf 'e2e=%s\n' "$e2e"
printf 'stateless=%s\n' "$stateless"
printf 'sequencer=%s\n' "$sequencer"
printf 'any=%s\n' "$([[ "$e2e" == true || "$stateless" == true || "$sequencer" == true ]] && echo true || echo false)"
