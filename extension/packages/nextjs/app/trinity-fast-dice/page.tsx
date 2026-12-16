"use client";

import { useEffect, useState } from "react";
import { Address } from "@scaffold-ui/components";
import type { NextPage } from "next";
import { formatEther, keccak256, toHex } from "viem";
import { useAccount, useBlock, usePublicClient, useReadContract } from "wagmi";
import {
  useDeployedContractInfo,
  useScaffoldReadContract,
  useScaffoldWatchContractEvent,
  useScaffoldWriteContract,
  useTargetNetwork,
} from "~~/hooks/scaffold-eth";

const FAST_LANE_ABI = [
  {
    type: "function",
    name: "drawCredits",
    stateMutability: "view",
    inputs: [{ name: "account", type: "address" }],
    outputs: [{ name: "", type: "uint256" }],
  },
  {
    type: "function",
    name: "quoteEthPack",
    stateMutability: "view",
    inputs: [{ name: "packCount", type: "uint256" }],
    outputs: [{ name: "feeWei", type: "uint256" }],
  },
  {
    type: "function",
    name: "quoteEthSingleDraw",
    stateMutability: "view",
    inputs: [],
    outputs: [{ name: "feeWei", type: "uint256" }],
  },
  {
    type: "function",
    name: "nextRequestId",
    stateMutability: "view",
    inputs: [],
    outputs: [{ name: "", type: "uint256" }],
  },
  {
    type: "function",
    name: "requests",
    stateMutability: "view",
    inputs: [{ name: "requestId", type: "uint256" }],
    outputs: [
      { name: "consumer", type: "address" },
      { name: "targetRound", type: "uint64" },
      { name: "requestedAt", type: "uint64" },
      { name: "refundAfter", type: "uint64" },
      { name: "callbackGasLimit", type: "uint32" },
      { name: "status", type: "uint8" },
      { name: "asset", type: "uint8" },
      { name: "paidAmount", type: "uint128" },
      { name: "randomWord", type: "bytes32" },
    ],
  },
] as const;

const REQUEST_STATUS = ["Unknown", "Waiting for callback", "Fulfilled", "Refunded"];
const DICE_FACES = ["", "⚀", "⚁", "⚂", "⚃", "⚄", "⚅"];

type RollEntry = {
  requestId: string;
  player?: string;
  roll?: number;
};

