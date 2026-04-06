# Fuzz testing vs unit testing (Foundry)

## Unit testing

Unit tests call your contract with **specific inputs** chosen by the author. They are ideal for encoding **requirements and regressions**: “when Alice approves Bob and Bob pulls 1 token, allowance decreases by 1.” Because every scenario is explicit, failures are easy to map to a missing rule or a broken branch. Unit tests also pair naturally with **edge cases** you already know matter—zero amounts, max `uint256`, reentrancy guards, and permission errors.

The trade-off is **coverage of the input space**. Hand-picked cases can miss surprising combinations (for example, a transfer amount that interacts badly with fee-on-transfer quirks or rounding). Maintaining a large matrix of examples is tedious, and it is easy to forget a corner of the state space.

## Fuzz testing

Foundry fuzz tests mark parameters as **function arguments** and automatically generate many random inputs (subject to `vm.assume` / `bound`). Fuzzing shines when the property is simple to state but expensive to enumerate, e.g. “`transfer` never increases `totalSupply`” or “after a bounded swap, the pool invariant \(k\) does not decrease.”

Fuzzing is weaker when (a) the property is hard to express, (b) most random inputs revert early (wasted runs), or (c) the bug requires a **sequence** of dependent steps—then **invariant testing** with a handler contract is usually more appropriate.

## When to use each

Use **unit tests** for exact behavior, revert messages, event payloads, integration with a specific mainnet address at a pinned block, and business rules with clear thresholds (LTV, slippage minima).

Use **fuzz tests** for arithmetic-heavy paths (AMM `getAmountOut`, interest accrual rounding) and ERC-20-style balance conservation under random transfers.

Use **invariant tests** when a property must hold after **many random calls** in a row (e.g. supply unchanged if only `transfer` is allowed).

In this repository, `test/SimpleERC20.t.sol` demonstrates unit + fuzz + invariants; `test/AMM.t.sol` fuzzes swaps against the \(k\) monotonicity property.
