# USDM Redemption Value

Before discussing how the protocol defends the USDM peg, it is essential to first define and understand the concept of **redemption value**. The redemption value represents the amount of backing stablecoins that can be received when redeeming 1 USDM with the protocol. This value forms the foundation for peg defense mechanisms, as it determines the baseline against which market prices and arbitrage opportunities are measured. By clearly establishing how the redemption value is calculated and adjusted, we can better understand the tools and strategies used to maintain USDM’s price stability.

USDM should always maintain a redemption value of $1. The protocol is designed to keep the redemption value as close to $1 as possible under normal conditions. If the total value of the backing basket falls below the circulating supply of USDM, the redemption value will adjust downward to reflect the actual collateral value. In such cases, 1 USDM will be redeemable for less than $1, ensuring that the system remains fully backed and transparent about the real-time value of each USDM.

The redemption value of 1 USDM is defined as the minimum of either the basket's total value divided by the circulating USDM supply, or $1:

```math
\begin{aligned}
&\textbf{Let:} \\
&\quad bValue = \sum_{i=1}^{n} (\text{amount}_{i} \times \text{price}_{i}) \quad \text{(Total value of all backing stablecoins)} \\
&\quad aUSDM = \text{Total USDM in circulation} \\[1em]
&\textbf{Then:} \\
&\quad \text{USDM Redemption Value} = \min\left(\frac{bValue}{aUSDM},\ 1\right)
\end{aligned}
```

## Example: Backing Basket Value Above Circulating Supply

Suppose the basket contains $1,050,000 worth of stablecoins and there are 1,000,000 USDM in circulation:

- **bValue** = $1,050,000
- **aUSDM** = 1,000,000

USDM redemption value = min($1,050,000 / 1,000,000, $1) = min($1.05, $1) = **$1.00**

In this case, each USDM is still redeemable for $1.00, since the protocol caps the redemption value at $1 even when the collateral exceeds the circulating supply.

## Example: Backing Basket Value Below Circulating Supply

Suppose the basket contains $950,000 worth of stablecoins and there are still 1,000,000 USDM in circulation:

- **bValue** = $950,000
- **aUSDM** = 1,000,000

USDM redemption value = min($950,000 / 1,000,000, $1) = min($0.95, $1) = **$0.95**

In this case, each USDM is redeemable for $0.95, reflecting the real-time value of the collateral.

This ensures that USDM is always fully backed and cannot be redeemed for more than $1.

## Deposits and Redemptions

Users can deposit any backing stablecoin into the protocol to mint new USDM at a fixed 1:1 ratio, where each $1 worth of backing stablecoins always mints 1 USDM, regardless of the current USDM redemption value. For example, depositing $10 worth of backing stablecoins will always mint exactly 10 USDM. The redemption value only affects redemptions, not deposits.

When redeeming USDM, users receive backing stablecoins equivalent to the current USDM redemption value. For example, if the USDM redemption value is $1.00, redeeming 10 USDM will return $10 worth of backing stablecoins. If the redemption value is $0.98, redeeming 10 USDM will return $9.8 worth of backing stablecoins (not including any potential fees).

**Handling Over-Pegged Backing Stablecoins During Deposits:**
If any backing stablecoin in the basket is trading above $1 (i.e., its market price exceeds $1), the protocol will use a price of $1 for that asset when calculating deposits. This ensures that users cannot mint USDM at a favorable rate by depositing over-pegged stablecoins. In other words, when depositing, the value of each backing stablecoin is capped at $1 per unit, even if its market price is higher.

*Example:* If a user deposits 100 units of a stablecoin trading at $1.02, the protocol will treat the deposit as $100 (not $102) for minting USDM.

**Handling Under-Pegged Backing Stablecoins During Redemptions:**
If any backing stablecoin in the basket is trading below $1 (i.e., its market price is less than $1), the protocol will still use a value of $1 per unit for that asset when calculating redemptions. This means that users cannot redeem USDM for more than $1 of value per unit of that asset.

*Example:* If a user redeems USDM and receives 100 units of a stablecoin trading at $0.97, the protocol will still treat the redemption as $100 (not $97) for that portion of the payout.

# Collateral Buffer and Value Stability

To maximize stability, the protocol aims to maintain a collateral buffer—meaning the total value of the backing basket is always greater than or equal to the circulating supply of USDM. Under normal circumstances, this buffer ensures that the value of 1 USDM remains at $1, even if there are minor fluctuations in the value of individual backing assets. The protocol may target a specific buffer percentage (e.g., 1%) above the circulating supply to absorb small losses or volatility without impacting the USDM value. This approach helps maintain user confidence and reduces the risk of the USDM value dropping below $1 during routine market movements.

