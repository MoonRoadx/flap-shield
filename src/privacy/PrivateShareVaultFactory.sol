// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./PrivateShareVault.sol";

contract PrivateShareVaultFactory {
    address public immutable hub;
    address public immutable guardian;

    mapping(address => address) public vaultByToken;

    event VaultCreated(
        address indexed token,
        address indexed vault,
        address indexed creator,
        bytes32 merkleRoot,
        uint256 totalShares
    );

    error OnlyHub();
    error InvalidAddress();
    error InvalidVaultData();
    error InvalidLaunchKind();
    error AlreadyDeployed();

    modifier onlyHub() {
        if (msg.sender != hub) revert OnlyHub();
        _;
    }

    constructor(address _hub, address _guardian) {
        if (_hub == address(0)) revert InvalidAddress();
        hub = _hub;
        guardian = _guardian;
    }

    function factorySpecVersion() external pure returns (string memory) {
        return "pl-v1";
    }

    function isQuoteTokenSupported(address) external pure returns (bool) {
        return true;
    }

    function newVault(
        address token,
        address creator,
        uint8 launchKind,
        address quoteToken,
        bytes calldata vaultData
    ) external onlyHub returns (address vault) {
        if (token == address(0) || creator == address(0)) revert InvalidAddress();
        if (launchKind != 0) revert InvalidLaunchKind();
        if (vaultByToken[token] != address(0)) revert AlreadyDeployed();
        if (vaultData.length != 64) revert InvalidVaultData();

        (bytes32 merkleRoot, uint256 totalShares) = abi.decode(vaultData, (bytes32, uint256));
        if (merkleRoot == bytes32(0) || totalShares == 0) revert InvalidVaultData();

        PrivateShareVault v = new PrivateShareVault(quoteToken, creator, merkleRoot, totalShares);
        vault = address(v);
        vaultByToken[token] = vault;

        emit VaultCreated(token, vault, creator, merkleRoot, totalShares);
    }
}
