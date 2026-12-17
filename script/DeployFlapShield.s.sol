// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {PrivateShareVaultFactory} from "../src/privacy/PrivateShareVaultFactory.sol";
import {PrivateCommitLauncher} from "../src/privacy/PrivateCommitLauncher.sol";

interface Vm {
    function envAddress(string calldata) external view returns (address);
    function startBroadcast() external;
    function stopBroadcast() external;
}

contract DeployFlapShield {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function run() external returns (PrivateShareVaultFactory factory, PrivateCommitLauncher launcher) {
        address hub = vm.envAddress("FLAP_HUB_ADDRESS");
        address creator = vm.envAddress("CREATOR_ADDRESS");

        vm.startBroadcast();
        factory = new PrivateShareVaultFactory(hub);
        launcher = new PrivateCommitLauncher(
            hub,
            address(factory),
            creator,
            0.10 ether,
            block.timestamp + 1 days,
            block.timestamp + 2 days,
            0.10 ether
        );
        vm.stopBroadcast();
    }
}