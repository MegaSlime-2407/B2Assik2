# Part 4 — CI/CD pipeline (GitHub Actions)

This repository uses a single workflow file: [`.github/workflows/test.yml`](../.github/workflows/test.yml). It runs on every **push** and **pull request** targeting `main` or `master`, with **concurrency** so newer runs cancel stale ones on the same branch.

## Stage 1 — Checkout and dependencies

The job checks out the repository with **`submodules: recursive`** so `lib/forge-std` and `lib/openzeppelin-contracts` are present. Foundry projects fail to compile in CI without submodules.

## Stage 2 — Install Foundry

The official **`foundry-rs/foundry-toolchain@v1`** action installs a pinned **stable** `forge`/`cast`/`anvil` toolchain and prints versions for reproducible logs.

## Stage 3 — Compile

**`forge build`** compiles all contracts under `src/` using `foundry.toml` (Solidity `0.8.20`, optimizer settings, remappings).

## Stage 4 — Tests

**`forge test -vv`** runs the full suite (unit, fuzz, invariant). `FOUNDRY_PROFILE=ci` selects the `[profile.ci]` fuzz/invariant settings from `foundry.toml` so CI stays bounded while still exercising property tests.

Fork-based tests read `MAINNET_RPC_URL`; when it is unset (typical in CI), those tests **skip**, so the workflow stays green without RPC secrets.

## Stage 5 — Gas report

**`forge test --gas-report`** re-runs tests with instrumentation and writes the table to **`gas-report.txt`**. The **`actions/upload-artifact@v4`** step stores that file as a downloadable **gas-report** artifact on the workflow run page.

## Stage 6 — Static analysis (Slither)

**`crytic/slither-action@v0.4.0`** runs [Slither](https://github.com/crytic/slither) over the project. Arguments:

- **`--filter-paths lib`** — skip vendored dependencies under `lib/`.
- **`--exclude-dependencies`** — reduce noise from external packages.

**`fail-on: none`** keeps the pipeline **successful** while still printing Slither’s report in the job log (useful for coursework and for triaging before tightening policy). To fail builds on findings, change `fail-on` to `low`, `medium`, or `high` per your team’s bar.

## Local simulation

You can approximate GitHub Actions locally with [nektos/act](https://github.com/nektos/act) (Docker required), for example:

```bash
act push -j forge --container-architecture linux/amd64
```

Alternatively, run the same commands as the workflow: `forge build`, `forge test -vv`, `forge test --gas-report`, and `slither . --filter-paths lib --exclude-dependencies`.
