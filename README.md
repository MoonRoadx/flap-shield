# Flap Shield — Privacy-Preserving Pool Launch (`pl-v1`)

[![Foundry Tests](https://github.com/MoonRoadx/flap-shield/actions/workflows/test.yml/badge.svg)](https://github.com/MoonRoadx/flap-shield/actions/workflows/test.yml)

**Live Interactive Demo:** [https://flap-shield-frontend.vercel.app](https://flap-shield-frontend.vercel.app)

Flap Shield is a privacy-preserving Direct Launch system built for **Flap Pool Launch (`pl-v1`)**. It protects early launch participants from mempool sniping, bid-size front-running, and public on-chain holder enumeration by combining a uniform-deposit **Commit–Reveal Launcher** with a **Merkle-Proof Tax Revenue Vault**.

![Flap Shield Interactive Dashboard](docs/assets/01-hero-dashboard.png)

---

## Live Cryptography & Web3 Integration

| Client-Side `keccak256` & 32-Byte Salt (`localStorage`) | MetaMask (`ethers.js v6`) & BSC Testnet Config |
| :---: | :---: |
| ![Real keccak256 Sealed Commit](docs/assets/03-commit-keccak.png) | ![MetaMask and On-Chain Config](docs/assets/04-metamask-config.png) |

---

## Core Architecture

| Component | Path | Responsibility |
| :--- | :--- | :--- |
| **Flap Hub Interfaces (`pl-v1`)** | `src/flap/ILaunchVaultSpec.sol`, `src/flap/IPortal.sol` | Canonical `ILaunchVault`, `IDirectLaunchVaultFactory`, and `IPortal.launchTaxTokenV2(...)` definitions. |
| **Private Commit Launcher** | `src/privacy/PrivateCommitLauncher.sol` | Uniform fixed-deposit sealed bidding, local-salt reveal with instant surplus refund, `refundFailedLaunch()` safety guard (3-day grace period), and direct `launchTaxTokenV2` finalization. |
| **Private Share Vault** | `src/privacy/PrivateShareVault.sol` | `pl-v1` tax vault using balance-delta accounting (`balance - lastTrackedBalance`) and on-demand Merkle-proof revenue claims with zero public holder list on-chain. |
| **Vault Factory (`onlyHub`)** | `src/privacy/PrivateShareVaultFactory.sol` | Hub-gated factory exposing `specVersion()`, `vaultDataSchema()`, `tokenCreationPolicies()`, and `newVault(...)`. |
| **End-to-End Test Suite (7 Tests)** | `test/privacy/PrivateLaunch.t.sol` | Full lifecycle (`Commit -> Reveal -> Hub Launch -> Tax Inflow -> Merkle Claim`), incremental tax waves, double-claim revert, failed launch / creator abandonment refunds, `ONLY_HUB`, and `INVALID_MERKLE_PROOF`. |

---

## Protocol Lifecycle

1. **Commit (Sealed)** — Participants deposit a uniform fixed amount (`0.10 BNB`) alongside `keccak256(bidAmount, salt, sender)`. Real bid sizes stay hidden on-chain during the raise window.
2. **Reveal (Verified)** — During the reveal window, bidders submit `(bidAmount, salt)`. The contract verifies the hash and immediately refunds `fixedDeposit - bidAmount`.
3. **Launch Flap Pool (`pl-v1`)** — Once the graduation floor is met, `finalizeLaunch(...)` anchors the 32-byte Merkle root and calls `IPortal(hub).launchTaxTokenV2(...)` to deploy the Flap V2 pool and `PrivateShareVault`. If the floor is missed or the creator abandons past the 3-day grace period, `refundFailedLaunch()` returns 100% of remaining funds.
4. **Private Claim** — Post-launch trading tax flows into `PrivateShareVault`. Holders prove their allocation weight via a Merkle proof and claim their proportional share on demand.

---

## Privacy Model & Honest Boundaries

* **Protected:** Bid size during commit phase (uniform deposit), on-chain holder enumeration (only a 32-byte Merkle root is stored in the vault), and optional network-layer metadata via Nym Mixnet routing.
* **Not hidden (honest scope):** On EVM chains, wallet addresses become visible at `reveal()` and `claim()` execution time unless users pair Flap Shield with fresh stealth wallets or relayers. Full details are documented in [`docs/PRIVACY_MODEL.md`](docs/PRIVACY_MODEL.md).

---

## Verification & CI

All contracts compile with Solc `0.8.24` (`via_ir = true`, optimizer enabled) and pass all **7 Foundry E2E & security tests** automatically on GitHub Actions.

![Foundry CI Passing](docs/assets/02-foundry-ci.png)

```bash
forge build --sizes
forge test -vvv
```