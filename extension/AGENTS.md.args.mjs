export const extraSections = `## Trinity Cosmic Oracle randomness

This project includes both Trinity Cosmic Oracle starters (\`packages/foundry/contracts/trinity/\`):
- **Scheduled Raffle (Scheduled v2, pull model):** \`ScheduledRaffle.sol\`, page \`/trinity-raffle\`, live contract \`0xf6D7335C95239DD697518e575cb0caFD5560099c\` ($2.50 flat per draw, 2-3 min + 5-min challenge window, 17-min refund).
- **Fast Dice (Fast Lane v1, ~4.5 s callback):** \`FastDice.sol\`, \`DeployTrinityFastDice.s.sol\`, page \`/trinity-fast-dice\`, live contract \`0x71F0Ab18dc561a1c468fAaF4E27F712E7305A9D3\` (50-draw $2.50 packs / $0.05 single, EIP-2537 BLS12-381 verification, \`trinityFulfill\` callback capped at 150,000 gas, 3-min refund).

Rules:
- Scheduled v2: request with \`_requestRandomness(msg.value)\`, then read \`drawStatus(requestId)\` and act only on \`Ready\`. Keep \`SOURCE_TERMS_HASH\` fixed; freeze inputs before requesting. Optional **Pre-Committed Cosmic Salting** computes \`nonce = keccak256(abi.encode("TRINITY_COSMIC_SALT_V1", beaconPacketHash, userSalt))\` at payment time (\`drand\` provides 100% of unpredictability; NOAA telemetry provides physical provenance).
- Fast Lane v1: prepay packs with \`buyPackWithEth\` / \`buyPackWithUsdc\`, call \`requestFast(callbackGasLimit)\` with \`callbackGasLimit <= 150_000\`, and verify \`msg.sender == address(fastLane)\` inside \`trinityFulfill\`.
- \`MockTrinityOracle\` and \`MockTrinityFastLane\` are for the local chain (31337) only.
- Full guide & Markdown specs: https://github.com/Trinity-Cosmic-Oracle/trinity-cosmic-oracle/blob/main/skills/trinity-cosmic-oracle/SKILL.md · https://trinityoracle.dev/llms-full.txt · https://trinityoracle.dev/architecture.md

`;
