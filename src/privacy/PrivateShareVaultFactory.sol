// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IDirectLaunchVaultFactory} from "../flap/ILaunchVaultSpec.sol";
import {PrivateShareVault} from "./PrivateShareVault.sol";

contract PrivateShareVaultFactory is IDirectLaunchVaultFactory {
    address public immutable hub;

    event VaultCreated(
        address indexed vault,
        address indexed token,
        bytes32 merkleRoot,
        uint256 totalShares
    );

    modifier onlyHub() {
        require(msg.sender == hub, "ONLY_HUB");
        _;
    }

    constructor(address _hub) {
        require(_hub != address(0), "ZERO_HUB");
        hub = _hub;
    }

    function specVersion() external pure override returns (string memory) {
        return "pl-v1";
    }

    function vaultDataSchema() external pure override returns (string memory) {
        return "abi.encode(bytes32 merkleRoot, uint256 totalShares)";
    }

    function tokenCreationPolicies()
        external
        pure
        override
        returns (uint256 minTaxBps, uint256 maxTaxBps, bool requiresNativeQuote)
    {
        return (100, 1000, true);
    }

    function newVault(
        address token,
        address quoteToken,
        bytes calldata vaultData
    ) external override onlyHub returns (address vault) {
        (bytes32 merkleRoot, uint256 totalShares) = abi.decode(vaultData, (bytes32, uint256));
        PrivateShareVault v = new PrivateShareVault(token, quoteToken, merkleRoot, totalShares);
        vault = address(v);
        emit VaultCreated(vault, token, merkleRoot, totalShares);
    }
}