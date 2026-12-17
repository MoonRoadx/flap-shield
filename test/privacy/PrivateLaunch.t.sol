// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "../../src/privacy/PrivateCommitLauncher.sol";
import "../../src/privacy/PrivateCommitLauncherFactory.sol";
import "../../src/privacy/PrivateShareVault.sol";
import "../../src/privacy/PrivateShareVaultFactory.sol";

interface Vm {
    function warp(uint256 newTimestamp) external;
    function deal(address who, uint256 newBalance) external;
    function prank(address msgSender) external;
    function expectRevert(bytes4 revertData) external;
}

contract PrivateLaunchTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    address hub = address(0x1001);
    address guardian = address(0x1002);
    address creator = address(0x1003);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address fakeToken = address(0x1004);

    PrivateShareVaultFactory vaultFactory;
    PrivateCommitLauncherFactory launcherFactory;
    PrivateCommitLauncher launcher;

    uint256 constant FIXED_DEPOSIT = 0.1 ether;
    uint256 constant MIN_RAISE = 0.05 ether;
    uint256 constant COMMIT_DUR = 1 hours;
    uint256 constant REVEAL_DUR = 1 hours;

    function setUp() public {
        vaultFactory = new PrivateShareVaultFactory(hub, guardian);
        launcherFactory = new PrivateCommitLauncherFactory(hub, address(vaultFactory));

        vm.prank(creator);
        address l = launcherFactory.createLauncher(
            FIXED_DEPOSIT,
            MIN_RAISE,
            COMMIT_DUR,
            REVEAL_DUR
        );
        launcher = PrivateCommitLauncher(l);

        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    function test_EndToEnd_CommitRevealLaunchClaim() public {
        // --- 1. COMMIT PHASE ---
        uint256 aliceBid = 0.04 ether;
        bytes32 aliceSalt = keccak256("alice-secret");
        bytes32 aliceCommit = keccak256(abi.encodePacked(aliceBid, aliceSalt, alice));

        uint256 bobBid = 0.06 ether;
        bytes32 bobSalt = keccak256("bob-secret");
        bytes32 bobCommit = keccak256(abi.encodePacked(bobBid, bobSalt, bob));

        vm.prank(alice);
        launcher.commit{value: FIXED_DEPOSIT}(aliceCommit);

        vm.prank(bob);
        launcher.commit{value: FIXED_DEPOSIT}(bobCommit);

        require(launcher.totalCommitments() == 2, "Commit count mismatch");

        // --- 2. REVEAL PHASE ---
        vm.warp(block.timestamp + COMMIT_DUR + 1);

        uint256 aliceBefore = alice.balance;
        vm.prank(alice);
        launcher.reveal(aliceBid, aliceSalt);
        require(alice.balance == aliceBefore + (FIXED_DEPOSIT - aliceBid), "Alice refund mismatch");

        uint256 bobBefore = bob.balance;
        vm.prank(bob);
        launcher.reveal(bobBid, bobSalt);
        require(bob.balance == bobBefore + (FIXED_DEPOSIT - bobBid), "Bob refund mismatch");

        uint256 totalShares = aliceBid + bobBid; // 0.10 ether
        require(launcher.totalRevealed() == totalShares, "Total revealed mismatch");

        // --- 3. MERKLE ROOT & LAUNCH ---
        bytes32 leafAlice = keccak256(abi.encodePacked(alice, aliceBid));
        bytes32 leafBob = keccak256(abi.encodePacked(bob, bobBid));
        bytes32 root = leafAlice <= leafBob
            ? keccak256(abi.encodePacked(leafAlice, leafBob))
            : keccak256(abi.encodePacked(leafBob, leafAlice));

        vm.warp(block.timestamp + REVEAL_DUR + 1);
        launcher.finalizeLaunch(root, fakeToken);
        require(launcher.launchedToken() == fakeToken, "Token not set");

        // --- 4. CREATE PRIVATE SHARE VAULT (onlyHub) ---
        bytes memory vaultData = abi.encode(root, totalShares);
        vm.prank(hub);
        address vaultAddr = vaultFactory.newVault(
            fakeToken,
            creator,
            0, // DIRECT_V2_POOL_TAX
            address(0), // native BNB
            vaultData
        );
        PrivateShareVault vault = PrivateShareVault(payable(vaultAddr));

        // --- 5. TAX REVENUE RECEIVED & MERKLE CLAIM ---
        vm.deal(address(this), 1 ether);
        (bool ok, ) = payable(vaultAddr).call{value: 1 ether}("");
        require(ok, "Tax deposit failed");

        bytes32[] memory aliceProof = new bytes32[](1);
        aliceProof[0] = leafBob;

        uint256 alicePreClaim = alice.balance;
        vm.prank(alice);
        vault.claim(aliceBid, aliceProof);

        // Alice should receive 40% of 1 ether = 0.4 ether
        require(alice.balance == alicePreClaim + 0.4 ether, "Alice claim mismatch");
    }
}
