// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./DeployHelpers.s.sol";
import {FastDice} from "../contracts/trinity/FastDice.sol";
import {MockTrinityFastLane} from "../contracts/trinity/MockTrinityFastLane.sol";

/**
 * @notice Deploys FastDice (TrinityFastLaneV1 callback starter).
 *  - Local chain (31337): deploys MockTrinityFastLane + FastDice.
 *  - Base (8453) / Arbitrum One (42161): points FastDice at live TrinityFastLaneV1 (0x71F0Ab18dc561a1c468fAaF4E27F712E7305A9D3).
 * Example:
 *   yarn deploy --file DeployTrinityFastDice.s.sol
 *   yarn deploy --file DeployTrinityFastDice.s.sol --network base
 */
contract DeployTrinityFastDice is ScaffoldETHDeploy {
    address constant TRINITY_FAST_LANE = 0x71F0Ab18dc561a1c468fAaF4E27F712E7305A9D3;

    function run() external ScaffoldEthDeployerRunner {
        address fastLane = TRINITY_FAST_LANE;
        if (block.chainid == 31337) {
            MockTrinityFastLane mock = new MockTrinityFastLane(address(0));
            fastLane = address(mock);
        } else {
            require(block.chainid == 8453 || block.chainid == 42161, "Trinity Fast Lane is live on Base and Arbitrum One");
        }
        new FastDice(fastLane);
    }
}
