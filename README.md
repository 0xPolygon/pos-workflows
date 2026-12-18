# PoS Workflows

End-to-end test suites and devnet configurations for Polygon PoS. The suites run against a
[kurtosis-pos](https://github.com/0xPolygon/kurtosis-pos) devnet built from
[bor](https://github.com/0xPolygon/bor) and [heimdall-v2](https://github.com/0xPolygon/heimdall-v2).

## Who uses this repository

- **This repository's CI** (`.github/workflows/kurtosis-e2e.yml`) builds bor and heimdall-v2 from
  their `develop` branches and runs the e2e, stateless and sequencer suites on every pull request
  and on pushes to `main`.
- **bor and heimdall-v2 CI** check out this repository at `main` and run the same suites against
  the bor or heimdall-v2 commit under test. A change merged here takes effect in their CI on the
  next run, so a broken suite or config blocks pull requests there.

## Layout

| Path | Contents |
| --- | --- |
| `configs/` | Kurtosis args files read by the bor and heimdall-v2 workflows. |
| `.github/configs/` | The copies this repository's own workflow reads. Keep each file identical to its counterpart in `configs/`. The pipeline config exists only in `configs/` because only bor runs that leg. |
| `tests/` | The suites. Entry points are executable; files named `*_utils.sh` or `*_helpers.sh` are sourced by them. |
| `tests/rpc_tests/`, `tests/producer_planned_downtime/` | Go programs used by the e2e leg. |
| `.github/actions/` | Composite actions: failure diagnostics and state dump, and resolving the newest released bor image. bor and heimdall-v2 call the diagnostics action too. |

## Suites

| Suite | Entry point | Devnet config |
| --- | --- | --- |
| Smoke, EVM and state sync | `tests/kurtosis_smoke_test.sh` | `kurtosis-e2e.yml` |
| JSON-RPC | `tests/rpc_tests` (`go run .`) | `kurtosis-e2e.yml` |
| Validator lifecycle, milestones, checkpoints | `tests/validator_tests.sh`, `tests/milestone_monitor.sh`, `tests/checkpoint_monitor.sh` | `kurtosis-e2e.yml` |
| Producer planned downtime | `tests/producer_planned_downtime/verify.sh` | `kurtosis-e2e.yml` |
| Stateless sync | `tests/stateless_tests/kurtosis_stateless_test.sh` | `kurtosis-stateless-e2e.yml` |
| Sequence store | `tests/sequencer_tests/kurtosis_sequencer_test.sh`, `sequencer_rpc_test.sh`, `sequencer_chaos_test.sh` | `kurtosis-sequencer-e2e.yml` |
| Pipelined import (run by bor) | `tests/pipeline_tests/kurtosis_pipeline_test.sh` | `kurtosis-pipeline-e2e.yml` |
| EVM opcodes (not run in CI) | `tests/evm_opcode_test.sh [RPC_URL]` | any |

## Running a suite

The workflow is the reference: `.github/workflows/kurtosis-e2e.yml` lists every step, the
kurtosis-pos tag and the tool versions. In short:

1. Build `bor:local` and `heimdall-v2:local` with `docker build` in each repository. The configs
   refer to the images by those names.
2. From a kurtosis-pos checkout at the tag the workflow pins, start the devnet:
   `kurtosis run --args-file=<this repo>/configs/kurtosis-e2e.yml --enclave=kurtosis-e2e .`
3. Run a suite from `tests/`, for example `bash kurtosis_smoke_test.sh`.

The suites need `kurtosis`, `docker`, Foundry's `cast`, `jq`, `polycli`, `curl` and, for the Go
programs, the Go version in `tests/rpc_tests/go.mod`. `ENCLAVE_NAME` selects the enclave. The suite
entry points default to the name their CI leg uses; the scripts built on `tests/pos_test_utils.sh`
(validator, milestone and checkpoint checks) need it set.

## Formatting

CI runs `shfmt -d .` with the settings in `.editorconfig`. Run `shfmt -w .` before pushing.
