#!/bin/bash
# Pipeline-specific assertions for the pipeline-enabled kurtosis leg
# (POS-3697), consumed by bor's kurtosis-pipeline-e2e.yml workflow with
# configs/kurtosis-pipeline-e2e.yml.
#
# Runs after the stateless suite has passed, so lockstep and hash consensus
# for participants 1-8 are already proven (and the released-image stateless
# consumer, participant 9, has kept up); this script checks the pipeline
# metrics per node role and brings the pipeline-off baseline (participant
# 10, outside the stateless suite's service lists) into the hash-consensus
# check.
set -euo pipefail

# Source utility functions from the stateless suite (service naming, block
# helpers, tool checks).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../stateless_tests/kurtosis_test_utils.sh"

check_required_tools

ENCLAVE_NAME=${ENCLAVE_NAME:-"kurtosis-pipeline-e2e"}
export ENCLAVE_NAME

# Nodes by role (indices fixed by configs/kurtosis-pipeline-e2e.yml).
PIPELINED_WITNESS_VALIDATORS=(
  "$SERVICE_PREFIX_VALIDATOR-1-$SERVICE_SUFFIX_VALIDATOR"
  "$SERVICE_PREFIX_VALIDATOR-2-$SERVICE_SUFFIX_VALIDATOR"
  "$SERVICE_PREFIX_VALIDATOR-3-$SERVICE_SUFFIX_VALIDATOR"
)
STATELESS_VALIDATORS=(
  "$SERVICE_PREFIX_VALIDATOR-4-$SERVICE_SUFFIX_VALIDATOR"
  "$SERVICE_PREFIX_VALIDATOR-5-$SERVICE_SUFFIX_VALIDATOR"
)
PIPELINED_PLAIN_RPC="$SERVICE_PREFIX_VALIDATOR-6-$SERVICE_SUFFIX_RPC"
PIPELINED_WITNESS_RPC="$SERVICE_PREFIX_VALIDATOR-7-$SERVICE_SUFFIX_RPC"
STATELESS_RPC="$SERVICE_PREFIX_VALIDATOR-8-$SERVICE_SUFFIX_RPC"
BASELINE_NODE="$SERVICE_PREFIX_VALIDATOR-10-$SERVICE_SUFFIX_RPC"
REFERENCE_NODE="$SERVICE_PREFIX_VALIDATOR-1-$SERVICE_SUFFIX_VALIDATOR"

failures=0
fail() {
  echo "❌ $1"
  failures=$((failures + 1))
}

metric() {
  local service=$1 name=$2
  local url
  url=$(kurtosis port print "$ENCLAVE_NAME" "$service" metrics)
  curl -s -m 10 "$url/debug/metrics/prometheus" | awk -v m="$name" '$1 == m {print $2; found=1} END {if (!found) print 0}'
}

pipeline_metrics() {
  local service=$1 url snapshot
  url=$(kurtosis port print "$ENCLAVE_NAME" "$service" metrics) || return
  snapshot=$(curl -s -m 10 "$url/debug/metrics/prometheus") || return
  awk '
    $1 == "chain_imports_pipelined_src_count" { src = $2 }
    $1 == "chain_imports_pipelined_root_mismatch" { mismatch = $2 }
    $1 == "chain_witness_size_bytes_count" { witness = $2 }
    END { print src + 0, mismatch + 0, witness + 0 }
  ' <<< "$snapshot"
}

