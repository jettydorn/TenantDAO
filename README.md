# TenantDAO

On-chain governance for apartment complexes, built on the Stacks blockchain using Clarity smart contracts.

## Overview

TenantDAO enables resident-driven building management and policy votes. A building manager registers tenants, who can then create proposals, vote on building policies, and shape community decisions. A configurable quorum and approval threshold determine whether proposals pass or fail, and the building manager executes approved proposals.

**Version:** 1.0.0
**Language:** Clarity (Stacks blockchain)

## Features

- **Tenant Registration** -- Building manager registers, deactivates, and reactivates tenants tied to specific unit numbers.
- **Proposal Creation** -- Active tenants submit categorized proposals with titles and descriptions.
- **On-Chain Voting** -- One vote per tenant per proposal, with a block-based voting window (~144 blocks per day on Stacks).
- **Quorum and Threshold Enforcement** -- Proposals require a minimum voter turnout (quorum) and approval percentage to pass.
- **Proposal Lifecycle** -- Proposals move through active, passed, rejected, and executed states.
- **Configurable Governance** -- The building manager can adjust voting duration, quorum percentage, and approval threshold.
- **Management Transfer** -- The building manager role can be transferred to a new principal.

## Architecture

### Data Structures

| Map | Key | Description |
|---|---|---|
| `tenants` | `principal` | Stores unit number, registration block, and active status |
| `proposals` | `uint` (proposal ID) | Stores proposer, title, description, category, voting window, tallies, and status |
| `votes` | `{proposal-id, voter}` | Tracks each tenant's vote direction per proposal |

### Proposal Status Values

| Constant | Value | Meaning |
|---|---|---|
| `STATUS_ACTIVE` | `u1` | Voting is open |
| `STATUS_PASSED` | `u2` | Proposal met quorum and threshold |
| `STATUS_REJECTED` | `u3` | Proposal failed to meet threshold |
| `STATUS_EXECUTED` | `u4` | Building manager marked proposal as executed |

### Error Codes

| Constant | Code | Meaning |
|---|---|---|
| `ERR_NOT_AUTHORIZED` | `u100` | Caller is not the building manager |
| `ERR_ALREADY_REGISTERED` | `u101` | Tenant is already registered or already active |
| `ERR_NOT_REGISTERED` | `u102` | Tenant is not registered or not active |
| `ERR_PROPOSAL_NOT_FOUND` | `u103` | Proposal ID does not exist |
| `ERR_ALREADY_VOTED` | `u104` | Caller has already voted on this proposal |
| `ERR_VOTING_CLOSED` | `u105` | Voting period has ended |
| `ERR_VOTING_STILL_OPEN` | `u106` | Voting period has not yet ended |
| `ERR_PROPOSAL_ALREADY_EXECUTED` | `u107` | Proposal has already been executed |
| `ERR_INVALID_INPUT` | `u108` | Invalid parameter value |
| `ERR_QUORUM_NOT_MET` | `u109` | Not enough tenants voted to meet quorum |

## Contract Functions

### Tenant Management

#### `register-tenant`

Registers a new tenant in the building. Only callable by the building manager.

| Parameter | Type | Description |
|---|---|---|
| `tenant` | `principal` | The address of the tenant to register |
| `unit-number` | `string-ascii 10` | The apartment unit number (must be non-empty) |

**Returns:** `(ok true)` on success.

---

#### `deactivate-tenant`

Deactivates a registered tenant, removing them from the active tenant count. Only callable by the building manager.

| Parameter | Type | Description |
|---|---|---|
| `tenant` | `principal` | The address of the tenant to deactivate |

**Returns:** `(ok true)` on success.

---

#### `reactivate-tenant`

Reactivates a previously deactivated tenant. Only callable by the building manager.

| Parameter | Type | Description |
|---|---|---|
| `tenant` | `principal` | The address of the tenant to reactivate |

**Returns:** `(ok true)` on success.

---

### Proposal Management

#### `create-proposal`

Creates a new governance proposal. Only callable by active tenants. The voting period begins immediately and lasts for the configured voting duration (in blocks).

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 100` | Short title for the proposal (must be non-empty) |
| `description` | `string-utf8 500` | Detailed description of the proposal |
| `category` | `string-ascii 20` | Category label (e.g., "maintenance", "policy", "budget") |

**Returns:** `(ok uint)` -- the new proposal ID.

---

#### `vote`

Casts a vote on an active proposal. Only callable by active tenants. Each tenant may vote once per proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to vote on |
| `in-favor` | `bool` | `true` to vote in favor, `false` to vote against |

**Returns:** `(ok true)` on success.

---

#### `close-proposal`

Closes voting on a proposal after the voting period has ended. Determines whether the proposal passed or was rejected based on quorum and approval threshold. Anyone can call this function.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to close |

**Returns:** `(ok true)` on success.

**Logic:**
- Quorum check: total votes must be >= `(tenant-count * quorum-percentage / 100)`.
- Approval check: votes-for must be >= `(total-votes * approval-threshold / 100)`.

---

#### `execute-proposal`

Marks a passed proposal as executed. Only callable by the building manager. Can only be called on proposals with status `STATUS_PASSED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to execute |

