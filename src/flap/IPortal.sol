// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

struct LaunchTaxTokenV2Params {
    string name;
    string symbol;
    string meta;
    uint256 taxRateBps;
    address vaultFactory;
    bytes vaultData;
}

interface IPortal {
    function launchTaxTokenV2(
        LaunchTaxTokenV2Params calldata params
    ) external payable returns (address token, address vault);
}