## Buffer Size vs. Maximum Absorbable One-Asset Price Drop

The table below shows the maximum percentage price drop in a single asset that can be absorbed by different collateral buffer sizes (assuming a 3-asset basket with equal weights) before the USDM redemption value falls below $1.

| Buffer Size | Max One-Asset Price Drop (3-asset basket) |
|-------------|-------------------------------------------|
| 0.5%        | 1.5%                                      |
| 1%          | 3%                                        |
| 2%          | 6%                                        |

**Calculation:**
For a basket with *n* assets and buffer *b*, the maximum price drop in one asset that can be absorbed is *n × b*.
For 3 assets:
- 0.5% buffer: 3 × 0.5% = 1.5%
- 1% buffer: 3 × 1% = 3%
- 2% buffer: 3 × 2% = 6%

## Why a 1% Collateral Buffer Is Sufficient

A 1% collateral buffer is designed to absorb moderate losses in the value of backing assets without impacting the USDM value. This buffer provides a safety margin, allowing the protocol to maintain the $1 peg even if one of the stablecoins in the basket experiences a temporary price drop.

> **Note:** The 1% collateral buffer is not a fixed requirement. The protocol may target a buffer in the range of **0.5% to 1%**, depending on market conditions, risk tolerance, and governance decisions. This flexible buffer range allows the protocol to balance capital efficiency with stability, ensuring sufficient protection against routine volatility while minimizing excess idle collateral.

### Example Calculation: 3-Asset Basket With a 2% Drop

Suppose the USDM supply is 1,000,000 and the basket contains three stablecoins, each initially worth $336,667, for a total of $1,010,000 (a 1% buffer over the $1,000,000 USDM supply):

- **Asset A:** $336,667
- **Asset B:** $336,667
- **Asset C:** $336,667
- **Total basket value:** $1,010,000

Now, imagine Asset C depegs and drops by 2% in value:

- **Asset C new value:** $336,667 × 0.98 = $329,933
- **New total basket value:** $336,667 (A) + $336,667 (B) + $329,933 (C) = $1,003,267

**USDM value:**
$1,003,267 / 1,000,000 = $1.0033$
USDM value = min($1.0033, $1) = **$1.00**

Even after a 2% drop in one asset, the basket still covers the full USDM supply, and the value per USDM remains at $1.00. The 1% buffer absorbs the loss, preventing any immediate impact on the peg.

### Correlation and Recovery

Historically, when one stablecoin experiences a price drop, others may remain stable or even appreciate slightly as capital rotates between assets. This diversification effect means that losses in one asset are often offset by gains or stability in others, further supporting the adequacy of a 1% buffer for routine volatility.

# Peg Defending Mechanism for USDM

For USDM, the peg is maintained through a combination of protocol rules and market incentives:

- **USDM can always be purchased from the protocol at $1 per token.**
- **USDM can be redeemed (sold to the protocol) at the current redemption value, which may be less than $1 if the backing basket temporarily falls below full collateralization.**

This structure ensures that users never pay more than $1 to mint USDM, while redemptions reflect the real-time collateral value. If the redemption value drops below $1, it is assumed to be a temporary situation.

## How This Mechanism Defends the USDM Peg

- **If USDM market price > $1:** Arbitrageurs can mint USDM from the protocol at $1 and sell it on the market at a premium, increasing supply and pushing the market price back toward $1.
- **If USDM market price < redemption value:** Users can buy USDM on the secondary market at a discount and redeem it with the protocol for the higher redemption value, creating an arbitrage opportunity. This arbitrage quickly brings the market price back up to the redemption value.

With this mechanism, the protocol now defends the USDM peg within a band between $1 and the current redemption value. When the redemption value is below $1, the protocol does not guarantee a $1 peg, but instead ensures that USDM cannot be redeemed for more than the real-time collateral value. As a result, the price of USDM on secondary markets may fluctuate anywhere between the redemption value and $1, depending on market sentiment, liquidity, and expectations for recovery. This means that, during periods when the redemption value is less than $1, USDM may trade at a discount, and its market price can be volatile within this range until full collateralization is restored.

The protocol incorporates additional safeguards to ensure that, under normal circumstances, the USDM redemption value does not fall below $1. As a result, USDM consistently defends a $1 peg, with both minting and redemption typically occurring at this value. Only in rare or extreme scenarios—such as significant, prolonged depegging of backing stablecoins would the redemption value be allowed to adjust downward.

## Redemption Fees and Their Role in Peg Stability

The protocol applies a redemption fee to discourage mass redemptions when the USDM redemption value drops below $1. To balance user experience and peg defense, the fee structure is as follows:

