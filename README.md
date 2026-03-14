# KudosMint

**Version:** 1.0.0

KudosMint is a Stacks smart contract that facilitates industry-award nominations and professional achievement recognition through community consensus. Users can create award categories, nominate professionals, vote on nominees, and finalize winners -- all recorded on-chain with transparent, verifiable results.

## Overview

KudosMint provides a decentralized framework for professional recognition. Admins create award categories with voting deadlines. Community members nominate peers and cast votes. Once voting concludes, admins finalize results and declare winners. Every participant builds a persistent on-chain profile tracking their awards won, nominations received, nominations given, and votes cast.

## Features

- **Award Category Management** -- Admins create and manage award categories with configurable deadlines.
- **Peer Nominations** -- Any user can nominate a professional for an open award (self-nominations are prohibited).
- **Community Voting** -- One vote per voter per award ensures fair, sybil-resistant participation.
- **Award Finalization** -- Admins declare winners after the voting period ends.
- **On-Chain Profiles** -- Lifetime achievement stats are tracked for every participant.
- **Co-Admin Support** -- The contract owner can delegate administrative privileges.
- **Deadline Enforcement** -- Nominations and votes are rejected after the award deadline passes.
- **Duplicate Prevention** -- A nominee can only be nominated once per award; a voter can only vote once per award.

## Architecture

### Constants

| Name | Value | Description |
|------|-------|-------------|
| `CONTRACT-OWNER` | `tx-sender` (deployer) | The principal that deployed the contract; has full admin rights |
| `STATUS-OPEN` | `u1` | Award is accepting nominations and votes |
| `STATUS-CLOSED` | `u2` | Award is closed early by an admin |
| `STATUS-FINALIZED` | `u3` | Award winner has been declared |

### Error Codes

| Code | Constant | Meaning |
|------|----------|---------|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller lacks required permissions |
| `u101` | `ERR-ALREADY-EXISTS` | Nominee already nominated for this award |
| `u102` | `ERR-NOT-FOUND` | Award not found |
| `u103` | `ERR-ALREADY-VOTED` | Caller already voted for this award |
| `u104` | `ERR-VOTING-CLOSED` | Award is not open or deadline has passed |
| `u105` | `ERR-VOTING-STILL-OPEN` | Award voting period has not ended |
| `u106` | `ERR-SELF-NOMINATION` | Cannot nominate yourself |
| `u107` | `ERR-ALREADY-FINALIZED` | Award has already been finalized |
| `u108` | `ERR-INVALID-INPUT` | Invalid input parameter |
| `u109` | `ERR-NOMINEE-NOT-FOUND` | Nomination not found |

### Data Maps

| Map | Key | Description |
|-----|-----|-------------|
| `awards` | `{ award-id: uint }` | Stores award category details including title, description, status, deadline, and winner |
| `nominations` | `{ nomination-id: uint }` | Stores nomination details including nominee, nominator, reason, and vote count |
| `award-nominee-index` | `{ award-id: uint, nominee: principal }` | Maps an award+nominee pair to a nomination ID for lookups |
| `voter-record` | `{ award-id: uint, voter: principal }` | Tracks which nomination each voter voted for per award |
| `profiles` | `{ user: principal }` | Lifetime stats per user: awards won, nominations received/given, votes cast |
| `admins` | `{ admin: principal }` | Tracks co-admin status |

## Contract Functions

### Admin Management

#### `add-admin`

```
(define-public (add-admin (new-admin principal)))
```

**Parameters:**
- `new-admin` (principal) -- The address to grant admin privileges.

**Purpose:** Adds a co-admin who can create awards, close voting, and finalize winners. Only callable by the contract owner.

**Returns:** `(ok true)` on success.

---

#### `remove-admin`

```
(define-public (remove-admin (admin-to-remove principal)))
```

**Parameters:**
- `admin-to-remove` (principal) -- The address to revoke admin privileges from.

**Purpose:** Deactivates a co-admin. Only callable by the contract owner.

