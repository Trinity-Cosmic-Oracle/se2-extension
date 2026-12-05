# Trinity Cosmic Oracle — Scaffold-ETH 2 extension

Adds a scheduled raffle drawn with [Trinity Cosmic Oracle](https://trinityoracle.dev) randomness to a new Scaffold-ETH 2 app (Foundry).

```bash
npx create-eth@latest -e Trinity-Cosmic-Oracle/se2-extension
```

## What you get

- `packages/foundry/contracts/trinity/` — `ScheduledRaffle`, the `TrinityConsumer` base contract, the oracle interface and a local mock
- `packages/foundry/script/DeployTrinityRaffle.s.sol` — deploys the mock + a 2-minute raffle locally, or a 1-day raffle against the live oracle on Base / Arbitrum One
- `packages/foundry/test/TrinityRaffle.t.sol` — raffle tests
- `/trinity-raffle` page — enter, pay for the draw, (locally) simulate delivery, reveal the winner

## Try it locally

```bash
yarn chain      # terminal 1
yarn deploy     # terminal 2
yarn start      # terminal 3, open http://localhost:3000/trinity-raffle
```
Enter with the burner wallet, wait 2 minutes, request the draw, press "simulate oracle delivery", wait 30 seconds, reveal the winner.

## Go live

```bash
yarn deploy --file DeployTrinityRaffle.s.sol --network base
```
Then add `chains.base` to `targetNetworks` in `packages/nextjs/scaffold.config.ts`. Each draw costs a flat $2.50 (paid in ETH here, quoted on-chain) plus gas. Results usually arrive 2–3 minutes after payment and are final after a 5-minute challenge window; if nothing arrives within 17 minutes the fee can be reclaimed.

Live service contract on Base (8453) and Arbitrum One (42161): `0xf6D7335C95239DD697518e575cb0caFD5560099c`.
More examples (jury, tournament seeding, NFT reveal): https://github.com/Trinity-Cosmic-Oracle/trinity-cosmic-oracle

MIT license.
