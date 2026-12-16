// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ITrinityFastLaneV1, ITrinityFastCallback} from "./ITrinityFastLaneV1.sol";

/// @notice Minimal 6-decimal mock USDC for local chain (31337) testing only.
contract MockUsdc {
    string public constant name = "Mock USDC";
    string public constant symbol = "USDC";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 amount) external {
        require(to != address(0), "zero to");
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        return _transfer(msg.sender, to, amount);
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        require(allowed >= amount, "insufficient allowance");
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        return _transfer(from, to, amount);
    }

    function _transfer(address from, address to, uint256 amount) internal returns (bool) {
        require(to != address(0), "zero to");
        require(balanceOf[from] >= amount, "insufficient balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

/// @notice Minimal local test stand-in for TrinityFastLaneV1.
contract MockTrinityFastLane is ITrinityFastLaneV1 {
    uint64 public constant QUICKNET_GENESIS = 1692803367;
    uint64 public constant QUICKNET_PERIOD = 3;
    uint64 public constant QUICKNET_LEAD_SECONDS = 6;
    uint256 public constant PACK_DRAWS = 50;
    uint256 public constant PACK_USD_MICROS = 2_500_000;
    uint256 public constant DRAW_USD_MICROS = 50_000;
    uint32 public constant MAX_CALLBACK_GAS_LIMIT = 150_000;
    uint64 public constant REFUND_DELAY = 180;

    uint256 public serviceChainId;
    address payable public ownerTreasury;
    address payable public gasWallet;
    address public usdc;
    address public weth;
    bool public acceptingRequests = true;

    uint256 public ethPackPrice = 0.001 ether;
    uint256 public nextRequestId;

    mapping(address => uint256) public drawCredits;
    mapping(address => uint256) public ethRefundCredit;
    mapping(address => uint256) public usdcRefundCredit;
    mapping(uint64 => bytes32) public verifiedRounds;
    mapping(uint256 => FastRequest) internal _reqs;

    constructor(address usdc_) {
        serviceChainId = block.chainid;
        ownerTreasury = payable(msg.sender);
        gasWallet = payable(msg.sender);
        usdc = usdc_;
    }

    function ethUsdMicros() external pure returns (uint256 price, bool fromPool) {
        return (2_500_000_000, true);
    }

    function quoteEthPack(uint256 packCount) public view returns (uint256) {
        return ethPackPrice * packCount;
    }

    function quoteEthSingleDraw() public view returns (uint256) {
        return ethPackPrice / PACK_DRAWS;
    }

    function requests(uint256 requestId) external view returns (
        address consumer,
        uint64 targetRound,
        uint64 requestedAt,
        uint64 refundAfter,
        uint32 callbackGasLimit,
        Status status,
        Asset asset,
        uint128 paidAmount,
        bytes32 randomWord
    ) {
        FastRequest storage r = _reqs[requestId];
        return (r.consumer, r.targetRound, r.requestedAt, r.refundAfter, r.callbackGasLimit, r.status, r.asset, r.paidAmount, r.randomWord);
    }

    function buyPackWithEth(uint256 packCount) external payable {
        require(packCount > 0, "packCount=0");
        uint256 fee = quoteEthPack(packCount);
        require(msg.value >= fee, "insufficient eth");
        if (msg.value > fee) ethRefundCredit[msg.sender] += (msg.value - fee);
        uint256 draws = packCount * PACK_DRAWS;
        drawCredits[msg.sender] += draws;
        emit PackPurchased(msg.sender, packCount, draws, uint8(Asset.Eth), fee);
    }

    function buyPackWithUsdc(uint256 packCount) external {
        require(packCount > 0, "packCount=0");
        uint256 cost = packCount * PACK_USD_MICROS;
        if (usdc != address(0)) {
            (bool ok, bytes memory ret) = usdc.call(abi.encodeWithSignature("transferFrom(address,address,uint256)", msg.sender, address(this), cost));
            require(ok && (ret.length == 0 || abi.decode(ret, (bool))), "usdc transfer failed");
        }
        uint256 draws = packCount * PACK_DRAWS;
        drawCredits[msg.sender] += draws;
        emit PackPurchased(msg.sender, packCount, draws, uint8(Asset.Usdc), cost);
    }

    function buyPackWithUsdcPermit(uint256 packCount, uint256, uint8, bytes32, bytes32) external {
        uint256 draws = packCount * PACK_DRAWS;
        drawCredits[msg.sender] += draws;
        emit PackPurchased(msg.sender, packCount, draws, uint8(Asset.Usdc), packCount * PACK_USD_MICROS);
    }

    function requestFast(uint32 callbackGasLimit) external returns (uint256 requestId) {
        require(drawCredits[msg.sender] > 0, "no credits");
        drawCredits[msg.sender] -= 1;
        return _createRequest(msg.sender, callbackGasLimit, Asset.Credit, 0);
    }

    function requestFastWithEth(uint32 callbackGasLimit) external payable returns (uint256 requestId) {
        uint256 fee = quoteEthSingleDraw();
        require(msg.value >= fee, "insufficient eth");
        if (msg.value > fee) ethRefundCredit[msg.sender] += (msg.value - fee);
        return _createRequest(msg.sender, callbackGasLimit, Asset.Eth, fee);
    }

    function requestFastWithUsdc(uint32 callbackGasLimit) external returns (uint256 requestId) {
        return _createRequest(msg.sender, callbackGasLimit, Asset.Usdc, DRAW_USD_MICROS);
    }

    function _createRequest(address consumer, uint32 callbackGasLimit, Asset asset, uint256 paidAmount) internal returns (uint256 requestId) {
        require(acceptingRequests, "paused");
        require(callbackGasLimit <= MAX_CALLBACK_GAS_LIMIT, "callback gas exceeds cap");
        uint64 nowTs = uint64(block.timestamp);
        uint64 targetRound = nowTs <= QUICKNET_GENESIS ? 1 : uint64(((nowTs + QUICKNET_LEAD_SECONDS - QUICKNET_GENESIS + QUICKNET_PERIOD - 1) / QUICKNET_PERIOD) + 1);
        uint64 publishTime = QUICKNET_GENESIS + (targetRound - 1) * QUICKNET_PERIOD;
        uint64 refundAfter = nowTs + REFUND_DELAY;
        requestId = ++nextRequestId;
        _reqs[requestId] = FastRequest({
            consumer: consumer,
            targetRound: targetRound,
            requestedAt: nowTs,
            refundAfter: refundAfter,
            callbackGasLimit: callbackGasLimit,
            status: Status.Pending,
            asset: asset,
            paidAmount: uint128(paidAmount),
            randomWord: bytes32(0)
        });
        emit FastRequestCreated(requestId, consumer, targetRound, publishTime, callbackGasLimit, refundAfter);
    }

    function fulfillRound(uint64 round, bytes calldata sig, uint256[] calldata requestIds) external returns (uint256 fulfilled) {
        bytes32 roundSeed = verifiedRounds[round];
        if (roundSeed == bytes32(0)) {
            roundSeed = sha256(sig);
            verifiedRounds[round] = roundSeed;
            emit RoundVerified(round, roundSeed);
        }
        for (uint256 i; i < requestIds.length; ++i) {
            uint256 reqId = requestIds[i];
            FastRequest storage req = _reqs[reqId];
            if (req.status != Status.Pending || req.targetRound != round) continue;
            bytes32 randomWord = keccak256(abi.encode(block.chainid, address(this), reqId, req.consumer, round, roundSeed));
            req.status = Status.Fulfilled;
            req.randomWord = randomWord;
            ++fulfilled;
            emit FastRequestFulfilled(reqId, req.consumer, round, randomWord);
            if (req.callbackGasLimit > 0 && req.consumer.code.length > 0) {
                (bool ok,) = req.consumer.call{gas: req.callbackGasLimit}(
                    abi.encodeWithSelector(ITrinityFastCallback.trinityFulfill.selector, reqId, randomWord)
                );
                if (!ok) emit CallbackFailed(reqId, req.consumer);
            }
        }
        require(fulfilled > 0, "nothing fulfilled");
    }

    function claimFastRefund(uint256 requestId) external {
        FastRequest storage req = _reqs[requestId];
        require(req.status == Status.Pending, "not pending");
        require(block.timestamp >= req.refundAfter, "refund locked");
        req.status = Status.Refunded;
        if (req.asset == Asset.Credit) {
            drawCredits[req.consumer] += 1;
            emit FastRefunded(requestId, req.consumer, uint8(Asset.Credit), 1);
        } else if (req.asset == Asset.Eth) {
            ethRefundCredit[req.consumer] += req.paidAmount;
            emit FastRefunded(requestId, req.consumer, uint8(Asset.Eth), req.paidAmount);
        } else {
            usdcRefundCredit[req.consumer] += req.paidAmount;
            emit FastRefunded(requestId, req.consumer, uint8(Asset.Usdc), req.paidAmount);
        }
    }

    function withdrawRefundCredit(uint8 asset, uint256 amount) external {
        require(asset == uint8(Asset.Eth), "mock eth only");
        require(ethRefundCredit[msg.sender] >= amount, "insufficient credit");
        ethRefundCredit[msg.sender] -= amount;
        (bool ok,) = msg.sender.call{value: amount}("");
        require(ok, "eth transfer failed");
    }
}
