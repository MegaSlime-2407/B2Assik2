# Constant-product AMM: mathematics and comparison to Uniswap V2

## 1. Derivation of \(x \cdot y = k\) and why it works

Consider a pool holding two assets with **reserves** \(x\) and \(y\). A **swap** removes \(\Delta y\) of the output asset and adds \(\Delta x\) of the input asset. The **constant-product rule** requires that the product of reserves after trade equals the product before:

\[
(x + \Delta x)(y - \Delta y) = x y = k.
\]

Solving for the output amount for a given input (ignoring fees for the moment):

\[
y - \Delta y = \frac{x y}{x + \Delta x}
\quad\Rightarrow\quad
\Delta y = y - \frac{x y}{x + \Delta x}
= \frac{y \Delta x}{x + \Delta x}.
\]

Intuition: as \(\Delta x\) grows, the **marginal price** \(\mathrm d y / \mathrm d x \approx y / x\) moves against the trader—larger trades pay **worse average prices**. The pool always offers a **positive** amount out for a positive amount in (until reserves are exhausted), which gives **continuous liquidity** without an order book.

The same rule defines the **spot price** (up to decimals) as the ratio of reserves \(y / x\). Liquidity providers deposit both sides so that the **initial ratio** sets the price; trades push reserves along the hyperbola \(y = k / x\).

## 2. Effect of a 0.3% fee on \(k\)

Let a fee fraction \(\phi = 0.003\) be charged on the **input**. Only \((1-\phi)\Delta x\) enters the bonding curve; reserves update as:

\[
(x + (1-\phi)\Delta x)(y - \Delta y) = x y.
\]

Compared to the no-fee case, the same \(\Delta x\) produces a **smaller** \(\Delta y\), leaving **more** of the output asset in the pool relative to what a zero-fee curve would do. Equivalently, the product \(x \cdot y\) **increases** over a sequence of trades: fee stays inside the pool as additional reserves, so **\(k\) drifts upward** (Uniswap V2 famously tracks this as growing \(k\)).

Over time, accumulated fees raise LPs’ claim on the pool value, which is the economic purpose of the fee.

## 3. Impermanent loss

Suppose a LP deposits reserves \((x_0, y_0)\) at price \(p_0 = y_0 / x_0\). If the **external** price moves to \(p_1\) while the LP passively holds pool shares, the pool’s composition shifts until the pool price matches the marginal rate implied by trades. Compared to **hodling** the initial basket off-chain, the LP often ends up with **less value** at the new price; this shortfall is **impermanent loss** until the price returns.

For a 50/50 pool with a **2×** price change in one asset (the other moves inversely along the curve), the classic approximation for IL magnitude is on the order of **~5.7%** relative to hodling (the exact number depends on the path and fee; the usual closed-form illustration compares LP value at the new price to a benchmark portfolio that rebalances outside the pool).

**Sketch (symmetric two-asset case).** Let initial value be \(V_0\) in numéraire. After a large repricing, the LP’s tokens are worth \(V_{\text{LP}}\) while the **hodl** portfolio of the same initial tokens would be worth \(V_{\text{hodl}}\). Define \(\mathrm{IL} = V_{\text{LP}} / V_{\text{hodl}} - 1\). For a 2× swing in the price ratio, \(\mathrm{IL}\) is **negative** at roughly **−5.7%** in the standard simplified derivation taught with Uniswap math—fees and finite-size trades modify this in practice.

## 4. Price impact vs trade size

For small trades, expand \(\Delta y\) for fixed \(\Delta x\):

\[
\Delta y \approx \frac{y}{x} \Delta x
\quad\text{(leading order).}
\]

The **average execution price** is \(\Delta y / \Delta x\). Relative **price impact** grows superlinearly with trade size because the bonding curve is **concave** in the sense that each marginal unit of \(x\) buys less \(y\) than the previous. A common scaling intuition: impact scales like trade size **relative to reserve depth**—deeper pools (larger \(x,y\)) dampen impact for the same notional.

## 5. Comparison to Uniswap V2: what is missing here?

The coursework `AMM.sol` intentionally implements a **minimal** constant-product pair:

- **No factory / CREATE2 pair addressing**, no canonical `Pair` interface split across `UniswapV2Factory` + `Pair`.
- **No protocol fee switch** or fee-to-protocol split; only the LP fee remains in reserves.
- **No WETH-native ETH plumbing**; swaps are strictly ERC-20 in/out.
- **No flash swaps**, callbacks, or skim/sync maintenance hooks.
- **No TWAP oracle** (`UniswapV2Oracle`) accumulated in storage slots.
- **Simpler mint/burn math** than Uniswap’s minimum-liquidity anti-inflation guard beyond a small fixed lock (implementation detail may differ).
- **No routing / multi-hop**; users would compose swaps off-chain or via a router.

These omissions are acceptable for learning core AMM mechanics but would be required for a production DEX matching Uniswap V2’s feature set and composability.
