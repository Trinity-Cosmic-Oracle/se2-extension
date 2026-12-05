// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./DeployHelpers.s.sol";
import {ScheduledRaffle} from "../contracts/trinity/ScheduledRaffle.sol";
import {MockTrinityOracle} from "../contracts/trinity/MockTrinityOracle.sol";

/**
 * @notice Deploys ScheduledRaffle.
 *  - Local chain (31337): also deploys MockTrinityOracle (30-second challenge window) and a 2-minute raffle.
 *  - Base (8453) / Arbitrum One (42161): uses the live Trinity Cosmic Oracle and a 1-day raffle.
 * Example:
 *   yarn deploy --file DeployTrinityRaffle.s.sol
 *   yarn deploy --file DeployTrinityRaffle.s.sol --network base
 */
contract DeployTrinityRaffle is ScaffoldETHDeploy {
    address constant TRINITY_ORACLE = 0xf6D7335C95239DD697518e575cb0caFD5560099c;

    function run() external ScaffoldEthDeployerRunner {
        address oracle = TRINITY_ORACLE;
        uint64 closesIn = 1 days;
        if (block.chainid == 31337) {
            MockTrinityOracle mock = new MockTrinityOracle();
            mock.setChallengeWindow(30);
            oracle = address(mock);
            closesIn = 2 minutes;
        } else {
            require(block.chainid == 8453 || block.chainid == 42161, "Trinity is live on Base and Arbitrum One");
        }
        new ScheduledRaffle(oracle, uint64(block.timestamp) + closesIn, 1);
    }
}
