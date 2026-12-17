# Flap Shield — Privacy Model & Threat Analysis

## 1. Objective
Flap Shield integrates a **Commit-Reveal sealed-bid launcher** (`PrivateCommitLauncher`) with a **Merkle-proof tax revenue vault** (`PrivateShareVault`) built for the **Flap Pool Launch (`pl-v1`)** specification.

Its goal is to protect participants during token launches from:
- **Pre-launch MEV / front-running / copy-trading** (hiding real bid sizes and aggregate demand during the raise).
- **On-chain participant enumeration at vault creation** (anchoring only a 32-byte Merkle root instead of storing a public array of contributor wallets).
- **Network-layer metadata correlation** (optional client-side routing via a Nym Mixnet SOCKS5 proxy to decouple IP addresses from wallet submissions).

---

## 2. What Is Protected vs. What Remains Public

| Layer | Protected (Hidden) | Public On-Chain / Assumptions |
| :--- | :--- | :--- |
| **Phase 1 — Commit** | Real `bidAmount`, secret `salt`, and true aggregate demand (TVL). | Sender address and the uniform `fixedDeposit` sent with the commitment hash `keccak256(abi.encodePacked(bidAmount, salt, msg.sender))`. |
| **Phase 2 — Reveal** | Nothing once revealed (necessary for settlement and surplus refund). | Revealed `bidAmount` and surplus refund (`fixedDeposit - bidAmount`). Front-running the raise itself is no longer possible because the commit window is closed. |
| **Phase 3 — Vault Creation** | The full list of contributor addresses and their individual share weights inside the Vault storage. | Only the 32-byte `merkleRoot` and `totalShares` are anchored in `PrivateShareVault`. |
| **Phase 4 — Tax Claim** | Unclaimed participants remain unenumerated on-chain. | Claiming requires submitting a Merkle proof for `msg.sender` and `shareAmount`, making that specific claim public at redemption time. |
| **Transport (Optional)** | Client IP address when routed through a local Nym Mixnet SOCKS5 proxy. | Depends on the user enabling the local proxy. |

---

## 3. Flap Pool Launch (`pl-v1`) Integration Guarantees
- `PrivateShareVaultFactory` implements `factorySpecVersion() == "pl-v1"`.
- `newVault(...)` is strictly gated by `onlyHub` to prevent CREATE2 pre-deployment DoS attacks.
- `newVault(...)` never invokes `token` (which is a CREATE2 prediction without deployed bytecode at creation time).
- `PrivateShareVault` uses **balance-delta accounting** (`balance - accountedQuote`) inside `receive()` and `sync()` to safely support both native quote tokens (`address(0)`) and ERC20 transfers with empty dispatch pings.
- `description()` explicitly discloses revenue distribution rules with zero hidden dev fees.

---

## 4. Known Limitations (Transparent Prototype Scope)
- Because `PrivateCommitLauncher` settles on a transparent EVM chain without ZK circuits, bids become visible during the Reveal phase.
- The prototype currently uses a local simulation/mocked `finalizeLaunch` hook until connected to the live Flap Direct Launch Portal (`Hub`) testnet address.