**Returns:** `(ok true)` on success.

---

### Award Category Management

#### `create-award`

```
(define-public (create-award (title (string-ascii 64)) (description (string-ascii 256)) (deadline uint)))
```

**Parameters:**
- `title` (string-ascii 64) -- The award category name (e.g., "Best Developer"). Must not be empty.
- `description` (string-ascii 256) -- A description of the award category.
- `deadline` (uint) -- The Stacks block height after which nominations and voting close. Must be in the future.

**Purpose:** Creates a new award category with status OPEN. Only callable by admins.

**Returns:** `(ok uint)` -- the newly assigned award ID.

---

#### `close-award`

```
(define-public (close-award (award-id uint)))
```

**Parameters:**
- `award-id` (uint) -- The ID of the award to close.

**Purpose:** Closes an open award early, preventing further nominations and votes. Only callable by admins.

**Returns:** `(ok true)` on success.

---

### Nominations

#### `nominate`

```
(define-public (nominate (award-id uint) (nominee principal) (reason (string-ascii 256))))
```

**Parameters:**
- `award-id` (uint) -- The ID of the award to nominate for.
- `nominee` (principal) -- The address of the professional being nominated.
- `reason` (string-ascii 256) -- A text explanation for the nomination.

**Purpose:** Nominates a professional for an open award. Self-nominations are not allowed. Each nominee can only be nominated once per award. Updates profiles for both the nominator and the nominee.

**Returns:** `(ok uint)` -- the newly assigned nomination ID.

---

### Voting

#### `vote`

```
(define-public (vote (award-id uint) (nomination-id uint)))
```

**Parameters:**
- `award-id` (uint) -- The ID of the award being voted on.
- `nomination-id` (uint) -- The ID of the nomination to vote for.

**Purpose:** Casts a vote for a specific nominee within an award. Each voter may vote only once per award. The nomination must belong to the specified award. Updates the voter's profile and the global vote counter.

**Returns:** `(ok true)` on success.

---

### Finalization

#### `finalize-award`

```
(define-public (finalize-award (award-id uint) (winning-nomination-id uint)))
```

**Parameters:**
- `award-id` (uint) -- The ID of the award to finalize.
- `winning-nomination-id` (uint) -- The nomination ID of the winner.

**Purpose:** Declares the winner of an award. The award must not already be finalized. The winning nomination must belong to the specified award. Updates the winner's profile. Only callable by admins.

**Returns:** `(ok principal)` -- the address of the winner.

---

### Read-Only Functions

#### `get-award`

```
(define-read-only (get-award (award-id uint)))
```

Returns the full details of an award category, or `none` if not found.

---

#### `get-nomination`

```
(define-read-only (get-nomination (nomination-id uint)))
```

Returns the full details of a nomination, or `none` if not found.

---

#### `get-nomination-by-nominee`

```
(define-read-only (get-nomination-by-nominee (award-id uint) (nominee principal)))
```

Looks up a nomination by award ID and nominee address. Returns nomination details or `none`.

---

#### `has-voted`

```
(define-read-only (has-voted (award-id uint) (voter principal)))
```

Returns `true` if the given voter has already cast a vote for the specified award, `false` otherwise.

---

#### `get-vote`

```
(define-read-only (get-vote (award-id uint) (voter principal)))
```

Returns the nomination ID that the voter voted for in the specified award, or `none`.

---

#### `get-profile`

```
(define-read-only (get-profile (user principal)))
```

Returns the lifetime achievement profile for a user (awards won, nominations received, nominations given, votes cast), or `none` if the user has no activity.

---

#### `is-admin-check`

```
(define-read-only (is-admin-check (account principal)))
```

Returns `true` if the given address is an admin (contract owner or active co-admin).

---

#### `get-next-award-id`

```
(define-read-only (get-next-award-id))
```

Returns the next award ID that will be assigned.

---

#### `get-next-nomination-id`

