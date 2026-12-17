// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IERC20Minimal {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 value) external returns (bool);
}

contract PrivateShareVault {
    address public immutable quoteToken;
    address public immutable creator;
    bytes32 public immutable merkleRoot;
    uint256 public immutable totalShares;

    uint256 public accountedQuote;
    uint256 public totalReceived;
    mapping(address => uint256) public claimed;

    event RevenueSynced(uint256 added, uint256 newTotalReceived);
    event RevenueClaimed(address indexed account, uint256 shareAmount, uint256 payout);

    error InvalidProof();
    error NothingToClaim();
    error TransferFailed();

    constructor(
        address _quoteToken,
        address _creator,
        bytes32 _merkleRoot,
        uint256 _totalShares
    ) {
        quoteToken = _quoteToken;
        creator = _creator;
        merkleRoot = _merkleRoot;
        totalShares = _totalShares;
    }

    receive() external payable {
        _sync();
    }

    function sync() external {
        _sync();
    }

    function _sync() internal {
        uint256 bal = quoteToken == address(0)
            ? address(this).balance
            : IERC20Minimal(quoteToken).balanceOf(address(this));

        if (bal > accountedQuote) {
            uint256 delta = bal - accountedQuote;
            totalReceived += delta;
            accountedQuote = bal;
            emit RevenueSynced(delta, totalReceived);
        }
    }

    function claim(uint256 shareAmount, bytes32[] calldata proof) external {
        _sync();

        bytes32 leaf = keccak256(abi.encodePacked(msg.sender, shareAmount));
        if (!_verify(proof, merkleRoot, leaf)) revert InvalidProof();

        uint256 entitled = (totalReceived * shareAmount) / totalShares;
        uint256 alreadyClaimed = claimed[msg.sender];
        if (entitled <= alreadyClaimed) revert NothingToClaim();

        uint256 payout = entitled - alreadyClaimed;
        claimed[msg.sender] = entitled;
        accountedQuote -= payout;

        _payout(msg.sender, payout);
        emit RevenueClaimed(msg.sender, shareAmount, payout);
    }

    function claimable(address account, uint256 shareAmount) external view returns (uint256) {
        uint256 bal = quoteToken == address(0)
            ? address(this).balance
            : IERC20Minimal(quoteToken).balanceOf(address(this));
        uint256 pending = bal > accountedQuote ? bal - accountedQuote : 0;
        uint256 effectiveTotal = totalReceived + pending;

        uint256 entitled = (effectiveTotal * shareAmount) / totalShares;
        if (entitled <= claimed[account]) return 0;
        return entitled - claimed[account];
    }

    function description() external pure returns (string memory) {
        return string(
            abi.encodePacked(
                "Flap Shield PrivateShareVault (pl-v1): 100% of vault quote revenue is distributed ",
                "pro-rata to sealed-launch participants via off-chain Merkle proofs. ",
                "No dev fee or hidden commission."
            )
        );
    }

    function _payout(address to, uint256 amount) internal {
        if (quoteToken == address(0)) {
            (bool ok, ) = to.call{value: amount}("");
            if (!ok) revert TransferFailed();
        } else {
            bool ok = IERC20Minimal(quoteToken).transfer(to, amount);
            if (!ok) revert TransferFailed();
        }
    }

    function _verify(
        bytes32[] calldata proof,
        bytes32 root,
        bytes32 leaf
    ) internal pure returns (bool) {
        bytes32 computedHash = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 proofElement = proof[i];
            if (computedHash <= proofElement) {
                computedHash = keccak256(abi.encodePacked(computedHash, proofElement));
            } else {
                computedHash = keccak256(abi.encodePacked(proofElement, computedHash));
            }
        }
        return computedHash == root;
    }
}
