# GUSD Peg Defense Mechanism

This report explains how the protocol maintains the GUSD peg, focusing on the concept of redemption value, the role of collateral buffers, and the mechanisms that defend price stability.

---

## 1. Understanding GUSD Redemption Value

The **redemption value** is the amount of backing stablecoins a user receives when redeeming 1 GUSD with the protocol. This value is fundamental to peg defense, as it sets the baseline for market prices and arbitrage.

- **Target:** GUSD should always have a redemption value of $1.
- **Adjustment:** If the total value of the backing basket drops below the circulating GUSD supply, the redemption value decreases to reflect the actual collateral.

**Redemption Value Formula:**

```math
\begin{aligned}
&\textbf{Let:} \\
&\quad bValue = \sum_{i=1}^{n} (\text{amount}_{i} \times \text{price}_{i}) \\
&\quad aGUSD = \text{Total GUSD in circulation} \\[1em]
&\textbf{Then:} \\
&\quad \text{GUSD Redemption Value} = \min\left(\frac{bValue}{aGUSD},\ 1\right)
\end{aligned}
```

### Examples

- **Basket Value Above Supply:**
    If $1,050,000 in stablecoins back 1,000,000 GUSD:
    Redemption value = min($1,050,000 / 1,000,000, $1) = **$1.00**

- **Basket Value Below Supply:**
    If $950,000 in stablecoins back 1,000,000 GUSD:
    Redemption value = min($950,000 / 1,000,000, $1) = **$0.95**

GUSD is always fully backed and never redeemable for more than $1.

---

## 2. Deposits and Redemptions

- **Deposits:** Users mint GUSD at a fixed 1:1 ratio ($1 of stablecoins = 1 GUSD), regardless of the current redemption value.
- **Redemptions:** Users receive backing stablecoins equal to the current redemption value per GUSD.

### Special Cases

- **Over-Pegged Stablecoins (Deposits):**
    If a backing stablecoin trades above $1, the protocol values it at $1 for deposits.
    *Example:* 100 units at $1.02 = $100 deposit value (not $102).

- **Under-Pegged Stablecoins (Redemptions):**
    If a backing stablecoin trades below $1, the protocol still values it at $1 for redemptions.
    *Example:* 100 units at $0.97 = $100 redemption value (not $97).

---

## 3. Collateral Buffer and Value Stability

The protocol maintains a **collateral buffer**—the basket value exceeds the GUSD supply—to absorb minor losses or volatility.

- **Typical Buffer Target:** 0.5%–1% above circulating supply.
- **Purpose:** Keeps GUSD redemption value at $1 despite small price fluctuations in backing assets.

### Buffer Size and Absorbable Price Drops

| Buffer Size | Max One-Asset Price Drop (3-asset basket) |
|-------------|-------------------------------------------|
| 0.5%        | 1.5%                                      |
| 1%          | 3%                                        |
| 2%          | 6%                                        |

*Calculation: For n assets and buffer b, max absorbable drop = n × b.*

#### Example: 1% Buffer, 2% Drop in One Asset

- 3 assets, each $336,667; total $1,010,000 (1% buffer over 1,000,000 GUSD)
- Asset C drops 2%: $329,933
- New total: $1,003,267
- Redemption value: $1,003,267 / 1,000,000 = $1.0033 → **$1.00** (capped)

**Diversification:** Losses in one asset are often offset by stability or gains in others.

---

## 4. Peg Defense Mechanism

GUSD’s peg is maintained by protocol rules and market incentives:

- **Minting:** Always at $1 per GUSD.
- **Redemption:** At current redemption value (≤ $1).

### How the Mechanism Works

- **GUSD price > $1:** Arbitrageurs mint at $1, sell at premium, increasing supply and lowering price.
- **GUSD price < redemption value:** Arbitrageurs buy cheap GUSD, redeem for higher value, raising price.

**Result:** The market price is defended within a band between $1 and the current redemption value. If the redemption value drops below $1, GUSD may trade at a discount until collateral is restored.

---

## 5. Redemption Fees and Peg Stability

> **Optional Mechanism (Not Implemented):**
> The protocol could apply a dynamic fee to discourage mass redemptions when the redemption value is below $1. However, this mechanism is **not implemented** because it may further decrease the effective price for arbitrageurs, potentially pushing the market price even lower during periods of stress.

- **No fee** if redemption value is $0.99–$1.00 (deviation ≤ 0.01).
- **Exponential fee** for larger deviations, capped at 20%.

**Fee Formula:**
```
if d ≤ 0.01:
        redemption fee = 0
else:
        redemption fee = min(exp(k × (d - 0.01)) - 1, 0.20)
```
Where:
- `k` = 50 (scaling parameter)
- `d` = $1 - redemption value

### Fee Growth Example (k = 50, 1,000,000 GUSD)

| Redemption Value | Deviation (d) | Fee (%) | Net Redemption (USD) | Fees Collected (USD) |
|------------------|---------------|---------|----------------------|----------------------|
| $1.00            | 0.00          | 0.00    | $1,000,000           | $0                   |
| $0.99            | 0.01          | 0.00    | $990,000             | $0                   |
| $0.98            | 0.02          | 0.65    | $973,643             | $6,357               |
| $0.97            | 0.03          | 1.72    | $953,333             | $16,667              |
| $0.96            | 0.04          | 3.48    | $926,576             | $33,424              |
| $0.95            | 0.05          | 6.39    | $889,304             | $60,696              |
| $0.94            | 0.06          | 11.18   | $834,885             | $105,115             |
| $0.93            | 0.07          | 19.09   | $752,505             | $177,495             |
| $0.92            | 0.08          | 20.00   | $736,000             | $184,000             |
| $0.91            | 0.09          | 20.00   | $728,000             | $182,000             |
| $0.90            | 0.10          | 20.00   | $720,000             | $180,000             |

- **Normal operations:** Fee is zero, ensuring efficient arbitrage.
- **Stressful conditions:** Fee rises quickly, discouraging redemptions and protecting the protocol.

---

## 6. Scenarios Affecting GUSD Value

### Depegging of Backing Stablecoins

If a backing stablecoin drops significantly (e.g., below $0.95):

- The basket value may fall below GUSD supply.
- Redemption value drops accordingly.
- Exponential redemption fee is triggered if redemption value < $0.99.

**Assumptions:**
Depegged stablecoins are expected to recover. The protocol dynamically adjusts GUSD value to reflect real-time collateral, maintaining transparency and proportionality. The fee mechanism discourages mass withdrawals, giving the system time to recover.

---

## Summary

- **Redemption value** ensures GUSD is always fully backed.
- **Collateral buffer** absorbs routine volatility.
- **Peg defense** relies on arbitrage and protocol rules.
- **Redemption fees** dynamically protect the system during stress.
- **Transparency and flexibility** are maintained throughout, ensuring user confidence and protocol stability.