echo "=== Pipeline metrics per node role ==="
# src and witness counters only move on the import path, and a validator
# that dominates block production imports next to nothing (it seals its
# blocks instead), so per-node activity checks are schedule-dependent.
# Assert activity in aggregate across the witness validators; mismatch is
# the safety property and stays per-node. The never-mining rpc nodes below
# keep strict per-node activity checks.
total_src=0
total_witness=0
for svc in "${PIPELINED_WITNESS_VALIDATORS[@]}"; do
  src=$(metric "$svc" chain_imports_pipelined_src_count)
  mismatch=$(metric "$svc" chain_imports_pipelined_root_mismatch)
  witness=$(metric "$svc" chain_witness_size_bytes_count)
  echo "$svc: src=$src mismatch=$mismatch witness=$witness"
  total_src=$((total_src + ${src%.*}))
  total_witness=$((total_witness + ${witness%.*}))
  [ "${mismatch%.*}" -eq 0 ] || fail "$svc: root mismatch detected ($mismatch)"
done
[ "$total_src" -gt 0 ] || fail "witness validators: pipeline not active on any node (aggregate src=0)"
[ "$total_witness" -gt 0 ] || fail "witness validators: no witnesses produced on any node"

for svc in "${STATELESS_VALIDATORS[@]}" "$STATELESS_RPC"; do
  src=$(metric "$svc" chain_imports_pipelined_src_count)
  echo "$svc: src=$src (stateless — pipeline must self-gate off)"
  [ "${src%.*}" -eq 0 ] || fail "$svc: pipeline ran on a stateless-sync node (src=$src)"
done

src=$(metric "$PIPELINED_PLAIN_RPC" chain_imports_pipelined_src_count)
mismatch=$(metric "$PIPELINED_PLAIN_RPC" chain_imports_pipelined_root_mismatch)
witness=$(metric "$PIPELINED_PLAIN_RPC" chain_witness_size_bytes_count)
echo "$PIPELINED_PLAIN_RPC: src=$src mismatch=$mismatch witness=$witness"
[ "${src%.*}" -gt 0 ] || fail "$PIPELINED_PLAIN_RPC: pipeline not active"
[ "${mismatch%.*}" -eq 0 ] || fail "$PIPELINED_PLAIN_RPC: root mismatch detected"
[ "${witness%.*}" -eq 0 ] || fail "$PIPELINED_PLAIN_RPC: produced witnesses with witness production off"

# Witness provenance: on a non-mining full-sync witness producer, every
# witness must come from the pipelined SRC completion path — the counters
# track each other 1:1 (small tolerance for the in-flight block at sample
# time). This is the assertion that proves stateless nodes are consuming
# pipelined-SRC-produced witnesses rather than inline ones.
metrics=$(pipeline_metrics "$PIPELINED_WITNESS_RPC")
read -r src mismatch witness <<< "$metrics"
echo "$PIPELINED_WITNESS_RPC: src=$src mismatch=$mismatch witness=$witness"
[ "${mismatch%.*}" -eq 0 ] || fail "$PIPELINED_WITNESS_RPC: root mismatch detected"
diff=$((${witness%.*} - ${src%.*}))
[ "${diff#-}" -le 2 ] || fail "$PIPELINED_WITNESS_RPC: witness/src divergence ($witness vs $src) — witnesses not coming from the pipelined SRC path"
[ "${src%.*}" -gt 0 ] || fail "$PIPELINED_WITNESS_RPC: pipeline not active"

echo "=== Pipeline-off baseline consensus check ==="
ref_hash=$(get_block_hash "$REFERENCE_NODE" "$TARGET_BLOCK")
base_hash=$(get_block_hash "$BASELINE_NODE" "$TARGET_BLOCK")
echo "block $TARGET_BLOCK: reference=$ref_hash baseline=$base_hash"
if [ -z "$base_hash" ] || [ "$base_hash" = "null" ]; then
  fail "$BASELINE_NODE: could not fetch block $TARGET_BLOCK (baseline lagging or down)"
elif [ "$base_hash" != "$ref_hash" ]; then
  fail "$BASELINE_NODE: hash mismatch vs pipelined reference at block $TARGET_BLOCK"
fi

if [ "$failures" -gt 0 ]; then
  echo "❌ $failures pipeline check(s) failed"
  exit 1
fi
echo "✅ all pipeline checks passed"