**Returns:** `(ok true)` on success.

---

### Governance Settings

All governance setting functions are restricted to the building manager.

#### `set-voting-duration`

Updates the voting duration for future proposals.

| Parameter | Type | Description |
|---|---|---|
| `new-duration` | `uint` | Voting window length in blocks (must be > 0) |

---

#### `set-quorum-percentage`

Updates the quorum percentage required for proposal validity.

| Parameter | Type | Description |
|---|---|---|
| `new-quorum` | `uint` | Quorum percentage, 1-100 |

---

#### `set-approval-threshold`

Updates the approval threshold for proposals to pass.

| Parameter | Type | Description |
|---|---|---|
| `new-threshold` | `uint` | Approval percentage, 1-100 |

---

#### `transfer-management`

Transfers the building manager role to a new address.

| Parameter | Type | Description |
|---|---|---|
| `new-manager` | `principal` | The address of the new building manager |

---

### Read-Only Functions

| Function | Parameters | Returns |
|---|---|---|
| `get-proposal` | `proposal-id: uint` | Proposal details or `none` |
| `get-tenant` | `who: principal` | Tenant info or `none` |
| `get-vote` | `proposal-id: uint, voter: principal` | Vote record or `none` |
| `get-proposal-count` | -- | Total number of proposals created |
| `get-tenant-count` | -- | Number of currently active tenants |
| `get-voting-duration` | -- | Current voting duration in blocks |
| `get-quorum-percentage` | -- | Current quorum percentage |
| `get-approval-threshold` | -- | Current approval threshold percentage |
| `get-building-manager` | -- | Current building manager principal |
| `is-tenant` | `who: principal` | `true` if the principal is an active tenant |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet:

```bash
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
sudo mv clarinet /usr/local/bin/
```

On macOS with Homebrew:

```bash
brew install clarinet
```

2. Create a new Clarinet project:

```bash
clarinet new tenant-dao
cd tenant-dao
```

3. Add the contract to your project. Place the Clarity source file at `contracts/tenant-dao.clar`.

4. Register the contract in `Clarinet.toml`:

```toml
[contracts.tenant-dao]
path = "contracts/tenant-dao.clar"
```

5. Verify the contract compiles:

```bash
clarinet check
```

## Testing

### Run the Clarinet Console

Launch an interactive REPL with the contract deployed locally:

```bash
clarinet console
```

### Example Session

```clarity
;; Register a tenant (as the deployer/building manager)
(contract-call? .tenant-dao register-tenant 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM "4B")

;; Create a proposal (as the registered tenant)
(contract-call? .tenant-dao create-proposal "Fix lobby door" u"The main lobby door has been broken for two weeks. Requesting immediate repair." "maintenance")

;; Vote on proposal 1
(contract-call? .tenant-dao vote u1 true)

;; Check proposal details
(contract-call? .tenant-dao get-proposal u1)

;; After the voting period ends, close the proposal
(contract-call? .tenant-dao close-proposal u1)

;; Execute a passed proposal (as building manager)
(contract-call? .tenant-dao execute-proposal u1)
```

### Unit Tests

Write tests in the `tests/` directory using Clarinet's testing framework:

```bash
clarinet test
```

## Deployment

### Deploy to Stacks Testnet

1. Configure your deployment plan:

```bash
clarinet deployments generate --testnet
```

2. Review the generated deployment plan in `deployments/default.testnet-plan.yaml`.

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Deploy to Stacks Mainnet

1. Generate the mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review the plan in `deployments/default.mainnet-plan.yaml`. Confirm the deployer address and cost estimates.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

After deploying, the contract deployer becomes the initial building manager. Complete the following steps:

1. Register tenants using `register-tenant` with each resident's wallet address and unit number.
2. Optionally adjust governance parameters (`set-voting-duration`, `set-quorum-percentage`, `set-approval-threshold`) to suit your building's needs.
3. Share the contract address with tenants so they can submit proposals and vote.

## Default Governance Parameters

| Parameter | Default Value | Notes |
|---|---|---|
| Voting duration | 144 blocks | Approximately 1 day on the Stacks network |
| Quorum percentage | 50% | At least half of active tenants must vote |
| Approval threshold | 51% | Simple majority of votes cast |

## License

This project is unlicensed. Add a license file as appropriate for your use case.