- **No fee** for small deviations: When the USDM redemption value is between $1.00 and $0.99 (i.e., deviation `d` is 0 to 0.01), the redemption fee is **0%**.
- **Exponential fee growth** for larger deviations: For deviations greater than 0.01 (i.e., USDM redemption value below $0.99), the fee increases exponentially.
- **Maximum fee cap:** The redemption fee is capped at **20%**.

**Formula Example:**
```
if d ≤ 0.01:
    redemption fee = 0
else:
    redemption fee = min(exp(k × (d - 0.01)) - 1, 0.20)
```
Where:
- `k` is a scaling parameter controlling how quickly the fee grows (here, `k = 50`)
- `d` is the deviation below $1 (i.e., $1 -$ USDM redemption value; the fee only applies when the redemption value is less than $1)

### Example: Redemption Fee Growth With k = 50

The table below shows how the redemption fee increases as the USDM redemption value drops below $1, using the formula above with `k = 50` and a maximum fee of 20%. The last two columns illustrate the net amount (in USD) a user would receive when redeeming 1,000,000 USDM at each redemption value, and the total redemption fees collected by the protocol.

| USDM Redemption Value | Deviation (d) | Redemption Fee (%) | Net Redemption for 1,000,000 USDM (USD) | Redemption Fees Collected (USD) |
|----------------------|---------------|--------------------|-----------------------------------------|----------------------------------|
| $1.00                | 0.00          | 0.00               | $1,000,000                              | $0                               |
| $0.99                | 0.01          | 0.00               | $990,000                                | $0                               |
| $0.98                | 0.02          | 0.65               | $973,643                                | $6,357                           |
| $0.97                | 0.03          | 1.72               | $953,333                                | $16,667                          |
| $0.96                | 0.04          | 3.48               | $926,576                                | $33,424                          |
| $0.95                | 0.05          | 6.39               | $889,304                                | $60,696                          |
| $0.94                | 0.06          | 11.18              | $834,885                                | $105,115                         |
| $0.93                | 0.07          | 19.09              | $752,505                                | $177,495                         |
| $0.92                | 0.08          | 20.00 (max)        | $736,000                                | $184,000                         |
| $0.91                | 0.09          | 20.00 (max)        | $728,000                                | $182,000                         |
| $0.90                | 0.10          | 20.00 (max)        | $720,000                                | $180,000                         |

*Note: Redemption fee is calculated as `exp(50 × (d - 0.01)) - 1`, capped at 20%, and then converted to a percentage. Net redemption is computed as: `USDM Redemption Value × (1 - Redemption Fee) × 1,000,000`. Redemption fees collected are computed as: `USDM Redemption Value × Redemption Fee × 1,000,000`.*

This structure ensures that minor deviations do not penalize users, while larger deviations quickly trigger strong disincentives to redeem, protecting the protocol during periods of stress.

### Impact During Normal Operations

When the USDM redemption value is close to $1, the redemption fee remains zero and has no impact on user experience. This ensures efficient arbitrage and smooth protocol operation, as users can redeem USDM with no additional costs.

### Impact During Stressful Conditions

If the backing basket value drops and the USDM redemption value falls below $1, the redemption fee increases exponentially. This discourages mass redemptions and helps prevent a bank run scenario by making it more expensive to redeem USDM when the protocol is under stress. The higher fee gives the protocol time to recover or for backing assets to regain their value, while still allowing redemptions for those willing to pay the premium.

---
Exponential redemption fees provide a dynamic, market-driven defense mechanism—keeping costs low during stability, but strongly disincentivizing redemptions during periods of stress to protect the protocol and its users.

# Possible Scenarios Affecting the USDM Value/Peg

## Depegging of Backing Stablecoins

If one or more backing stablecoins depeg significantly (e.g., dropping below $0.95), the total value of the backing basket may fall below the circulating supply of USDM. In such cases, the USDM redemption value will adjust downward to reflect the actual collateral value, as described above. Additionally, the redemption fee mechanism will be triggered—if the USDM redemption value drops below $0.99, an exponentially increasing redemption fee will apply, discouraging mass redemptions and helping to protect the protocol during periods of stress.

### Assumptions During Backing Stablecoins Depegging

It is assumed that any depegged backing stablecoin will eventually recover its peg. During periods when one or more backing assets are depegged, the value of USDM should be dynamically adjusted to reflect the current aggregate value of all backing assets. This ensures that USDM remains fully collateralized and its market value is always proportional to the real-time value of the underlying stablecoins, maintaining transparency and protecting users until normal conditions are restored. At the same time, the protocol’s exponential redemption fee mechanism discourages redemptions during these periods of stress, helping to prevent mass withdrawals and giving the system time to recover.
