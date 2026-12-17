# Flap Shield

**Privacy-Preserving Token Launch Infrastructure for Flap Pool Launch (pl-v1)**

Flap Shield combines a **Commit-Reveal sealed-bid launcher** with a **Merkle-proof tax revenue vault** and an interactive **3D glassmorphism frontend**. Built for the HackQuest **Flap - Privacy-Focused Token Launches** track.

## Architecture

- src/flap/ — Canonical Flap Pool Launch pl-v1 interfaces (immutable)
- src/privacy/PrivateCommitLauncher.sol — Phase 1 Commit -> Phase 2 Reveal -> Phase 3 Finalize
- src/privacy/PrivateCommitLauncherFactory.sol — Deploys isolated launcher instances
- src/privacy/PrivateShareVault.sol — Balance-delta accounting + Merkle tax claims
- src/privacy/PrivateShareVaultFactory.sol — onlyHub, factorySpecVersion() == "pl-v1"
- test/privacy/PrivateLaunch.t.sol — End-to-end Foundry test
- script/DeployFlapShield.s.sol — Deployment script for Factories
- frontend/index.html — Zero-build 3D interactive frontend (Vercel-ready)
- docs/PRIVACY_MODEL.md — Threat model, guarantees & limitations

## End-to-End Flow

1. **Commit (Sealed)**: Participants deposit a uniform fixedDeposit alongside keccak256(abi.encodePacked(bidAmount, salt, msg.sender)). Real bid sizes and total demand stay hidden from MEV bots.
2. **Reveal (Verified)**: After the commit deadline, participants reveal (bidAmount, salt). The contract verifies the hash, records the real bid, and refunds fixedDeposit - bidAmount immediately.
3. **Launch on Flap Pool (pl-v1)**: The launcher finalizes the raise with an anchored merkleRoot and routes creation through the Direct Launch Portal (Hub) to deploy the V2 Pool and PrivateShareVault.
4. **Private Tax Claim**: Tax revenue accrued in the Vault is tracked via balance-delta accounting (balance - accountedQuote). Participants claim their pro-rata share on demand using an off-chain Merkle proof.

## Quick Start

- Run tests: forge test -vvv
- Run frontend: open frontend/index.html in a browser (or deploy frontend/ on Vercel)
- Deploy: set HUB_ADDRESS and GUARDIAN_ADDRESS, then run forge script script/DeployFlapShield.s.sol --rpc-url <RPC_URL> --broadcast
