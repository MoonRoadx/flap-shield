// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./PrivateCommitLauncher.sol";

contract PrivateCommitLauncherFactory {
    address public immutable hub;
    address public immutable vaultFactory;

    address[] public allLaunchers;

    event LauncherCreated(address indexed launcher, address indexed creator, uint256 fixedDeposit, uint256 minRaise);

    constructor(address _hub, address _vaultFactory) {
        hub = _hub;
        vaultFactory = _vaultFactory;
    }

    function createLauncher(
        uint256 fixedDeposit,
        uint256 minRaise,
        uint256 commitDuration,
        uint256 revealDuration
    ) external returns (address launcher) {
        PrivateCommitLauncher l = new PrivateCommitLauncher(
            msg.sender,
            hub,
            vaultFactory,
            fixedDeposit,
            minRaise,
            commitDuration,
            revealDuration
        );
        launcher = address(l);
        allLaunchers.push(launcher);
        emit LauncherCreated(launcher, msg.sender, fixedDeposit, minRaise);
    }

    function launcherCount() external view returns (uint256) {
        return allLaunchers.length;
    }
}
