// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ILaunchVault {
    function specVersion() external pure returns (string memory);
    function token() external view returns (address);
    function quoteToken() external view returns (address);
    function totalAccountedQuote() external view returns (uint256);
}

interface IDirectLaunchVaultFactory {
    function specVersion() external pure returns (string memory);
    function vaultDataSchema() external pure returns (string memory);
    function tokenCreationPolicies()
        external
        pure
        returns (uint256 minTaxBps, uint256 maxTaxBps, bool requiresNativeQuote);
    function newVault(
        address token,
        address quoteToken,
        bytes calldata vaultData
    ) external returns (address vault);
}