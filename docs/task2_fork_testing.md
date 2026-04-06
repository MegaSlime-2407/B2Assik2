# Fork testing on Ethereum mainnet (Foundry)

## `vm.createSelectFork` and `vm.createFork`

`vm.createFork(url)` (or `createFork(url, blockNumber)`) tells Foundry to spawn an **in-process fork** of a live network using the JSON-RPC endpoint `url`. State is read from the remote node at the chosen block; writes happen only inside your test’s isolated EVM. `vm.selectFork(forkId)` switches between multiple forks if you created more than one.

`vm.createSelectFork` combines **create + select** in one call—convenient when you only need a single fork per test suite.

## `vm.rollFork`

`vm.rollFork(blockNumber)` (or `rollFork(forkId, blockNumber)`) moves the **fork head** forward or backward. It updates `block.number`, `block.timestamp`, and related context for subsequent calls, while still using archival state from your RPC when available. This is useful to simulate passage of time or to jump to a block where a protocol upgrade or liquidity condition holds.

## Benefits

- **Real bytecode and storage** for battle-tested contracts (USDC, Uniswap routers) without redeploying them locally.
- **Confidence** that your integration assumptions match production ABIs and layout (when pinned to a block).
- **Readable tests** that mirror how users interact with live protocols.

## Limitations

- **RPC dependency**: archival data, rate limits, and authentication vary by provider; flaky endpoints make CI fragile unless you mock or skip fork suites.
- **Non-determinism across blocks**: tests pinned only to “latest” can break when on-chain state changes; pin a **block number**.
- **No guarantee of economic realism**: oracles, MEV, and gas dynamics on mainnet are not fully reproduced in a local fork.
- **Heavier and slower** than pure unit tests.

This project’s fork tests live in `test/ForkMainnet.t.sol`. Set a working `MAINNET_RPC_URL` (Infura, Alchemy, etc.) to execute them; if the URL is missing or invalid, tests **skip** so local/CI runs stay green.