```
(define-read-only (get-next-nomination-id))
```

Returns the next nomination ID that will be assigned.

---

#### `get-total-votes`

```
(define-read-only (get-total-votes))
```

Returns the total number of votes cast across all awards.

---

#### `is-deadline-passed`

```
(define-read-only (is-deadline-passed (award-id uint)))
```

Returns `true` if the current block height has exceeded the award's deadline, `false` otherwise. Returns `false` if the award does not exist.

---

#### `get-winner`

```
(define-read-only (get-winner (award-id uint)))
```

Returns `(some principal)` with the winner's address if the award has been finalized, or `none` otherwise.

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Node.js](https://nodejs.org/) (v18 or later, for integration testing)

### Setup

1. Install Clarinet:

```bash
brew install hirosystems/tap/clarinet
```

Or via cargo:

```bash
cargo install clarinet-cli
```

2. Create a new Clarinet project:

```bash
clarinet new kudos-mint
cd kudos-mint
```

3. Create the contract:

```bash
clarinet contract new kudos-mint
```

4. Copy the KudosMint contract source into `contracts/kudos-mint.clar`.

5. Verify the project configuration in `Clarinet.toml` includes the contract:

```toml
[contracts.kudos-mint]
path = "contracts/kudos-mint.clar"
clarity_version = 2
epoch = 2.5
```

## Testing

### Using the Clarinet Console

Launch an interactive REPL session to test contract functions manually:

```bash
clarinet console
```

Example session:

```clarity
;; Create an award (as deployer/admin)
(contract-call? .kudos-mint create-award "Best Developer" "Recognizes outstanding development contributions" u5000)

;; Nominate someone (switch to a different caller in console)
(contract-call? .kudos-mint nominate u1 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG "Exceptional code quality and mentorship")

;; Vote for a nomination
(contract-call? .kudos-mint vote u1 u1)

;; Check award details
(contract-call? .kudos-mint get-award u1)

;; Finalize the award
(contract-call? .kudos-mint finalize-award u1 u1)
```

### Unit Tests

Create test files in the `tests/` directory. Example using Clarinet's Vitest integration:

```bash
clarinet test
```

## Deployment

### Testnet

1. Configure your deployment plan in `settings/Devnet.toml` or generate a testnet deployment:

```bash
clarinet deployments generate --testnet
```

2. Review the generated deployment plan in `deployments/default.testnet-plan.yaml`.

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

4. Monitor the deployment transaction on the [Stacks Explorer](https://explorer.stacks.co/?chain=testnet).

### Mainnet

1. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review the plan carefully in `deployments/default.mainnet-plan.yaml`.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

**Important:** Mainnet deployment costs real STX for transaction fees. Ensure your deployer wallet is funded and that you have thoroughly tested the contract on testnet first.

## Usage Flow

1. **Setup** -- The contract owner deploys the contract and optionally adds co-admins using `add-admin`.
2. **Create Awards** -- An admin creates award categories with `create-award`, setting a title, description, and block-height deadline.
3. **Nominate** -- Community members nominate professionals using `nominate`, providing the award ID, nominee address, and a reason.
4. **Vote** -- Community members vote for their preferred nominee using `vote`. Each member gets one vote per award.
5. **Finalize** -- After the voting period, an admin calls `finalize-award` with the winning nomination ID to declare the winner.
6. **Query** -- Anyone can query awards, nominations, votes, profiles, and winners using the read-only functions.

## Security Considerations

- Only the contract owner can add or remove co-admins.
- Only admins can create awards, close voting, and finalize winners.
- Self-nominations are explicitly prevented.
- Each voter is limited to one vote per award, enforced on-chain.
- Duplicate nominations (same nominee for the same award) are rejected.
- Deadline enforcement uses `stacks-block-height`, which is determined by the Stacks blockchain and cannot be manipulated by users.
- The contract does not handle STX or fungible token transfers, reducing the attack surface.

## License

This project is open source. See the repository for license details.