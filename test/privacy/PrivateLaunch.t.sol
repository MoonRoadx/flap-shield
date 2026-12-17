// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPortal, LaunchTaxTokenV2Params} from "../../src/flap/IPortal.sol";
import {IDirectLaunchVaultFactory} from "../../src/flap/ILaunchVaultSpec.sol";
import {PrivateShareVault} from "../../src/privacy/PrivateShareVault.sol";
import {PrivateShareVaultFactory} from "../../src/privacy/PrivateShareVaultFactory.sol";
import {PrivateCommitLauncher} from "../../src/privacy/PrivateCommitLauncher.sol";

interface Vm {
    function prank(address) external;
    function deal(address, uint256) external;
    function warp(uint256) external;
    function expectRevert(bytes calldata) external;
}

contract MockFlapHub is IPortal {
    uint256 public launchCount;

    function launchTaxTokenV2(
        LaunchTaxTokenV2Params calldata params
    ) external payable override returns (address token, address vault) {
        launchCount += 1;
        token = address(uint160(0x7000 + launchCount));
        vault = IDirectLaunchVaultFactory(params.vaultFactory).newVault(
            token,
            address(0),
            params.vaultData
        );
    }
}

contract PrivateLaunchTest {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    MockFlapHub internal hub;
    PrivateShareVaultFactory internal factory;
    PrivateCommitLauncher internal launcher;

    address internal creator = address(0x1001);
    address internal alice = address(0x2001);
    address internal bob = address(0x2002);

    uint256 internal constant FIXED_DEPOSIT = 0.10 ether;

    function setUp() public {
        hub = new MockFlapHub();
        factory = new PrivateShareVaultFactory(address(hub));
        launcher = new PrivateCommitLauncher(
            address(hub),
            address(factory),
            creator,
            FIXED_DEPOSIT,
            1000,
            2000,
            0.10 ether
        );
        vm.deal(alice, 1 ether);
        vm.deal(bob, 1 ether);
    }

    function _pairHash(bytes32 a, bytes32 b) internal pure returns (bytes32) {
        return a <= b
            ? keccak256(abi.encodePacked(a, b))
            : keccak256(abi.encodePacked(b, a));
    }

    function test_EndToEnd_CommitRevealLaunchClaim() public {
        uint256 aliceBid = 0.04 ether;
        uint256 bobBid = 0.06 ether;
        bytes32 aliceSalt = keccak256("alice-secret");
        bytes32 bobSalt = keccak256("bob-secret");

        vm.warp(500);
        vm.prank(alice);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(aliceBid, aliceSalt, alice))
        );
        vm.prank(bob);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(bobBid, bobSalt, bob))
        );
        require(launcher.commitCount() == 2, "BAD_COMMIT_COUNT");

        vm.warp(1500);
        vm.prank(alice);
        launcher.reveal(aliceBid, aliceSalt);
        require(alice.balance == 0.96 ether, "ALICE_REFUND_BAD");

        vm.prank(bob);
        launcher.reveal(bobBid, bobSalt);
        require(bob.balance == 0.94 ether, "BOB_REFUND_BAD");

        bytes32 aliceLeaf = keccak256(abi.encodePacked(alice, aliceBid));
        bytes32 bobLeaf = keccak256(abi.encodePacked(bob, bobBid));
        bytes32 root = _pairHash(aliceLeaf, bobLeaf);

        vm.warp(2500);
        vm.prank(creator);
        (address token, address vaultAddr) = launcher.finalizeLaunch(
            "Shield Token",
            "SHLD",
            "ipfs://flap-shield",
            300,
            root
        );
        require(token != address(0) && vaultAddr != address(0), "LAUNCH_FAILED");
        require(address(hub).balance == 0.10 ether, "HUB_FUNDS_BAD");

        PrivateShareVault vault = PrivateShareVault(payable(vaultAddr));
        vm.deal(address(this), 1 ether);
        (bool sent, ) = vaultAddr.call{value: 1 ether}("");
        require(sent, "TAX_SEND_FAILED");

        bytes32[] memory aliceProof = new bytes32[](1);
        aliceProof[0] = bobLeaf;
        vm.prank(alice);
        vault.claim(aliceBid, aliceProof);
        require(alice.balance == 1.36 ether, "ALICE_CLAIM_BAD");

        bytes32[] memory bobProof = new bytes32[](1);
        bobProof[0] = aliceLeaf;
        vm.prank(bob);
        vault.claim(bobBid, bobProof);
        require(bob.balance == 1.54 ether, "BOB_CLAIM_BAD");
        require(vaultAddr.balance == 0, "VAULT_NOT_DRAINED");
    }

    function test_Revert_UnauthorizedFactoryCall() public {
        vm.prank(alice);
        vm.expectRevert("ONLY_HUB");
        factory.newVault(address(0x7001), address(0), abi.encode(bytes32(uint256(1)), uint256(100)));
    }

    function test_Revert_InvalidMerkleProof() public {
        bytes32 root = keccak256("dummy-root");
        vm.prank(address(hub));
        address vaultAddr = factory.newVault(address(0x7001), address(0), abi.encode(root, uint256(100)));
        PrivateShareVault vault = PrivateShareVault(payable(vaultAddr));

        bytes32[] memory badProof = new bytes32[](1);
        badProof[0] = keccak256("wrong");

        vm.prank(alice);
        vm.expectRevert("INVALID_MERKLE_PROOF");
        vault.claim(40, badProof);
    }

    function test_Revert_WrongSaltOnReveal() public {
        uint256 aliceBid = 0.04 ether;
        bytes32 realSalt = keccak256("real-salt");
        bytes32 fakeSalt = keccak256("fake-salt");

        vm.warp(500);
        vm.prank(alice);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(aliceBid, realSalt, alice))
        );

        vm.warp(1500);
        vm.prank(alice);
        vm.expectRevert("HASH_MISMATCH");
        launcher.reveal(aliceBid, fakeSalt);
    }

    function test_Revert_DoubleClaim_And_IncrementalTax() public {
        uint256 aliceBid = 0.04 ether;
        uint256 bobBid = 0.06 ether;
        bytes32 aliceLeaf = keccak256(abi.encodePacked(alice, aliceBid));
        bytes32 bobLeaf = keccak256(abi.encodePacked(bob, bobBid));
        bytes32 root = _pairHash(aliceLeaf, bobLeaf);

        vm.prank(address(hub));
        address vaultAddr = factory.newVault(
            address(0x7001),
            address(0),
            abi.encode(root, aliceBid + bobBid)
        );
        PrivateShareVault vault = PrivateShareVault(payable(vaultAddr));

        // First tax wave: 1.00 BNB -> Alice gets 0.40 BNB
        vm.deal(address(this), 2 ether);
        (bool s1, ) = vaultAddr.call{value: 1 ether}("");
        require(s1, "TAX_1_FAILED");

        bytes32[] memory aliceProof = new bytes32[](1);
        aliceProof[0] = bobLeaf;
        vm.prank(alice);
        vault.claim(aliceBid, aliceProof);
        require(alice.balance == 1.40 ether, "CLAIM_1_BAD");

        // Immediate double claim must revert
        vm.prank(alice);
        vm.expectRevert("NOTHING_TO_CLAIM");
        vault.claim(aliceBid, aliceProof);

        // Second tax wave: 0.50 BNB -> Alice gets +0.20 BNB
        (bool s2, ) = vaultAddr.call{value: 0.50 ether}("");
        require(s2, "TAX_2_FAILED");

        vm.prank(alice);
        vault.claim(aliceBid, aliceProof);
        require(alice.balance == 1.60 ether, "CLAIM_2_BAD");
    }

    function test_RefundFailedLaunch_BelowFloor() public {
        uint256 aliceBid = 0.04 ether;
        bytes32 aliceSalt = keccak256("alice-secret");
        bytes32 bobSalt = keccak256("bob-secret");

        vm.warp(500);
        vm.prank(alice);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(aliceBid, aliceSalt, alice))
        );
        vm.prank(bob);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(uint256(0.05 ether), bobSalt, bob))
        );

        // Only Alice reveals (0.04 < 0.10 graduationFloor); Bob never reveals
        vm.warp(1500);
        vm.prank(alice);
        launcher.reveal(aliceBid, aliceSalt);
        require(alice.balance == 0.96 ether, "ALICE_SURPLUS_BAD");

        // After revealEnd, both reclaim their remaining locked BNB
        vm.warp(2500);
        vm.prank(alice);
        launcher.refundFailedLaunch();
        require(alice.balance == 1 ether, "ALICE_FULL_REFUND_BAD");

        vm.prank(bob);
        launcher.refundFailedLaunch();
        require(bob.balance == 1 ether, "BOB_FULL_REFUND_BAD");
        require(address(launcher).balance == 0, "LAUNCHER_NOT_EMPTY");

        // Double refund must revert
        vm.prank(alice);
        vm.expectRevert("ALREADY_REFUNDED");
        launcher.refundFailedLaunch();
    }

    function test_RefundFailedLaunch_CreatorAbandonment() public {
        bytes32 aliceSalt = keccak256("alice-full");
        vm.warp(500);
        vm.prank(alice);
        launcher.commit{value: FIXED_DEPOSIT}(
            keccak256(abi.encodePacked(FIXED_DEPOSIT, aliceSalt, alice))
        );

        vm.warp(1500);
        vm.prank(alice);
        launcher.reveal(FIXED_DEPOSIT, aliceSalt);

        // Inside grace period -> refund still blocked
        vm.warp(2500);
        vm.prank(alice);
        vm.expectRevert("LAUNCH_STILL_ACTIVE");
        launcher.refundFailedLaunch();

        // Past grace period -> Alice recovers 100%, creator can no longer launch
        vm.warp(2000 + 3 days + 1);
        vm.prank(alice);
        launcher.refundFailedLaunch();
        require(alice.balance == 1 ether, "ABANDON_REFUND_BAD");

        vm.prank(creator);
        vm.expectRevert("LAUNCH_EXPIRED");
        launcher.finalizeLaunch("Shield", "SHLD", "ipfs://x", 300, keccak256("root"));
    }
}