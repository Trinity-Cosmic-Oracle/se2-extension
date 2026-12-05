// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockTrinityOracle} from "../contracts/trinity/MockTrinityOracle.sol";
import {TrinityConsumer} from "../contracts/trinity/TrinityConsumer.sol";
import {ScheduledRaffle} from "../contracts/trinity/ScheduledRaffle.sol";

contract TrinityRaffleTest is Test {
    MockTrinityOracle oracle;
    uint256 fee;
    bytes32 constant RESULT = keccak256("drand quicknet round");

    function setUp() public {
        vm.warp(1_800_000_000);
        oracle = new MockTrinityOracle();
        fee = oracle.quoteEthFee();
        vm.deal(address(this), 10 ether);
    }

    receive() external payable {}

    function _finalize(bytes32 id) internal {
        vm.warp(block.timestamp + 3 minutes);
        oracle.deliver(id, RESULT);
        vm.warp(block.timestamp + oracle.challengeWindow() + 1);
    }

    // ---------- Scheduled raffle ----------
    function _raffle(uint256 entrants, uint256 winners) internal returns (ScheduledRaffle r) {
        r = new ScheduledRaffle(address(oracle), uint64(block.timestamp + 1 days), winners);
        for (uint256 i; i < entrants; ++i) {
            vm.prank(address(uint160(0x1000 + i)));
            r.enter();
        }
        vm.warp(block.timestamp + 1 days);
    }

    function test_raffle_fullFlow_distinctWinners() public {
        ScheduledRaffle r = _raffle(20, 3);
        r.startDraw{value: fee}();
        (TrinityConsumer.DrawStatus s,) = r.drawStatus(r.requestId());
        assertEq(uint8(s), uint8(TrinityConsumer.DrawStatus.Pending));
        vm.expectRevert(bytes("result not final yet"));
        r.finishDraw();
        _finalize(r.requestId());
        r.finishDraw();
        address[] memory w = r.getWinners();
        assertEq(w.length, 3);
        assertTrue(w[0] != w[1] && w[0] != w[2] && w[1] != w[2]);
        for (uint256 i; i < 3; ++i) assertTrue(r.entered(w[i]));
    }

    function test_raffle_noEntryAfterClose_noDoubleEntry() public {
        ScheduledRaffle r = new ScheduledRaffle(address(oracle), uint64(block.timestamp + 1 hours), 1);
        r.enter();
        vm.expectRevert(bytes("already entered"));
        r.enter();
        vm.warp(block.timestamp + 1 hours);
        vm.prank(address(0xBEEF));
        vm.expectRevert(bytes("closed"));
        r.enter();
    }

    function test_raffle_cannotDrawBeforeClose() public {
        ScheduledRaffle r = new ScheduledRaffle(address(oracle), uint64(block.timestamp + 1 hours), 1);
        r.enter();
        vm.expectRevert(bytes("not drawable"));
        r.startDraw{value: fee}();
    }

    function test_raffle_notFinalDuringChallengeWindow() public {
        ScheduledRaffle r = _raffle(5, 1);
        r.startDraw{value: fee}();
        oracle.deliver(r.requestId(), RESULT);
        vm.expectRevert(bytes("result not final yet"));
        r.finishDraw();
    }

    function test_raffle_rejectedResult_refundAndRedraw() public {
        ScheduledRaffle r = _raffle(5, 1);
        r.startDraw{value: fee}();
        bytes32 first = r.requestId();
        oracle.deliver(first, RESULT);
        oracle.reject(first);
        (TrinityConsumer.DrawStatus s,) = r.drawStatus(first);
        assertEq(uint8(s), uint8(TrinityConsumer.DrawStatus.Failed));
        uint256 before = address(r).balance;
        r.claimDrawRefund(first);
        assertEq(address(r).balance, before + fee, "fee came back to the raffle");
        vm.warp(block.timestamp + 1);
        r.startDraw{value: fee}();
        assertTrue(r.requestId() != first);
        _finalize(r.requestId());
        r.finishDraw();
        assertEq(r.getWinners().length, 1);
    }

    function test_raffle_overdue_refundAndOwnerWithdraw() public {
        ScheduledRaffle r = _raffle(5, 1);
        r.startDraw{value: fee}();
        vm.warp(block.timestamp + 18 minutes);
        (TrinityConsumer.DrawStatus s,) = r.drawStatus(r.requestId());
        assertEq(uint8(s), uint8(TrinityConsumer.DrawStatus.Failed));
        r.claimDrawRefund(r.requestId());
        uint256 mine = address(this).balance;
        r.withdrawFunds(0);
        assertEq(address(this).balance, mine + fee);
        vm.prank(address(0xBAD));
        vm.expectRevert(bytes("owner only"));
        r.withdrawFunds(0);
    }

    function test_raffle_overpaymentBecomesCredit() public {
        ScheduledRaffle r = _raffle(5, 1);
        r.startDraw{value: fee + 0.0005 ether}();
        assertEq(oracle.ethCredit(address(r)), 0.0005 ether);
        uint256 mine = address(this).balance;
        r.withdrawFunds(0.0005 ether);
        assertEq(address(this).balance, mine + 0.0005 ether);
    }

    function test_raffle_underpaymentReverts() public {
        ScheduledRaffle r = _raffle(5, 1);
        vm.expectRevert(bytes("fee"));
        r.startDraw{value: fee - 1}();
    }

    function test_requestUsesFixedTermsAnd17MinuteDeadline() public {
        ScheduledRaffle r = _raffle(5, 1);
        r.startDraw{value: fee}();
        (, bytes32 terms,,,,,, uint64 deadline,,,) = oracle.requests(r.requestId());
        assertEq(terms, 0x3d823e84110f9acee2dc0c0108d24732c8817cff92d838b32ac7e61bcd02f083);
        assertEq(deadline, block.timestamp + 17 minutes);
    }

    // ---------- Helper ----------
    function testFuzz_pickDistinct(bytes32 result, uint8 n_, uint8 k_) public {
        uint256 n = bound(n_, 1, 60);
        uint256 k = bound(k_, 1, n);
        Harness h = new Harness(address(oracle));
        uint256[] memory p = h.pick(result, n, k);
        assertEq(p.length, k);
        uint256 seen;
        for (uint256 i; i < k; ++i) {
            assertLt(p[i], n);
            assertEq(seen & (1 << p[i]), 0);
            seen |= 1 << p[i];
        }
    }
}

contract Harness is TrinityConsumer {
    constructor(address o) TrinityConsumer(o) {}
    function pick(bytes32 r, uint256 n, uint256 k) external pure returns (uint256[] memory) {
        return _pickDistinct(r, n, k);
    }
    function _fundsOwner() internal view override returns (address) { return address(this); }
}
