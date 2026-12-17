# Trinity Cosmic Oracle — Scaffold-ETH 2 extension

Adds verifiable [Trinity Cosmic Oracle](https://trinityoracle.dev) randomness starters (both Scheduled v2 Raffle and Fast Lane v1 Dice callback) to a new Scaffold-ETH 2 app (Foundry).

```bash
npx create-eth@latest -e Trinity-Cosmic-Oracle/se2-extension
```

## What you get

- `packages/foundry/contracts/trinity/` — `ScheduledRaffle` + `TrinityConsumer` + `ITrinityOracleV2` + `MockTrinityOracle` (Scheduled v2), plus `FastDice` + `ITrinityFastLaneV1` + `MockTrinityFastLane` + `MockUsdc` (Fast Lane v1)
- `packages/foundry/script/DeployTrinityRaffle.s.sol` — deploys the Scheduled v2 mock + 2-minute raffle locally, or a 1-day raffle against live Scheduled v2 on Base / Arbitrum One
- `packages/foundry/script/DeployTrinityFastDice.s.sol` — deploys `MockUsdc` + `MockTrinityFastLane` + `FastDice` locally, or points `FastDice` at live `TrinityFastLaneV1` on Base / Arbitrum One
- `packages/foundry/test/TrinityRaffle.t.sol` and `TrinityFastDice.t.sol` — Foundry tests for both tiers
- `/trinity-raffle` page — enter, pay for the draw, (locally) simulate delivery, reveal the winner
- `/trinity-fast-dice` page — buy a 50-draw pack (ETH or USDC), roll dice, (locally) simulate the Fast Lane callback, test 3-minute refunds, and inspect roll results

## Try it locally

```bash
yarn chain      # terminal 1
yarn deploy     # terminal 2
yarn start      # terminal 3, open http://localhost:3000/trinity-raffle or /trinity-fast-dice
```
- **Raffle (`/trinity-raffle`)**: enter with the burner wallet, wait 2 minutes, request the draw, press "simulate oracle delivery", wait 30 seconds, reveal the winner.
- **Fast Dice (`/trinity-fast-dice`)**: buy a 50-draw pack with ETH (or mint 10.00 mock USDC locally, approve 2.50 USDC, and buy a pack with USDC), roll dice, press "simulate Fast Lane callback" to see the result, or roll again and use "fast-forward 3 min" + "Claim refund" to test the 3-minute refund path.

## Go live

```bash
yarn deploy --file DeployTrinityRaffle.s.sol --network base
# or deploy the Fast Lane v1 callback starter ($2.50 / 50 draws, ~4.5s median callback):
yarn deploy --file DeployTrinityFastDice.s.sol --network base
```
Then add `chains.base` to `targetNetworks` in `packages/nextjs/scaffold.config.ts`.

Live contracts on Base (8453) and Arbitrum One (42161):
- Scheduled v2 & Seed Anchor: `0xf6D7335C95239DD697518e575cb0caFD5560099c` ($2.50/draw, 2–3 min + 5-min finality window, 17-min refund; optionally supports **Pre-Committed Cosmic Salting** via `nonce = keccak256(abi.encode("TRINITY_COSMIC_SALT_V1", beaconPacketHash, userSalt))`, where `drand` provides 100% of unpredictability and NOAA telemetry provides verifiable physical provenance)
- Fast Lane v1: `0x71F0Ab18dc561a1c468fAaF4E27F712E7305A9D3` ($2.50 / 50 draws = $0.05/draw, ~4.5 s median EIP-2537 BLS12-381 callback, 3-min refund)

More examples & plain Markdown docs for developers and AI agents:
- Starter kit & Cosmic Salting guide: https://github.com/Trinity-Cosmic-Oracle/trinity-cosmic-oracle
- Plain Markdown / AI-crawler specs: https://trinityoracle.dev/llms-full.txt · https://trinityoracle.dev/index.md · https://trinityoracle.dev/architecture.md · https://trinityoracle.dev/beacon.md · https://trinityoracle.dev/fast-lane.md

MIT license.
