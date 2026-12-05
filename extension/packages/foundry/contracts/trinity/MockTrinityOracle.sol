// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ITrinityOracleV2} from "./ITrinityOracleV2.sol";

/// @notice LOCAL CHAIN ONLY. Deployed automatically by DeployTrinityRaffle on chain 31337.
/// @notice Local stand-in for the live Trinity Cosmic Oracle, for tests and local chains.
///         It follows the same state machine; deliver() and reject() play the operator.
contract MockTrinityOracle is ITrinityOracleV2 {
    struct Req {
        address payer; bytes32 requestHash; bytes32 paymentId; bytes32 resultHash; uint128 amount;
        uint64 observedAt; uint64 paidAt; uint64 deliveryDeadline; uint64 challengeUntil; Asset asset; State state;
    }
    uint256 public ethFee = 0.001 ether;
    /// Live value is 5 minutes. Local demos may shorten it with setChallengeWindow.
    uint64 public challengeWindow = 5 minutes;
    mapping(bytes32 => Req) internal _r;
    mapping(address => uint256) public ethCredit;

    function setEthFee(uint256 fee) external { ethFee = fee; }
    function setChallengeWindow(uint64 window) external { challengeWindow = window; }
    function quoteEthFee() external view returns (uint256) { return ethFee; }
    function usdFeeMicros() external pure returns (uint256) { return 2_500_000; }
    function usdc() external pure returns (address) { return address(0); }

    function request(bytes32 nonce, bytes32 requestHash, uint64 deadline) external payable returns (bytes32) {
        require(msg.value >= ethFee, "fee");
        ethCredit[msg.sender] += msg.value - ethFee;
        return _open(nonce, requestHash, deadline);
    }
    function requestFromCredit(uint8 asset, bytes32 nonce, bytes32 requestHash, uint64 deadline)
        external returns (bytes32)
    {
        require(asset == 0, "mock: ETH credit only");
        require(ethCredit[msg.sender] >= ethFee, "credit");
        ethCredit[msg.sender] -= ethFee;
        return _open(nonce, requestHash, deadline);
    }
    function depositEth() external payable { ethCredit[msg.sender] += msg.value; }
    function requestWithUsdc(bytes32, bytes32, uint64) external pure returns (bytes32) { revert("mock: no USDC"); }
    function requestWithUsdcPermit(bytes32, bytes32, uint64, uint256, uint8, bytes32, bytes32)
        external pure returns (bytes32) { revert("mock: no USDC"); }
    function depositUsdc(uint256) external pure { revert("mock: no USDC"); }

    /// Operator: post a result. It becomes final after the challenge window.
    function deliver(bytes32 id, bytes32 result) external {
        Req storage q = _r[id];
        require(q.state == State.Escrowed && block.timestamp <= q.deliveryDeadline, "not deliverable");
        q.resultHash = result; q.observedAt = uint64(block.timestamp);
        q.challengeUntil = uint64(block.timestamp) + challengeWindow; q.state = State.Delivered;
    }
    /// Validator: reject a delivered result during its challenge window (fee refunded).
    function reject(bytes32 id) external {
        Req storage q = _r[id];
        require(q.state == State.Delivered && block.timestamp <= q.challengeUntil, "not challengeable");
        q.resultHash = bytes32(0); q.state = State.Refunded; ethCredit[q.payer] += q.amount;
    }
    /// Same rule as the live contract: payer only; expires if overdue, then pays the fee back.
    function claimRefund(bytes32 id) external {
        Req storage q = _r[id];
        require(q.payer == msg.sender, "payer only");
        if (q.state == State.Escrowed && block.timestamp > q.deliveryDeadline) {
            q.state = State.Refunded; ethCredit[q.payer] += q.amount;
        }
        require(q.state == State.Refunded, "no refund due");
        q.state = State.RefundWithdrawn;
        ethCredit[msg.sender] -= q.amount;
        (bool ok,) = msg.sender.call{value: q.amount}("");
        require(ok, "send");
    }
    function withdrawCredit(uint8 asset, uint256 amount) external {
        require(asset == 0 && ethCredit[msg.sender] >= amount, "credit");
        ethCredit[msg.sender] -= amount;
        (bool ok,) = msg.sender.call{value: amount}("");
        require(ok, "send");
    }
    function requests(bytes32 id) external view returns (
        address, bytes32, bytes32, bytes32, uint128, uint64, uint64, uint64, uint64, Asset, State)
    {
        Req memory q = _r[id];
        return (q.payer, q.requestHash, q.paymentId, q.resultHash, q.amount, q.observedAt, q.paidAt,
            q.deliveryDeadline, q.challengeUntil, q.asset, q.state);
    }

    function _open(bytes32 nonce, bytes32 requestHash, uint64 deadline) private returns (bytes32 id) {
        require(deadline > block.timestamp && deadline <= block.timestamp + 3 hours, "deadline");
        require(nonce != bytes32(0) && requestHash != bytes32(0), "chain-bound request required");
        bytes32 paymentId = keccak256(abi.encode(block.chainid, address(this), msg.sender, nonce, requestHash));
        id = keccak256(abi.encode(paymentId, deadline));
        require(_r[id].state == State.Unknown, "duplicate");
        _r[id] = Req(msg.sender, requestHash, paymentId, bytes32(0), uint128(ethFee), 0, uint64(block.timestamp),
            deadline, 0, Asset.Eth, State.Escrowed);
        emit Requested(id, msg.sender, paymentId, requestHash, uint64(block.timestamp), deadline, 0, ethFee);
    }
}
