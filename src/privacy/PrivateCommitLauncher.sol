// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract PrivateCommitLauncher {
    enum Phase {
        COMMIT_OPEN,
        REVEAL_OPEN,
        LAUNCHED,
        REFUNDED
    }

    address public immutable creator;
    address public immutable hub;
    address public immutable vaultFactory;
    uint256 public immutable fixedDeposit;
    uint256 public immutable minRaise;
    uint256 public immutable commitDeadline;
    uint256 public immutable revealDeadline;

    Phase public phase;
    uint256 public totalCommitments;
    uint256 public totalRevealed;
    bytes32 public merkleRoot;
    address public launchedToken;

    mapping(address => bytes32) public commitments;
    mapping(address => bool) public hasRevealed;
    mapping(address => uint256) public revealedBids;

    event Committed(address indexed bidder, bytes32 commitment);
    event Revealed(address indexed bidder, uint256 bidAmount, uint256 refund);
    event Launched(address indexed token, uint256 totalRaised, bytes32 merkleRoot);
    event RefundClaimed(address indexed bidder, uint256 amount);

    error WrongPhase();
    error InvalidDeposit();
    error AlreadyCommitted();
    error NoCommitment();
    error AlreadyRevealed();
    error InvalidReveal();
    error BidTooHigh();
    error RaiseNotMet();
    error TransferFailed();

    constructor(
        address _creator,
        address _hub,
        address _vaultFactory,
        uint256 _fixedDeposit,
        uint256 _minRaise,
        uint256 _commitDuration,
        uint256 _revealDuration
    ) {
        creator = _creator;
        hub = _hub;
        vaultFactory = _vaultFactory;
        fixedDeposit = _fixedDeposit;
        minRaise = _minRaise;
        commitDeadline = block.timestamp + _commitDuration;
        revealDeadline = commitDeadline + _revealDuration;
        phase = Phase.COMMIT_OPEN;
    }

    function currentPhase() public view returns (Phase) {
        if (phase == Phase.LAUNCHED || phase == Phase.REFUNDED) return phase;
        if (block.timestamp <= commitDeadline) return Phase.COMMIT_OPEN;
        if (block.timestamp <= revealDeadline) return Phase.REVEAL_OPEN;
        return totalRevealed >= minRaise ? Phase.REVEAL_OPEN : Phase.REFUNDED;
    }

    function commit(bytes32 commitment) external payable {
        if (block.timestamp > commitDeadline || phase != Phase.COMMIT_OPEN) revert WrongPhase();
        if (msg.value != fixedDeposit) revert InvalidDeposit();
        if (commitments[msg.sender] != bytes32(0)) revert AlreadyCommitted();

        commitments[msg.sender] = commitment;
        totalCommitments += 1;

        emit Committed(msg.sender, commitment);
    }

    function reveal(uint256 bidAmount, bytes32 salt) external {
        if (block.timestamp <= commitDeadline || block.timestamp > revealDeadline) revert WrongPhase();
        if (commitments[msg.sender] == bytes32(0)) revert NoCommitment();
        if (hasRevealed[msg.sender]) revert AlreadyRevealed();
        if (bidAmount > fixedDeposit) revert BidTooHigh();

        bytes32 expected = keccak256(abi.encodePacked(bidAmount, salt, msg.sender));
        if (expected != commitments[msg.sender]) revert InvalidReveal();

        hasRevealed[msg.sender] = true;
        revealedBids[msg.sender] = bidAmount;
        totalRevealed += bidAmount;

        uint256 refund = fixedDeposit - bidAmount;
        if (refund > 0) {
            (bool ok, ) = msg.sender.call{value: refund}("");
            if (!ok) revert TransferFailed();
        }

        emit Revealed(msg.sender, bidAmount, refund);
    }

    function finalizeLaunch(bytes32 _merkleRoot, address _launchedToken) external {
        if (block.timestamp <= revealDeadline) revert WrongPhase();
        if (phase == Phase.LAUNCHED) revert WrongPhase();
        if (totalRevealed < minRaise) revert RaiseNotMet();

        merkleRoot = _merkleRoot;
        launchedToken = _launchedToken;
        phase = Phase.LAUNCHED;

        emit Launched(_launchedToken, totalRevealed, _merkleRoot);
    }

    function claimRefundIfFailed() external {
        if (block.timestamp <= revealDeadline || totalRevealed >= minRaise) revert WrongPhase();
        uint256 amount = hasRevealed[msg.sender] ? revealedBids[msg.sender] : fixedDeposit;
        if (commitments[msg.sender] == bytes32(0) || amount == 0) revert NoCommitment();

        commitments[msg.sender] = bytes32(0);
        revealedBids[msg.sender] = 0;

        (bool ok, ) = msg.sender.call{value: amount}("");
        if (!ok) revert TransferFailed();

        emit RefundClaimed(msg.sender, amount);
    }
}