const TrinityFastDice: NextPage = () => {
  const { address } = useAccount();
  const { targetNetwork } = useTargetNetwork();
  const publicClient = usePublicClient();
  const isLocal = targetNetwork.id === 31337;

  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000));
  const [recentRolls, setRecentRolls] = useState<RollEntry[]>([]);
  const [selectedRequestId, setSelectedRequestId] = useState<bigint | undefined>(undefined);
  const [isWarping, setIsWarping] = useState(false);

  useEffect(() => {
    const t = setInterval(() => setNow(Math.floor(Date.now() / 1000)), 1000);
    return () => clearInterval(t);
  }, []);

  const { data: latestBlock, refetch: refetchBlock } = useBlock({
    watch: true,
    chainId: targetNetwork.id,
  });

  const { data: fastDiceInfo } = useDeployedContractInfo({ contractName: "FastDice" });
  const fastDiceAddress = fastDiceInfo?.address;
  const storageKey = fastDiceAddress ? `trinity-fast-dice:${targetNetwork.id}:${fastDiceAddress}` : undefined;

  useEffect(() => {
    if (!storageKey) return;
    try {
      const raw = window.localStorage.getItem(storageKey);
      if (raw) {
        const parsed = JSON.parse(raw) as RollEntry[];
        if (Array.isArray(parsed)) setRecentRolls(parsed);
      }
    } catch {
      // Ignore malformed storage entries
    }
  }, [storageKey]);

  const upsertRoll = (entry: RollEntry) => {
    setRecentRolls(prev => {
      const existing = prev.find(item => item.requestId === entry.requestId);
      const merged: RollEntry = {
        requestId: entry.requestId,
        player: entry.player ?? existing?.player,
        roll: entry.roll ?? existing?.roll,
      };
      const next = [merged, ...prev.filter(item => item.requestId !== entry.requestId)]
        .sort((a, b) => (BigInt(b.requestId) > BigInt(a.requestId) ? 1 : -1))
        .slice(0, 12);
      if (storageKey) {
        try {
          window.localStorage.setItem(storageKey, JSON.stringify(next));
        } catch {
          // Ignore storage quota errors
        }
      }
      return next;
    });
  };

  const { data: fastLaneAddress } = useScaffoldReadContract({
    contractName: "FastDice",
    functionName: "fastLane",
  });

  const { data: drawCredits, refetch: refetchCredits } = useReadContract({
    address: fastLaneAddress,
    abi: FAST_LANE_ABI,
    functionName: "drawCredits",
    args: fastDiceAddress ? [fastDiceAddress] : undefined,
    chainId: targetNetwork.id,
    query: {
      enabled: Boolean(fastLaneAddress && fastDiceAddress),
      refetchInterval: 3000,
    },
  });

  const { data: packFee } = useReadContract({
    address: fastLaneAddress,
    abi: FAST_LANE_ABI,
    functionName: "quoteEthPack",
    args: [1n],
    chainId: targetNetwork.id,
    query: {
      enabled: Boolean(fastLaneAddress),
      refetchInterval: 15000,
    },
  });

  const { data: singleDrawFee } = useReadContract({
    address: fastLaneAddress,
    abi: FAST_LANE_ABI,
    functionName: "quoteEthSingleDraw",
    chainId: targetNetwork.id,
    query: {
      enabled: Boolean(fastLaneAddress),
      refetchInterval: 15000,
    },
  });

  const { data: nextRequestId, refetch: refetchNextRequestId } = useReadContract({
    address: fastLaneAddress,
    abi: FAST_LANE_ABI,
    functionName: "nextRequestId",
    chainId: targetNetwork.id,
    query: {
      enabled: Boolean(fastLaneAddress),
      refetchInterval: 3000,
    },
  });

  useScaffoldWatchContractEvent({
    contractName: "FastDice",
    eventName: "DiceRequested",
    onLogs: logs => {
      for (const log of logs) {
        const reqId = log.args.requestId;
        if (reqId === undefined) continue;
        upsertRoll({ requestId: reqId.toString(), player: log.args.player });
        setSelectedRequestId(reqId);
      }
      void refetchCredits();
      void refetchNextRequestId();
    },
  });

  useScaffoldWatchContractEvent({
    contractName: "FastDice",
    eventName: "DiceRolled",
    onLogs: logs => {
      for (const log of logs) {
        const reqId = log.args.requestId;
        if (reqId === undefined) continue;
        upsertRoll({
          requestId: reqId.toString(),
          player: log.args.player,
          roll: log.args.roll !== undefined ? Number(log.args.roll) : undefined,
        });
      }
    },
  });

  const latestTrackedId = recentRolls[0] ? BigInt(recentRolls[0].requestId) : undefined;
  const fallbackLocalId = isLocal && nextRequestId && nextRequestId > 0n ? nextRequestId : undefined;
  const activeRequestId = selectedRequestId ?? latestTrackedId ?? fallbackLocalId;

  const { data: activeRequest, refetch: refetchRequest } = useReadContract({
    address: fastLaneAddress,
    abi: FAST_LANE_ABI,
    functionName: "requests",
    args: activeRequestId !== undefined ? [activeRequestId] : undefined,
    chainId: targetNetwork.id,
    query: {
      enabled: Boolean(fastLaneAddress && activeRequestId !== undefined),
      refetchInterval: 2000,
    },
  });

  const { data: activeSettled } = useScaffoldReadContract({
    contractName: "FastDice",
    functionName: "settled",
    args: [activeRequestId],
  });

  const { data: activeRoll } = useScaffoldReadContract({
    contractName: "FastDice",
    functionName: "rollOf",
    args: [activeRequestId],
  });

  const { data: activePlayer } = useScaffoldReadContract({
    contractName: "FastDice",
    functionName: "playerOf",
    args: [activeRequestId],
  });

  const { writeContractAsync: writeDice, isMining: isDiceMining } = useScaffoldWriteContract({
    contractName: "FastDice",
  });
  const { writeContractAsync: writeMockFastLane, isMining: isMockMining } = useScaffoldWriteContract({
    contractName: "MockTrinityFastLane",
  });

  const isBusy = isDiceMining || isMockMining || isWarping;
  const packFeeWithBuffer = packFee !== undefined ? (packFee * 102n) / 100n : undefined;
  const singleDrawFeeWithBuffer = singleDrawFee !== undefined ? (singleDrawFee * 102n) / 100n : undefined;

  const targetRound = activeRequest ? activeRequest[1] : undefined;
  const refundAfter = activeRequest ? Number(activeRequest[3]) : undefined;
  const requestStatus = activeRequest ? Number(activeRequest[5]) : 0;

  const chainTimestamp = latestBlock?.timestamp ? Number(latestBlock.timestamp) : 0;
  const effectiveNow = Math.max(now, chainTimestamp);
  const secondsUntilRefund = refundAfter !== undefined ? Math.max(0, refundAfter - effectiveNow) : undefined;
  const canClaimRefund = requestStatus === 1 && refundAfter !== undefined && effectiveNow >= refundAfter;

  const handleLocalFastForward = async () => {
    if (!isLocal || !publicClient) return;
    setIsWarping(true);
    try {
      const request = publicClient.request as (args: { method: string; params?: unknown[] }) => Promise<unknown>;
      await request({ method: "evm_increaseTime", params: [180] });
      await request({ method: "evm_mine", params: [] });
      await Promise.all([refetchBlock(), refetchRequest(), refetchCredits()]);
    } finally {
      setIsWarping(false);
    }
  };

  return (
    <div className="flex flex-col items-center gap-6 py-10 px-4">
      <div className="max-w-xl w-full space-y-2 text-center">
        <h1 className="text-4xl font-bold">Trinity Fast Dice</h1>
        <p>
          A push-callback dice starter powered by Trinity Fast Lane v1: $2.50 for 50 prepaid draws ($0.05/draw) on Base
          and Arbitrum One, verified on-chain with EIP-2537 BLS12-381 (~4.5 s median callback, 3-minute refund).
        </p>
      </div>

      <div className="card bg-base-100 shadow-xl w-full max-w-xl">
        <div className="card-body gap-4">
          <div className="flex justify-between">
            <span>Prepaid draw credits</span>
            <span className="font-bold">{drawCredits !== undefined ? `${drawCredits.toString()} draws` : "…"}</span>
          </div>
          <div className="flex justify-between">
            <span>50-draw pack price</span>
            <span className="font-bold">{packFee !== undefined ? `${formatEther(packFee)} ETH ($2.50)` : "…"}</span>
          </div>
          <div className="flex justify-between">
            <span>Single draw price</span>
            <span className="font-bold">
              {singleDrawFee !== undefined ? `${formatEther(singleDrawFee)} ETH ($0.05)` : "…"}
            </span>
          </div>

          <div className="flex flex-col sm:flex-row gap-2">
            <button
              className="btn btn-primary flex-1"
              disabled={!address || isBusy || packFeeWithBuffer === undefined}
              onClick={async () => {
                await writeDice({
                  functionName: "fundPacksWithEth",
                  args: [1n],
                  value: packFeeWithBuffer,
                });
                await refetchCredits();
              }}
            >
              Buy 50-draw pack ($2.50)
            </button>
            <button
              className="btn btn-secondary flex-1"
              disabled={!address || isBusy || !drawCredits || drawCredits === 0n}
              onClick={async () => {
                await writeDice({ functionName: "rollDice" });
                await Promise.all([refetchCredits(), refetchNextRequestId()]);
              }}
            >
              Roll dice (1 credit)
            </button>
          </div>

          <button
            className="btn btn-outline btn-sm"
            disabled={!address || isBusy || singleDrawFeeWithBuffer === undefined}
            onClick={async () => {
              await writeDice({
                functionName: "rollDiceWithEth",
                value: singleDrawFeeWithBuffer,
              });
              await refetchNextRequestId();
            }}
          >
            Or pay per roll ($0.05 ETH)
          </button>

          {activeRequestId !== undefined && (
            <div className="rounded-xl bg-base-200 p-4 space-y-3">
              <div className="flex justify-between items-center">
                <span className="font-bold">Request #{activeRequestId.toString()}</span>
                <span className="badge badge-outline">{REQUEST_STATUS[requestStatus] ?? "Unknown"}</span>
              </div>

              {targetRound !== undefined && (
                <div className="flex justify-between text-sm">
                  <span>Target drand round</span>
                  <span className="font-mono">{targetRound.toString()}</span>
                </div>
              )}

              {activePlayer && (
                <div className="flex justify-between items-center text-sm">
                  <span>Player</span>
                  <Address address={activePlayer} />
                </div>
              )}

              {activeSettled && activeRoll !== undefined && Number(activeRoll) > 0 && (
                <div className="flex flex-col items-center py-2">
                  <span className="text-6xl leading-none">{DICE_FACES[Number(activeRoll)]}</span>
                  <span className="text-lg font-bold mt-1">Rolled a {Number(activeRoll)}</span>
                </div>
              )}

              {isLocal && requestStatus === 1 && targetRound !== undefined && (
                <button
                  className="btn btn-accent w-full"
                  disabled={isBusy}
                  onClick={async () => {
                    await writeMockFastLane({
                      functionName: "fulfillRound",
                      args: [targetRound, keccak256(toHex(`local-${Date.now()}`)), [activeRequestId]],
                    });
                    await refetchRequest();
                  }}
                >
                  Local only: simulate Fast Lane callback
                </button>
              )}

              {requestStatus === 1 && (
                <div className="flex flex-col gap-2">
                  <div className="flex justify-between text-sm">
                    <span>3-minute refund window</span>
                    <span className="font-semibold">
                      {canClaimRefund
                        ? "Unlocked"
                        : secondsUntilRefund !== undefined
                          ? `unlocks in ${secondsUntilRefund}s`
                          : "…"}
                    </span>
                  </div>

                  <div className="flex flex-col sm:flex-row gap-2">
                    {isLocal && !canClaimRefund && (
                      <button
                        className="btn btn-outline btn-sm flex-1"
                        disabled={isBusy}
                        onClick={handleLocalFastForward}
                      >
                        Local only: fast-forward 3 min
                      </button>
                    )}
                    <button
                      className="btn btn-warning btn-sm flex-1"
                      disabled={!address || isBusy || !canClaimRefund}
                      onClick={async () => {
                        await writeDice({
                          functionName: "refundStuckRoll",
                          args: [activeRequestId],
                        });
                        await Promise.all([refetchRequest(), refetchCredits()]);
                      }}
                    >
                      Claim refund (+1 credit)
                    </button>
                  </div>
                </div>
              )}
            </div>
          )}

          {recentRolls.length > 0 && (
            <div className="space-y-2">
              <div className="text-sm font-semibold">Recent rolls</div>
              <div className="overflow-x-auto">
                <table className="table table-xs">
                  <thead>
                    <tr>
                      <th>ID</th>
                      <th>Player</th>
                      <th>Outcome</th>
                    </tr>
                  </thead>
                  <tbody>
                    {recentRolls.slice(0, 8).map(item => {
                      const isSelected = activeRequestId?.toString() === item.requestId;
                      return (
                        <tr
                          key={item.requestId}
                          className={`cursor-pointer ${isSelected ? "active" : "hover"}`}
                          onClick={() => setSelectedRequestId(BigInt(item.requestId))}
                        >
                          <td className="font-mono">#{item.requestId}</td>
                          <td>{item.player ? <Address address={item.player} /> : "—"}</td>
                          <td>
                            {item.roll !== undefined ? (
                              <span className="font-bold">
                                {DICE_FACES[item.roll]} {item.roll}
                              </span>
                            ) : (
                              <span className="opacity-70">Pending / Refunded</span>
                            )}
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </div>
          )}

          <p className="text-sm opacity-70">
            On Base or Arbitrum One, <code>TrinityFastLaneV1</code> (
            <code>0x71F0Ab18dc561a1c468fAaF4E27F712E7305A9D3</code>) verifies the drand quicknet BLS12-381 signature
            on-chain and pushes <code>trinityFulfill</code> in ~4.5 seconds. If a request is not fulfilled within 3
            minutes, anyone can reclaim the credit or ETH. Learn more at{" "}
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

export default TrinityFastDice;
