// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ILaunchVault} from "../flap/ILaunchVaultSpec.sol";

contract PrivateShareVault is ILaunchVault {
    address public immutable override token;
    address public immutable override quoteToken;
    bytes32 public immutable merkleRoot;
    uint256 public immutable totalShares;

    uint256 public override totalAccountedQuote;
    uint256 public lastTrackedBalance;
    uint256 public accQuotePerShare;
    mapping(address => uint256) public claimedAmount;

    uint256 private constant PRECISION = 1e18;
    bool private locked;

    event TaxSynced(uint256 delta, uint256 totalAccounted);
    event RevenueClaimed(address indexed claimant, uint256 shareWeight, uint256 amount);

    modifier nonReentrant() {
        require(!locked, "REENTRANT");
        locked = true;
        _;
        locked = false;
    }

    constructor(
        address _token,
        address _quoteToken,
        bytes32 _merkleRoot,
        uint256 _totalShares
    ) {
        require(_token != address(0), "ZERO_TOKEN");
        require(_merkleRoot != bytes32(0), "ZERO_ROOT");
        require(_totalShares > 0, "ZERO_SHARES");
        token = _token;
        quoteToken = _quoteToken;
        merkleRoot = _merkleRoot;
        totalShares = _totalShares;
    }

    receive() external payable {}

    function specVersion() external pure override returns (string memory) {
        return "pl-v1";
    }

    function sync() public {
        uint256 bal = address(this).balance;
        if (bal > lastTrackedBalance) {
            uint256 delta = bal - lastTrackedBalance;
            totalAccountedQuote += delta;
            accQuotePerShare += (delta * PRECISION) / totalShares;
            lastTrackedBalance = bal;
            emit TaxSynced(delta, totalAccountedQuote);
        }
    }

    function claim(uint256 shareWeight, bytes32[] calldata proof) external nonReentrant {
        require(shareWeight > 0, "ZERO_WEIGHT");
        bytes32 leaf = keccak256(abi.encodePacked(msg.sender, shareWeight));
        require(_verifyProof(proof, merkleRoot, leaf), "INVALID_MERKLE_PROOF");

        sync();

        uint256 entitled = (shareWeight * accQuotePerShare) / PRECISION;
        uint256 alreadyClaimed = claimedAmount[msg.sender];
        require(entitled > alreadyClaimed, "NOTHING_TO_CLAIM");

        uint256 payout = entitled - alreadyClaimed;
        claimedAmount[msg.sender] = entitled;

        (bool ok, ) = msg.sender.call{value: payout}("");
        require(ok, "TRANSFER_FAILED");

        lastTrackedBalance = address(this).balance;
        emit RevenueClaimed(msg.sender, shareWeight, payout);
    }

    function _verifyProof(
        bytes32[] calldata proof,
        bytes32 root,
        bytes32 leaf
    ) internal pure returns (bool) {
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 el = proof[i];
            if (computed <= el) {
                computed = keccak256(abi.encodePacked(computed, el));
            } else {
                computed = keccak256(abi.encodePacked(el, computed));
            }
        }
        return computed == root;
    }
}