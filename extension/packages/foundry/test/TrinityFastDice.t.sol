// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import {FastDice} from "../contracts/trinity/FastDice.sol";
import {MockTrinityFastLane, MockUsdc} from "../contracts/trinity/MockTrinityFastLane.sol";

contract TrinityFastDiceTest is Test {
    MockUsdc usdc;
    MockTrinityFastLane fl;
    FastDice dice;
    address player = address(0xBEEF);

    function setUp() public {
        vm.warp(1_765_800_000);
        usdc = new MockUsdc();
        fl = new MockTrinityFastLane(address(usdc));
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

    function test_fundPacksWithUsdc() public {
        assertEq(usdc.decimals(), 6);
        assertEq(fl.usdc(), address(usdc));

        uint256 packCost = 2_500_000;
        usdc.mint(player, packCost);

        // Reverts without prior approval
        vm.prank(player);
        vm.expectRevert(bytes("insufficient allowance"));
        dice.fundPacksWithUsdc(1);
        assertEq(fl.drawCredits(address(dice)), 0);

        // Approving 2,500,000 units credits 50 draws and transfers USDC to Fast Lane
        vm.startPrank(player);
        assertTrue(usdc.approve(address(dice), packCost));
        dice.fundPacksWithUsdc(1);
        vm.stopPrank();

        assertEq(fl.drawCredits(address(dice)), 50);
        assertEq(usdc.balanceOf(player), 0);
        assertEq(usdc.balanceOf(address(dice)), 0);
        assertEq(usdc.balanceOf(address(fl)), packCost);
        assertEq(usdc.allowance(player, address(dice)), 0);
        assertEq(usdc.allowance(address(dice), address(fl)), 0);

        // Reverts when allowance is sufficient but balance is not
        address broke = address(0xCAFE);
        vm.startPrank(broke);
        usdc.approve(address(dice), packCost);
        vm.expectRevert(bytes("insufficient balance"));
        dice.fundPacksWithUsdc(1);
        vm.stopPrank();
    }
}
