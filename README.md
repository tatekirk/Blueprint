# Blueprint

Architectural Design Ownership Registry on the Stacks blockchain.

Blueprint lets architects, designers, and studios register building plans, structural innovations, and spatial concepts as immutable on-chain records before those designs ever leave the studio. Each registration produces a timestamped, tamper-proof proof of authorship tied to a SHA-256 hash of the original design file.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Contract Architecture](#contract-architecture)
  - [Constants](#constants)
  - [Data Storage](#data-storage)
  - [Error Codes](#error-codes)
- [Contract Functions](#contract-functions)
  - [Read-Only Functions](#read-only-functions)
  - [Public Functions](#public-functions)
  - [Admin Functions](#admin-functions)
- [Installation](#installation)
- [Running Tests](#running-tests)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Overview

Blueprint is a Clarity smart contract deployed on the Stacks blockchain. It provides a permissionless registry where design professionals can:

- Anchor a SHA-256 hash of any design file on-chain, establishing an immutable timestamp of authorship.
- Maintain a full version history of design iterations without losing prior records.
- Attribute collaborators and co-authors to a registered work.
- Transfer ownership of a registered design to another principal.
- Offer designs for licensing and collect payments directly on-chain in STX.

All records are permanent. Revocation soft-deletes a blueprint (preserving history) rather than erasing it.

---

## Features

- **Immutable authorship proof** — SHA-256 design hash anchored at the Stacks block height of registration.
- **Six design categories** — Building Plan, Structural, Spatial Concept, Interior, Landscape, Urban Design.
- **Version history** — Every update stores a history entry with the previous hash, metadata URI, block height, and a freeform note.
- **Duplicate prevention** — A hash can only be registered once across the entire contract.
- **Collaborator management** — Owners add up to ten co-authors per blueprint, each with a role label. Collaborators can acknowledge their contribution on-chain.
- **Ownership transfer** — Blueprints can be reassigned to any other principal.
- **Soft revocation** — Owners can revoke a blueprint, freezing it from further updates while preserving its full history.
- **On-chain licensing** — Owners mark a blueprint as available for licensing at a set STX price. Any principal can purchase a time-limited or perpetual license; payment routes directly to the owner.
- **Configurable fees** — The contract owner can adjust the registration fee and redirect the fee recipient address.

---

## Contract Architecture

### Constants

| Constant | Value | Description |
|---|---|---|
| `REGISTRATION-FEE` | `500000` uSTX | Default fee per registration (0.5 STX) |
| `MAX-COLLABORATORS` | `10` | Maximum collaborators allowed per blueprint |
| `CATEGORY-BUILDING-PLAN` | `u1` | Building plan category identifier |
| `CATEGORY-STRUCTURAL` | `u2` | Structural innovation category identifier |
| `CATEGORY-SPATIAL-CONCEPT` | `u3` | Spatial concept category identifier |
| `CATEGORY-INTERIOR` | `u4` | Interior design category identifier |
| `CATEGORY-LANDSCAPE` | `u5` | Landscape design category identifier |
| `CATEGORY-URBAN-DESIGN` | `u6` | Urban design category identifier |

### Data Storage

**`blueprints`** — Core record for each registered design, keyed by `blueprint-id`.

| Field | Type | Description |
|---|---|---|
| `title` | `string-ascii 128` | Short name for the design |
| `description` | `string-ascii 512` | Longer description of the work |
| `category` | `uint` | One of the six category constants |
| `design-hash` | `buff 32` | SHA-256 hash of the design file |
| `metadata-uri` | `string-ascii 256` | IPFS or Arweave URI pointing to full documentation |
| `owner` | `principal` | Current owner of the record |
| `registered-at` | `uint` | Block height at time of registration |
| `updated-at` | `uint` | Block height of last update |
| `version` | `uint` | Current version number (starts at 1) |
| `is-revoked` | `bool` | Whether the blueprint has been revoked |
| `is-licensed` | `bool` | Whether the blueprint is available for licensing |
| `license-price` | `uint` | Price in uSTX to purchase a license (0 = not for sale) |

**`hash-to-blueprint`** — Index mapping a design hash to its `blueprint-id`, preventing duplicate registrations.

**`owner-blueprints`** — Index mapping an owner principal to all blueprint IDs they hold (up to 500).

**`blueprint-collaborators`** — Keyed by `(blueprint-id, collaborator)`. Stores `added-at`, `role`, and `acknowledged` flag.

**`collaborator-count`** — Tracks the number of active collaborators per blueprint.

**`blueprint-history`** — Keyed by `(blueprint-id, version)`. Stores `design-hash`, `metadata-uri`, `updated-at`, `updated-by`, and a freeform `note` for every version including the initial registration.

**`license-grants`** — Keyed by `(blueprint-id, licensee)`. Stores `granted-at`, `expires-at` (0 = perpetual), and `paid-amount`.

### Error Codes

| Constant | Code | Meaning |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller does not have permission |
| `ERR-BLUEPRINT-NOT-FOUND` | `u101` | No blueprint exists with the given ID |
| `ERR-ALREADY-REGISTERED` | `u102` | The design hash is already on-chain |
| `ERR-INVALID-TITLE` | `u103` | Title must not be empty |
| `ERR-INVALID-HASH` | `u104` | Hash must be exactly 32 bytes |
| `ERR-NOT-OWNER` | `u105` | Caller is not the blueprint owner |
| `ERR-BLUEPRINT-REVOKED` | `u106` | Blueprint has been revoked and cannot be modified |
| `ERR-INVALID-CATEGORY` | `u107` | Category value is not one of the six valid constants |
| `ERR-COLLABORATOR-EXISTS` | `u108` | Principal is already a collaborator on this blueprint |
| `ERR-COLLABORATOR-NOT-FOUND` | `u109` | Principal is not a collaborator on this blueprint |
| `ERR-TRANSFER-TO-SELF` | `u110` | Owner cannot transfer a blueprint to themselves |
| `ERR-INVALID-FEE` | `u111` | License price must be greater than zero to purchase |

---

## Contract Functions

### Read-Only Functions

#### `get-blueprint`

```
(get-blueprint (blueprint-id uint))
```

Returns the full blueprint record for the given ID, or `none` if it does not exist.

---

#### `get-blueprint-by-hash`

```
(get-blueprint-by-hash (design-hash (buff 32)))
```

Looks up and returns the blueprint record associated with a given SHA-256 hash, or `none`.

---

#### `is-hash-registered`

```
(is-hash-registered (design-hash (buff 32)))
```

Returns `true` if a blueprint has already been registered with the given hash, `false` otherwise. Useful for pre-flight checks before submitting a registration transaction.

---

#### `get-owner-blueprints`

```
(get-owner-blueprints (owner-principal principal))
```

Returns a list of all blueprint IDs currently indexed to the given principal.

---

#### `get-collaborator`

```
(get-collaborator (blueprint-id uint) (collaborator principal))
```

Returns the collaborator record (role, added-at, acknowledged) for the given principal on the given blueprint, or `none`.

---

#### `get-collaborator-count`

```
(get-collaborator-count (blueprint-id uint))
```

Returns the current collaborator count for the given blueprint.

---

#### `get-version-history`

```
(get-version-history (blueprint-id uint) (version uint))
```

Returns the history entry for a specific version of a blueprint, or `none`. Version numbering starts at `1`.

---

#### `get-license-grant`

```
(get-license-grant (blueprint-id uint) (licensee principal))
```

Returns the license grant record for a given licensee on a given blueprint, or `none`.

---

#### `has-active-license`

```
(has-active-license (blueprint-id uint) (licensee principal))
```

Returns `true` if the given principal holds a valid (non-expired) license for the blueprint. A license with `expires-at` equal to `0` is treated as perpetual.

---

#### `get-stats`

```
(get-stats)
```

Returns aggregate contract statistics:

- `total-registered` — total blueprints ever registered.
- `total-revoked` — total blueprints that have been revoked.
- `next-blueprint-id` — the ID that will be assigned to the next registration.
- `registration-fee` — current fee in uSTX.
- `fee-recipient` — address receiving registration fees.

---

#### `get-registration-fee`

```
(get-registration-fee)
```

Returns the current registration fee in microSTX.

---

### Public Functions

#### `register-blueprint`

```
(register-blueprint
  (title         (string-ascii 128))
  (description   (string-ascii 512))
  (category      uint)
  (design-hash   (buff 32))
  (metadata-uri  (string-ascii 256))
  (license-price uint)
)
```

Registers a new design on-chain. Transfers the registration fee from the caller to the fee recipient, then creates the blueprint record, an initial version history entry, and all relevant indexes.

**Parameters**

| Parameter | Description |
|---|---|
| `title` | A non-empty name for the design (max 128 ASCII characters) |
| `description` | A longer description of the work (max 512 ASCII characters) |
| `category` | One of the six category constants (`u1`–`u6`) |
| `design-hash` | Exactly 32 bytes — the SHA-256 hash of the design file |
| `metadata-uri` | URI pointing to full documentation hosted on IPFS or Arweave (max 256 ASCII characters) |
| `license-price` | Price in uSTX to license this design; pass `u0` to mark it as not for licensing |

**Returns** `(ok uint)` — the newly assigned blueprint ID on success.

**Errors** `ERR-INVALID-TITLE`, `ERR-INVALID-CATEGORY`, `ERR-INVALID-HASH`, `ERR-ALREADY-REGISTERED`, or an STX transfer error if the caller has insufficient balance.

---

#### `update-blueprint`

```
(update-blueprint
  (blueprint-id     uint)
  (new-design-hash  (buff 32))
  (new-metadata-uri (string-ascii 256))
  (note             (string-ascii 256))
)
```

Updates an existing blueprint with a new design hash and metadata URI. Increments the version counter and writes a history entry. If the hash is unchanged the hash index is left as-is; if it changes the old hash index entry is removed and a new one is created. Only the current owner may call this function.

**Parameters**

| Parameter | Description |
|---|---|
| `blueprint-id` | ID of the blueprint to update |
| `new-design-hash` | Revised SHA-256 hash (32 bytes) |
| `new-metadata-uri` | Updated URI for the documentation |
| `note` | Freeform note describing what changed in this version |

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-BLUEPRINT-REVOKED`, `ERR-INVALID-HASH`, `ERR-ALREADY-REGISTERED`.

---

#### `transfer-blueprint`

```
(transfer-blueprint (blueprint-id uint) (new-owner principal))
```

Transfers ownership of the blueprint to `new-owner`. The new owner is added to the owner-blueprints index. The original owner's index entry is not removed (indexes are append-only). Only the current owner may call this function, and the new owner must differ from the caller.

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-BLUEPRINT-REVOKED`, `ERR-TRANSFER-TO-SELF`.

---

#### `revoke-blueprint`

```
(revoke-blueprint (blueprint-id uint))
```

Permanently marks the blueprint as revoked. A revoked blueprint cannot be updated, transferred, or have collaborators added. Its history and all prior version records remain readable on-chain. Only the current owner may call this function.

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-BLUEPRINT-REVOKED`.

---

#### `add-collaborator`

```
(add-collaborator
  (blueprint-id uint)
  (collaborator  principal)
  (role          (string-ascii 64))
)
```

Adds a principal as a collaborator on a blueprint with a specified role (e.g., "Structural Engineer", "Interior Designer"). A maximum of ten collaborators are permitted per blueprint. Only the owner may add collaborators, and a given principal may only appear once.

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-BLUEPRINT-REVOKED`, `ERR-NOT-AUTHORIZED` (limit reached), `ERR-COLLABORATOR-EXISTS`.

---

#### `acknowledge-collaboration`

```
(acknowledge-collaboration (blueprint-id uint))
```

Called by a collaborator to set their `acknowledged` flag to `true`, creating an on-chain confirmation of their contribution. Only a principal who has already been added as a collaborator may call this.

**Returns** `(ok true)` on success.

**Errors** `ERR-COLLABORATOR-NOT-FOUND`.

---

#### `remove-collaborator`

```
(remove-collaborator (blueprint-id uint) (collaborator principal))
```

Removes a collaborator from the blueprint and decrements the collaborator count. Only the owner may call this function.

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-COLLABORATOR-NOT-FOUND`.

---

#### `set-license-price`

```
(set-license-price (blueprint-id uint) (new-price uint))
```

Sets or updates the licensing price for a blueprint. Passing `u0` marks the blueprint as not available for licensing (`is-licensed` is set to `false`). Passing any non-zero value enables licensing and sets `is-licensed` to `true`. Only the owner may call this function.

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-BLUEPRINT-REVOKED`.

---

#### `purchase-license`

```
(purchase-license (blueprint-id uint) (expires-in uint))
```

Purchases a license for the blueprint. The STX payment (`license-price` uSTX) is transferred directly from the caller to the blueprint owner. Pass `u0` for `expires-in` to receive a perpetual license; pass any positive integer to receive a license that expires that many blocks from the current block height.

**Parameters**

| Parameter | Description |
|---|---|
| `blueprint-id` | ID of the blueprint to license |
| `expires-in` | Blocks until expiry; `u0` for a perpetual license |

**Returns** `(ok true)` on success.

**Errors** `ERR-BLUEPRINT-NOT-FOUND`, `ERR-BLUEPRINT-REVOKED`, `ERR-NOT-AUTHORIZED` (blueprint not available for licensing), `ERR-INVALID-FEE` (price is zero), or an STX transfer error.

---

### Admin Functions

These functions are restricted to the `CONTRACT-OWNER` (the principal that deployed the contract).

#### `set-registration-fee`

```
(set-registration-fee (new-fee uint))
```

Updates the registration fee in microSTX. Setting the fee to `u0` makes registration free.

**Returns** `(ok true)` on success.

**Errors** `ERR-NOT-AUTHORIZED`.

---

#### `set-fee-recipient`

```
(set-fee-recipient (new-recipient principal))
```

Redirects future registration fee payments to a new recipient address. Useful for directing fees to a multisig or treasury contract.

**Returns** `(ok true)` on success.

**Errors** `ERR-NOT-AUTHORIZED`.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for integration tests)
- A [Hiro Wallet](https://wallet.hiro.so/) or compatible Stacks wallet for mainnet/testnet deployment

### Setup

1. Install Clarinet by following the [official installation guide](https://docs.hiro.so/clarinet/getting-started).

   On macOS with Homebrew:

   ```bash
   brew install clarinet
   ```

   Via the install script:

   ```bash
   curl -L https://raw.githubusercontent.com/hirosystems/clarinet/main/install.sh | sh
   ```

2. Clone the repository:

   ```bash
   git clone https://github.com/your-org/blueprint.git
   cd blueprint
   ```

3. Verify the project structure:

   ```bash
   clarinet check
   ```

   A successful check confirms the contract has no syntax errors and all dependencies are resolved.

---

## Running Tests

Unit tests live in the `tests/` directory and are written using Clarinet's Vitest integration.

Install test dependencies:

```bash
npm install
```

Run the full test suite:

```bash
clarinet test
```

Run a specific test file:

```bash
clarinet test tests/blueprint_test.ts
```

Launch the interactive Clarinet console to experiment with contract calls against a local simulated chain:

```bash
clarinet console
```

---

## Deployment

### Testnet

1. Configure your deployer account in `settings/Testnet.toml`. Add your mnemonic or private key under the `[accounts.deployer]` section.

2. Deploy to testnet:

   ```bash
   clarinet deployments apply --testnet
   ```

3. Confirm the deployment transaction on the [Stacks testnet explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Ensure your deployer wallet holds enough STX to cover the deployment transaction fee.

2. Review and update `settings/Mainnet.toml` with your deployer account details.

3. Generate a deployment plan:

   ```bash
   clarinet deployments generate --mainnet
   ```

   Review the generated plan in `deployments/` before proceeding.

4. Apply the deployment:

   ```bash
   clarinet deployments apply --mainnet
   ```

5. Confirm the contract address on the [Stacks mainnet explorer](https://explorer.hiro.so/).

---

## Usage Examples

The following examples use the Clarinet console (`clarinet console`) against the simulated chain. Replace principal literals and hashes with your own values.

**Register a new blueprint**

```clarity
(contract-call? .blueprint register-blueprint
  "Community Library - Main Structure"
  "Load-bearing structural frame design for a 3-storey public library."
  u2
  0x9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
  "ipfs://QmYwAPJzv5CZsnA625s3Xf2nemtYgPpHdWEz79ojWnPbdG"
  u0
)
```

**Update a blueprint to a new version**

```clarity
(contract-call? .blueprint update-blueprint
  u1
  0xa665a45920422f9d417e4867efdc4fb8a04a1f3fff1fa07e998e86f7f7a27ae3
  "ipfs://QmNewHashForRevisionTwo"
  "Revised foundation depth following soil survey results."
)
```

**Add a collaborator**

```clarity
(contract-call? .blueprint add-collaborator
  u1
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
  "Structural Engineer"
)
```

**Purchase a 6-month license (approximately 26,280 blocks)**

```clarity
(contract-call? .blueprint purchase-license u1 u26280)
```

**Check if an address holds an active license**

```clarity
(contract-call? .blueprint has-active-license u1 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
```

**Retrieve contract statistics**

```clarity
(contract-call? .blueprint get-stats)
```

---

## Security Considerations

- **Hash integrity** — The contract stores the SHA-256 hash you provide; it does not compute it. Always verify the hash of your design file client-side before submitting.
- **Owner index is append-only** — When ownership is transferred the prior owner's index retains the blueprint ID. Applications querying `get-owner-blueprints` should cross-reference the live `owner` field in the blueprint record.
- **Perpetual licenses** — A license purchased with `expires-in = u0` grants indefinite access. Set the correct expiry duration before calling `purchase-license`.
- **Fee changes** — The contract owner can change the registration fee at any time. Read `get-registration-fee` immediately before constructing a registration transaction to avoid sending the wrong amount.
- **Revocation is irreversible** — There is no un-revoke function. A revoked blueprint cannot be updated, transferred, or relicensed.
- **Collaborator limit** — The hard cap of ten collaborators per blueprint is enforced on-chain. Plan collaborator additions accordingly.

---

## License

This project is released under the MIT License. See `LICENSE` for full terms.