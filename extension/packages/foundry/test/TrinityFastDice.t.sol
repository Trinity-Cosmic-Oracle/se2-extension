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

    function test_fundPacksWithUsdc() public {
        MockUsdc usdc = new MockUsdc();
        MockTrinityFastLane usdcFl = new MockTrinityFastLane(address(usdc));
        FastDice usdcDice = new FastDice(address(usdcFl));

        uint256 packCost = 2_500_000;
        usdc.mint(player, packCost);

        // Reverts without prior approval
        vm.prank(player);
        vm.expectRevert(bytes("insufficient allowance"));
        usdcDice.fundPacksWithUsdc(1);
        assertEq(usdcFl.drawCredits(address(usdcDice)), 0);

        // Approving 2,500,000 units credits 50 draws and transfers USDC to Fast Lane
        vm.startPrank(player);
        usdc.approve(address(usdcDice), packCost);
        usdcDice.fundPacksWithUsdc(1);
        vm.stopPrank();

        assertEq(usdcFl.drawCredits(address(usdcDice)), 50);
        assertEq(usdc.balanceOf(player), 0);
        assertEq(usdc.balanceOf(address(usdcDice)), 0);
        assertEq(usdc.balanceOf(address(usdcFl)), packCost);
        assertEq(usdc.allowance(player, address(usdcDice)), 0);
        assertEq(usdc.allowance(address(usdcDice), address(usdcFl)), 0);
    }
}

contract MockUsdc {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        require(allowed >= amount, "insufficient allowance");
        require(balanceOf[from] >= amount, "insufficient balance");
        allowance[from][msg.sender] = allowed - amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}
