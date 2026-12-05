export const extraSections = `## Trinity Cosmic Oracle randomness

This project includes a Trinity Cosmic Oracle raffle (\`packages/foundry/contracts/trinity/\`, page \`/trinity-raffle\`).

- Live service on Base (8453) and Arbitrum One (42161): \`0xf6D7335C95239DD697518e575cb0caFD5560099c\`. $2.50 flat per draw in USDC or ETH. No LINK, no subscription.
- Pull model, no callback: request with \`_requestRandomness(msg.value)\`, then read \`drawStatus(requestId)\` and act only on \`Ready\` (after the 5-minute challenge window). On \`Failed\`, call \`claimDrawRefund(requestId)\` and request again.
- Keep \`SOURCE_TERMS_HASH\` fixed; freeze inputs before requesting; finalize once.
- \`MockTrinityOracle\` is for the local chain only. Its \`deliver()\` simulates the operator.
- Full guide: https://github.com/Trinity-Cosmic-Oracle/trinity-cosmic-oracle/blob/main/skills/trinity-cosmic-oracle/SKILL.md

`;
