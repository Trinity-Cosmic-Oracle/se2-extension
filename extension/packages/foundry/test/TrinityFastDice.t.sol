// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {FastDice} from "../contracts/trinity/FastDice.sol";
import {MockTrinityFastLane} from "../contracts/trinity/MockTrinityFastLane.sol";

contract TrinityFastDiceTest is Test {
    MockTrinityFastLane fl;
    FastDice dice;
    address player = address(0xBEEF);

    function setUp() public {
        vm.warp(1_765_800_000);
        fl = new MockTrinityFastLane(address(0));
        dice = new FastDice(address(fl));
        vm.deal(address(this), 1 ether);
    }

    function test_fastDiceCallbackAndRefund() public {
        dice.fundPacksWithEth{value: fl.quoteEthPack(1)}(1);
        assertEq(fl.drawCredits(address(dice)), 50);

        vm.prank(player);
        uint256 reqId = dice.rollDice();
        (, uint64 targetRound,,,,,,,) = fl.requests(reqId);
        uint256[] memory ids = new uint256[](1);
        ids[0] = reqId;
        fl.fulfillRound(targetRound, hex"1234", ids);

        assertTrue(dice.settled(reqId));
        assertTrue(dice.rollOf(reqId) >= 1 && dice.rollOf(reqId) <= 6);

        // Unfulfilled request refunds +1 credit after 3 minutes
        vm.prank(player);
        uint256 stuckId = dice.rollDice();
        assertEq(fl.drawCredits(address(dice)), 48);
        vm.warp(block.timestamp + 180);
        dice.refundStuckRoll(stuckId);
        assertEq(fl.drawCredits(address(dice)), 49);
    }
}
