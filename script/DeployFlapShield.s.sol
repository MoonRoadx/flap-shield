// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../src/privacy/PrivateShareVaultFactory.sol";
import "../src/privacy/PrivateCommitLauncherFactory.sol";

interface VmDeploy {
    function envAddress(string calldata name) external returns (address);
    function startBroadcast() external;
    function stopBroadcast() external;
}

contract DeployFlapShield {
    VmDeploy constant vm = VmDeploy(address(uint160(uint256(keccak256("hevm cheat code")))));

    function run() external {
        address hub = vm.envAddress("HUB_ADDRESS");
        address guardian = vm.envAddress("GUARDIAN_ADDRESS");

        vm.startBroadcast();

        PrivateShareVaultFactory vaultFactory = new PrivateShareVaultFactory(hub, guardian);
        PrivateCommitLauncherFactory launcherFactory = new PrivateCommitLauncherFactory(
            hub,
            address(vaultFactory)
        );

        vm.stopBroadcast();

        require(address(vaultFactory) != address(0), "VaultFactory deploy failed");
        require(address(launcherFactory) != address(0), "LauncherFactory deploy failed");
    }
}
