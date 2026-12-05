"use client";

import { useEffect, useState } from "react";
import { Address } from "@scaffold-ui/components";
import type { NextPage } from "next";
import { formatEther, keccak256, toHex } from "viem";
import { useAccount } from "wagmi";
import { useScaffoldReadContract, useScaffoldWriteContract, useTargetNetwork } from "~~/hooks/scaffold-eth";

const STATUS = ["No draw yet", "Waiting for the oracle", "Result is final", "Draw failed: refund and retry"];

const TrinityRaffle: NextPage = () => {
  const { address } = useAccount();
  const { targetNetwork } = useTargetNetwork();
  const isLocal = targetNetwork.id === 31337;
  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000));
  useEffect(() => {
    const t = setInterval(() => setNow(Math.floor(Date.now() / 1000)), 1000);
    return () => clearInterval(t);
  }, []);

  const { data: closesAt } = useScaffoldReadContract({ contractName: "ScheduledRaffle", functionName: "closesAt" });
  const { data: entrantCount } = useScaffoldReadContract({
    contractName: "ScheduledRaffle",
    functionName: "entrantCount",
  });
  const { data: entered } = useScaffoldReadContract({
    contractName: "ScheduledRaffle",
    functionName: "entered",
    args: [address],
  });
  const { data: requestId } = useScaffoldReadContract({ contractName: "ScheduledRaffle", functionName: "requestId" });
  const { data: status } = useScaffoldReadContract({
    contractName: "ScheduledRaffle",
    functionName: "drawStatus",
    args: [requestId],
  });
  const { data: fee } = useScaffoldReadContract({ contractName: "ScheduledRaffle", functionName: "quoteDrawFee" });
  const { data: winners } = useScaffoldReadContract({ contractName: "ScheduledRaffle", functionName: "getWinners" });
  const { data: finished } = useScaffoldReadContract({ contractName: "ScheduledRaffle", functionName: "finished" });

  const { writeContractAsync: writeRaffle, isMining } = useScaffoldWriteContract({ contractName: "ScheduledRaffle" });
  const { writeContractAsync: writeMock } = useScaffoldWriteContract({ contractName: "MockTrinityOracle" });

  const open = closesAt !== undefined && now < Number(closesAt);
  const drawState = status ? Number(status[0]) : 0;
  const feeWithBuffer = fee !== undefined ? (fee * 102n) / 100n : undefined;

  return (
    <div className="flex flex-col items-center gap-6 py-10 px-4">
      <div className="max-w-xl w-full space-y-2 text-center">
        <h1 className="text-4xl font-bold">Trinity Raffle</h1>
        <p>
          A scheduled raffle drawn with Trinity Cosmic Oracle randomness: $2.50 per draw in USDC or ETH on Base and
          Arbitrum One, locked to a future public drand round.
        </p>
      </div>

      <div className="card bg-base-100 shadow-xl w-full max-w-xl">
        <div className="card-body gap-4">
          <div className="flex justify-between">
            <span>Entrants</span>
            <span className="font-bold">{entrantCount?.toString() ?? "…"}</span>
          </div>
          <div className="flex justify-between">
            <span>Entry</span>
            <span className="font-bold">
              {closesAt === undefined ? "…" : open ? `closes in ${Number(closesAt) - now}s` : "closed"}
            </span>
          </div>
          <div className="flex justify-between">
            <span>Draw</span>
            <span className="font-bold">{finished ? "Winner drawn" : STATUS[drawState]}</span>
          </div>
          <div className="flex justify-between">
            <span>Draw fee</span>
            <span className="font-bold">{fee !== undefined ? `${formatEther(fee)} ETH ($2.50)` : "…"}</span>
          </div>

          {open && (
            <button
              className="btn btn-primary"
              disabled={!address || !!entered || isMining}
              onClick={() => writeRaffle({ functionName: "enter" })}
            >
              {entered ? "You are entered" : "Enter for free"}
            </button>
          )}

          {!open && !finished && (drawState === 0 || drawState === 3) && (
            <button
              className="btn btn-primary"
              disabled={!address || !entrantCount || isMining || feeWithBuffer === undefined}
              onClick={async () => {
                if (drawState === 3 && requestId) {
                  await writeRaffle({ functionName: "claimDrawRefund", args: [requestId] });
                }
                await writeRaffle({ functionName: "startDraw", value: feeWithBuffer });
              }}
            >
              {drawState === 3 ? "Reclaim fee and draw again" : "Pay $2.50 and request the draw"}
            </button>
          )}

          {isLocal && drawState === 1 && requestId && (
            <button
              className="btn btn-secondary"
              onClick={() =>
                writeMock({ functionName: "deliver", args: [requestId, keccak256(toHex(`local-${Date.now()}`))] })
              }
            >
              Local only: simulate oracle delivery
            </button>
          )}

          {!finished && drawState === 2 && (
            <button
              className="btn btn-accent"
              disabled={isMining}
              onClick={() => writeRaffle({ functionName: "finishDraw" })}
            >
              Reveal the winner
            </button>
          )}

          {winners && winners.length > 0 && (
            <div className="flex flex-col items-center gap-2">
              <span className="font-bold">Winner</span>
              {winners.map(w => (
                <Address key={w} address={w} />
              ))}
            </div>
          )}

          <p className="text-sm opacity-70">
            On Base or Arbitrum One the result usually arrives 2–3 minutes after payment and becomes final after a
            5-minute challenge window. If nothing arrives within 17 minutes, the fee can be reclaimed. Check any order
            at{" "}
            <a className="link" href="https://trinityoracle.dev" target="_blank" rel="noreferrer">
              trinityoracle.dev
            </a>
            .
          </p>
        </div>
      </div>
    </div>
  );
};

export default TrinityRaffle;
