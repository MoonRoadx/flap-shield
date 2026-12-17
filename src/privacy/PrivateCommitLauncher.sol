// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPortal, LaunchTaxTokenV2Params} from "../flap/IPortal.sol";

contract PrivateCommitLauncher {
    uint256 public constant LAUNCH_GRACE_PERIOD = 3 days;

    address public immutable hub;
    address public immutable vaultFactory;
    address public immutable creator;
    uint256 public immutable fixedDeposit;
    uint256 public immutable commitEnd;
    uint256 public immutable revealEnd;
    uint256 public immutable graduationFloor;

    uint256 public commitCount;
    uint256 public totalRevealed;
    bool public launched;
    bytes32 public anchoredMerkleRoot;
    address public launchedToken;
    address public launchedVault;

    mapping(address => bytes32) public commitments;
    mapping(address => bool) public revealed;
    mapping(address => uint256) public revealedBids;
    mapping(address => bool) public refunded;

    bool private locked;

    event BidCommitted(address indexed bidder, bytes32 commitHash);
    event BidRevealed(address indexed bidder, uint256 bidAmount, uint256 refundAmount);
    event LaunchRefunded(address indexed bidder, uint256 amount);
    event PoolLaunched(
        address indexed token,
        address indexed vault,
        bytes32 merkleRoot,
        uint256 totalRaised
    );

    modifier nonReentrant() {
        require(!locked, "REENTRANT");
        locked = true;
        _;
        locked = false;
    }

    constructor(
        address _hub,
        address _vaultFactory,
        address _creator,
        uint256 _fixedDeposit,
        uint256 _commitEnd,
        uint256 _revealEnd,
        uint256 _graduationFloor
    ) {
        require(_hub != address(0) && _vaultFactory != address(0) && _creator != address(0), "ZERO_ADDR");
        require(_fixedDeposit > 0, "ZERO_DEPOSIT");
        require(_revealEnd > _commitEnd, "BAD_WINDOWS");
        hub = _hub;
        vaultFactory = _vaultFactory;
        creator = _creator;
        fixedDeposit = _fixedDeposit;
        commitEnd = _commitEnd;
        revealEnd = _revealEnd;
        graduationFloor = _graduationFloor;
    }

    function commit(bytes32 commitHash) external payable {
        require(block.timestamp < commitEnd, "COMMIT_CLOSED");
        require(msg.value == fixedDeposit, "EXACT_FIXED_DEPOSIT");
        require(commitHash != bytes32(0), "EMPTY_HASH");
        require(commitments[msg.sender] == bytes32(0), "ALREADY_COMMITTED");

        commitments[msg.sender] = commitHash;
        commitCount += 1;
        emit BidCommitted(msg.sender, commitHash);
    }

    function reveal(uint256 bidAmount, bytes32 salt) external nonReentrant {
        require(block.timestamp >= commitEnd && block.timestamp < revealEnd, "REVEAL_CLOSED");
        bytes32 expected = commitments[msg.sender];
        require(expected != bytes32(0), "NO_COMMIT");
        require(!revealed[msg.sender], "ALREADY_REVEALED");
        require(bidAmount > 0 && bidAmount <= fixedDeposit, "INVALID_BID");

        bytes32 computed = keccak256(abi.encodePacked(bidAmount, salt, msg.sender));
        require(computed == expected, "HASH_MISMATCH");

        revealed[msg.sender] = true;
        revealedBids[msg.sender] = bidAmount;
        totalRevealed += bidAmount;

        uint256 refund = fixedDeposit - bidAmount;
        if (refund > 0) {
            (bool ok, ) = msg.sender.call{value: refund}("");
            require(ok, "REFUND_FAILED");
        }
        emit BidRevealed(msg.sender, bidAmount, refund);
    }

    function finalizeLaunch(
        string calldata name,
        string calldata symbol,
        string calldata meta,
        uint256 taxRateBps,
        bytes32 merkleRoot
    ) external nonReentrant returns (address token, address vault) {
        require(msg.sender == creator, "ONLY_CREATOR");
        require(block.timestamp >= revealEnd, "REVEAL_NOT_ENDED");
        require(block.timestamp < revealEnd + LAUNCH_GRACE_PERIOD, "LAUNCH_EXPIRED");
        require(!launched, "ALREADY_LAUNCHED");
        require(totalRevealed >= graduationFloor, "BELOW_FLOOR");
        require(merkleRoot != bytes32(0), "ZERO_ROOT");

        launched = true;
        anchoredMerkleRoot = merkleRoot;

        LaunchTaxTokenV2Params memory params = LaunchTaxTokenV2Params({
            name: name,
            symbol: symbol,
            meta: meta,
            taxRateBps: taxRateBps,
            vaultFactory: vaultFactory,
            vaultData: abi.encode(merkleRoot, totalRevealed)
        });

        (token, vault) = IPortal(hub).launchTaxTokenV2{value: totalRevealed}(params);
        launchedToken = token;
        launchedVault = vault;

        emit PoolLaunched(token, vault, merkleRoot, totalRevealed);
    }

    function refundFailedLaunch() external nonReentrant {
        require(!launched, "ALREADY_LAUNCHED");
        require(block.timestamp >= revealEnd, "REVEAL_NOT_ENDED");
        bool belowFloor = totalRevealed < graduationFloor;
        bool launchExpired = block.timestamp >= revealEnd + LAUNCH_GRACE_PERIOD;
        require(belowFloor || launchExpired, "LAUNCH_STILL_ACTIVE");
        require(commitments[msg.sender] != bytes32(0), "NO_COMMIT");
        require(!refunded[msg.sender], "ALREADY_REFUNDED");

        refunded[msg.sender] = true;
        uint256 amount = revealed[msg.sender] ? revealedBids[msg.sender] : fixedDeposit;
        require(amount > 0, "NOTHING_TO_REFUND");

        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "REFUND_FAILED");
        emit LaunchRefunded(msg.sender, amount);
    }
}