# behavioral-commitment-engine

A decentralized accountability protocol built in Clarity for the Stacks blockchain. The contract encodes behavioral economics principles into enforceable on-chain logic. Users lock STX stakes against personal goals, earn back their stake plus multiplied rewards on verified completion, or forfeit the stake on failure. Loss aversion mechanics, milestone checkpoints, peer supporters, and incentivized nudges create a layered accountability system grounded in behavioral intervention theory.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Constants and Configuration](#constants-and-configuration)
- [Data Structures](#data-structures)
- [Read-Only Functions](#read-only-functions)
- [Public Functions](#public-functions)
- [Error Reference](#error-reference)
- [Behavioral Mechanics](#behavioral-mechanics)
- [Security Considerations](#security-considerations)
- [Deployment Notes](#deployment-notes)

---

## Overview

The behavioral-commitment-engine allows any principal to open a time-bound commitment by staking STX. The commitment encodes a goal summary, a target threshold representing measurable progress, a deadline expressed in blocks, and an optional loss-aversion multiplier. Third parties can strengthen the commitment through peer support pledges and incentivized nudges, both of which are added to the reward pool the owner earns on success. An optional designated verifier can confirm or reject completion independently of self-reported progress. Lifetime performance statistics and a credibility score are maintained per user across all commitments.

---

## Architecture

```
contract-deployer
      |
      |-- update-protocol-fee-rate
      |-- update-minimum-stake-requirement
      |-- withdraw-accumulated-fees

owner (tx-sender)
      |
      |-- create-commitment         <- stakes STX, opens commitment
      |-- record-progress           <- updates progress-tracker
      |-- register-milestone        <- adds checkpoint to commitment
      |-- claim-milestone-payout    <- claims payout when milestone met
      |-- finalize-successful-commitment  <- closes success, collects payout
      |-- declare-commitment-failed       <- closes failure, forfeits stake
      |-- save-time-preference-profile    <- stores behavioral profile

verifier (designated-verifier)
      |
      |-- submit-verifier-decision  <- confirms or rejects goal completion

supporter / nudge-dispatcher (any principal except owner)
      |
      |-- contribute-peer-support   <- pledges STX to reward pool
      |-- dispatch-behavioral-nudge <- sends message + STX incentive
```

---

## Constants and Configuration

| Identifier | Value | Description |
|---|---|---|
| `contract-deployer` | `tx-sender` at deploy time | Admin principal |
| `maximum-commitment-blocks` | `52560000` | Hard cap on commitment duration (~10 years at 10s blocks) |
| `next-commitment-id` | starts at `u0` | Auto-incrementing commitment counter |
| `protocol-fee-rate` | `u5` (5%) | Fee rate applied to the loss-aversion bonus on success |
| `minimum-stake-requirement` | `u1000000` (1 STX) | Minimum stake to open a commitment |

The deployer may update `protocol-fee-rate` (capped at 20%) and `minimum-stake-requirement` at any time.

---

## Data Structures

### commitment-records

Keyed by `uint` (commitment-id).

| Field | Type | Description |
|---|---|---|
| `owner` | `principal` | Address that opened the commitment |
| `goal-summary` | `string-ascii 256` | Human-readable goal description |
| `staked-balance` | `uint` | STX locked at creation |
| `accumulated-reward-pool` | `uint` | Total STX added by supporters and nudge dispatchers |
| `creation-block` | `uint` | Block height at creation |
| `expiry-block` | `uint` | Block height at deadline |
| `target-threshold` | `uint` | Numeric goal target |
| `progress-tracker` | `uint` | Current reported progress |
| `commitment-status` | `string-ascii 20` | `active`, `completed`, `failed`, `verified-incomplete` |
| `designated-verifier` | `(optional principal)` | Address authorized to submit a verifier decision |
| `supporter-count` | `uint` | Number of unique peer support pledges |
| `received-nudges` | `uint` | Number of nudges dispatched to this commitment |
| `loss-aversion-factor` | `uint` | Multiplier (0-10) applied to staked-balance as bonus on success |

### user-commitment-index

Keyed by `principal`. Stores a list of up to 100 commitment ids belonging to that user.

### milestone-records

Keyed by `{commitment-ref: uint, milestone-ref: uint}`.

| Field | Type | Description |
|---|---|---|
| `milestone-threshold` | `uint` | Progress value required to claim this milestone |
| `milestone-payout` | `uint` | STX amount released when milestone is claimed |
| `is-completed` | `bool` | Whether the milestone has been claimed |
| `fulfilled-at-block` | `uint` | Block height at which the milestone was claimed |

### peer-support-records

Keyed by `{commitment-ref: uint, supporter-principal: principal}`.

| Field | Type | Description |
|---|---|---|
| `pledged-amount` | `uint` | STX contributed by this supporter |
| `has-sent-nudge` | `bool` | Whether the supporter has also sent a nudge |
| `pledge-block` | `uint` | Block height of the pledge |

### user-performance-stats

Keyed by `principal`.

| Field | Type | Description |
|---|---|---|
| `lifetime-commitments` | `uint` | Total commitments opened |
| `successful-completions` | `uint` | Total commitments successfully finalized |
| `failed-attempts` | `uint` | Total commitments declared failed |
| `cumulative-staked` | `uint` | Total STX staked across all commitments |
| `cumulative-earned` | `uint` | Total STX earned on successful completions |
| `cumulative-lost` | `uint` | Total STX forfeited on failed commitments |
| `completion-rate` | `uint` | Percentage of commitments successfully completed (0-100) |
| `credibility-score` | `uint` | Reputation score, adjusted +5 on success and -5 on failure, bounded 0-100 |

### nudge-records

Keyed by `uint` (commitment-id). Stores the most recent nudge dispatched to a commitment.

| Field | Type | Description |
|---|---|---|
| `nudge-category` | `string-ascii 50` | Nudge category label |
| `nudge-message` | `string-ascii 256` | Message content |
| `nudge-sender` | `principal` | Address that dispatched the nudge |
| `sent-at-block` | `uint` | Block height at dispatch |
| `attached-incentive` | `uint` | STX amount added to the reward pool via this nudge |

### user-time-preferences

Keyed by `principal`. Stores behavioral time-preference profiles for off-chain analytics.

| Field | Type | Description |
|---|---|---|
| `time-discount-rate` | `uint` | Degree to which the user discounts future rewards (0-100) |
| `present-bias-score` | `uint` | Tendency to prefer immediate over delayed outcomes (0-100) |
| `consistency-rating` | `uint` | Self-assessed commitment consistency (0-100) |
| `nudge-responsive` | `bool` | Whether the user considers themselves responsive to nudges |

---

## Read-Only Functions

### get-commitment-record

```clarity
(get-commitment-record (commitment-id uint))
```

Returns the full commitment record for the given id, or `none` if it does not exist.

### get-user-commitment-ids

```clarity
(get-user-commitment-ids (user principal))
```

Returns the list of commitment ids associated with the given user. Returns an empty list if the user has no commitments.

### get-user-performance-stats

```clarity
(get-user-performance-stats (user principal))
```

Returns the lifetime performance statistics record for the given user.

### get-milestone-record

```clarity
(get-milestone-record (commitment-id uint) (milestone-id uint))
```

Returns the milestone record at the given commitment and milestone identifiers.

### get-peer-support-record

```clarity
(get-peer-support-record (commitment-id uint) (supporter principal))
```

Returns the peer support record for a specific supporter on a given commitment.

### get-nudge-record

```clarity
(get-nudge-record (commitment-id uint))
```

Returns the nudge record attached to the given commitment id.

### get-user-time-preference

```clarity
(get-user-time-preference (user principal))
```

Returns the behavioral time-preference profile for the given user.

### calculate-completion-rate

```clarity
(calculate-completion-rate (user principal))
```

Returns the user's goal completion rate as a percentage (0-100), computed as `(successful-completions * 100) / lifetime-commitments`. Returns `u0` if the user has no commitments on record.

### get-protocol-fee-rate

```clarity
(get-protocol-fee-rate)
```

Returns the current protocol fee rate applied to the loss-aversion bonus on successful completion.

### get-minimum-stake-requirement

```clarity
(get-minimum-stake-requirement)
```

Returns the current minimum STX amount required to open a commitment.

### estimate-potential-payout

```clarity
(estimate-potential-payout (commitment-id uint))
```

Returns the estimated gross payout if the commitment is fully completed with all accrued rewards. Computed as `staked-balance + accumulated-reward-pool + (staked-balance * loss-aversion-factor)`. Returns `ERR-RECORD-NOT-FOUND` if the commitment does not exist.

---

## Public Functions

### create-commitment

```clarity
(create-commitment
  (goal-summary (string-ascii 256))
  (stake-amount uint)
  (duration-in-blocks uint)
  (target-threshold uint)
  (loss-aversion-factor uint)
  (designated-verifier (optional principal))
)
```

Opens a new commitment. Transfers `stake-amount` STX from the caller to the contract. Assigns the next available commitment id and records all parameters. Seeds a blank performance stats entry for first-time users and increments `lifetime-commitments` and `cumulative-staked`.

**Validations:**
- `goal-summary` must be non-empty
- `stake-amount` must meet or exceed `minimum-stake-requirement`
- `duration-in-blocks` must be between 1 and `maximum-commitment-blocks` inclusive
- `target-threshold` must be greater than zero
- `loss-aversion-factor` must be at most 10
- `designated-verifier`, if provided, must not be the caller
- The caller's commitment index must have fewer than 100 entries

**Returns:** `(ok commitment-id)` on success.

---

### record-progress

```clarity
(record-progress (commitment-id uint) (progress-value uint))
```

Updates the `progress-tracker` on an active commitment. Only the owner may call this function. The commitment must be active and within its deadline. `progress-value` must not exceed `target-threshold`.

**Returns:** `(ok true)` on success.

---

### submit-verifier-decision

```clarity
(submit-verifier-decision (commitment-id uint) (goal-was-achieved bool))
```

Allows the `designated-verifier` to confirm or reject goal completion. If `goal-was-achieved` is `true`, the commitment status is set to `completed` and `progress-tracker` is set to `target-threshold`. If `false`, the status is set to `verified-incomplete`. Only callable by the designated verifier on an active commitment.

**Returns:** `(ok true)` on success.

---

### finalize-successful-commitment

```clarity
(finalize-successful-commitment (commitment-id uint))
```

Closes a successful commitment and releases funds to the owner. The commitment must be active, the deadline must not have passed, and `progress-tracker` must meet or exceed `target-threshold`. Computes payout as `staked-balance + accumulated-reward-pool + (staked-balance * loss-aversion-factor)`, deducts a protocol fee on the loss-aversion bonus, and transfers the net amount to the owner. Updates `successful-completions`, `cumulative-earned`, `completion-rate`, and increases `credibility-score` by 5.

**Payout formula:**

```
loss-aversion-bonus = staked-balance * loss-aversion-factor
gross-payout        = staked-balance + accumulated-reward-pool + loss-aversion-bonus
protocol-fee        = (loss-aversion-bonus * protocol-fee-rate) / 100
net-payout          = gross-payout - protocol-fee
```

**Returns:** `(ok net-payout)` on success.

---

### declare-commitment-failed

```clarity
(declare-commitment-failed (commitment-id uint))
```

Marks an expired or insufficient-progress commitment as failed. The commitment must be active. Either the deadline must have passed, or the caller must be the owner with progress below target. Updates `failed-attempts`, `cumulative-lost`, `completion-rate`, and decreases `credibility-score` by 5. The staked balance is forfeited and remains in the contract.

**Returns:** `(ok true)` on success.

---

### contribute-peer-support

```clarity
(contribute-peer-support (commitment-id uint) (pledge-amount uint))
```

Allows any principal except the commitment owner to contribute STX to the reward pool. Transfers `pledge-amount` from the caller to the contract, records the pledge under `peer-support-records`, increments `supporter-count`, and adds to `accumulated-reward-pool`. The commitment must be active.

**Returns:** `(ok true)` on success.

---

### dispatch-behavioral-nudge

```clarity
(dispatch-behavioral-nudge
  (commitment-id uint)
  (message-content (string-ascii 256))
  (attached-incentive uint)
)
```

Dispatches an incentivized nudge to an active commitment. Any principal may call this. Transfers `attached-incentive` STX to the contract, stores the nudge record, increments `received-nudges`, and adds to `accumulated-reward-pool`. `message-content` must be non-empty and `attached-incentive` must be greater than zero. Only one nudge record is stored per commitment; subsequent calls overwrite the previous record.

**Returns:** `(ok true)` on success.

---

### register-milestone

```clarity
(register-milestone
  (commitment-id uint)
  (milestone-id uint)
  (threshold uint)
  (payout-reward uint)
)
```

Registers a new milestone checkpoint on an active commitment. Only the commitment owner may call this. `milestone-id` must be less than 1000. `threshold` must be between 1 and `target-threshold` inclusive. `payout-reward` must be greater than zero. A milestone record may not already exist at the given `commitment-id` and `milestone-id` combination.

**Returns:** `(ok true)` on success.

---

### claim-milestone-payout

```clarity
(claim-milestone-payout (commitment-id uint) (milestone-id uint))
```

Claims the payout for a completed milestone. Only the commitment owner may call this. The commitment must be active and `progress-tracker` must meet or exceed the milestone's `milestone-threshold`. The milestone must not already be completed. Transfers `milestone-payout` STX from the contract to the owner.

**Returns:** `(ok true)` on success.

---

### save-time-preference-profile

```clarity
(save-time-preference-profile
  (time-discount-rate uint)
  (present-bias-score uint)
  (consistency-rating uint)
  (nudge-responsive bool)
)
```

Stores or overwrites the caller's behavioral time-preference profile. All uint parameters must be at most 100. This data is intended for off-chain analytics and behavioral research.

**Returns:** `(ok true)` on success.

---

### update-protocol-fee-rate

```clarity
(update-protocol-fee-rate (updated-fee-rate uint))
```

Updates the protocol fee rate applied to loss-aversion bonuses. Only callable by `contract-deployer`. `updated-fee-rate` must be at most 20.

**Returns:** `(ok true)` on success.

---

### update-minimum-stake-requirement

```clarity
(update-minimum-stake-requirement (updated-minimum uint))
```

Updates the minimum STX stake required to open a new commitment. Only callable by `contract-deployer`. `updated-minimum` must be greater than zero.

**Returns:** `(ok true)` on success.

---

### withdraw-accumulated-fees

```clarity
(withdraw-accumulated-fees (withdrawal-amount uint))
```

Transfers accumulated protocol fees from the contract balance to `contract-deployer`. Only callable by `contract-deployer`. `withdrawal-amount` must be greater than zero.

**Returns:** `(ok true)` on success.

---

## Error Reference

| Constant | Code | Trigger Condition |
|---|---|---|
| `ERR-CALLER-NOT-AUTHORIZED` | `u100` | Caller is not the owner, verifier, or deployer as required |
| `ERR-RECORD-NOT-FOUND` | `u101` | Map lookup returned none |
| `ERR-ENTRY-ALREADY-EXISTS` | `u102` | Milestone already registered at this id |
| `ERR-AMOUNT-OUT-OF-RANGE` | `u103` | Amount is zero or below required minimum |
| `ERR-DURATION-OUT-OF-RANGE` | `u104` | Duration is zero or exceeds maximum-commitment-blocks |
| `ERR-COMMITMENT-STILL-ACTIVE` | `u105` | Attempt to declare failure before deadline or owner on an unresolved commitment |
| `ERR-COMMITMENT-INACTIVE` | `u106` | Commitment status is not `active` |
| `ERR-DEADLINE-ALREADY-PASSED` | `u107` | Current block height exceeds expiry-block |
| `ERR-DEADLINE-PENDING` | `u108` | Deadline has not passed and progress is not clearly insufficient |
| `ERR-GOAL-PROGRESS-INSUFFICIENT` | `u109` | progress-tracker has not reached target-threshold or milestone-threshold |
| `ERR-STAKE-BELOW-MINIMUM` | `u110` | stake-amount is below minimum-stake-requirement |
| `ERR-GOAL-TARGET-INVALID` | `u111` | target-threshold is zero or milestone threshold exceeds target |
| `ERR-MILESTONE-ALREADY-VERIFIED` | `u112` | Milestone has already been claimed |
| `ERR-VERIFIER-NOT-VALID` | `u113` | No designated-verifier set or caller is not the verifier |
| `ERR-PARAMETER-OUT-OF-BOUNDS` | `u114` | A uint parameter exceeds its allowed maximum |
| `ERR-INPUT-VALIDATION-FAILED` | `u115` | A required string field is empty |
| `ERR-COMMITMENT-LIST-FULL` | `u116` | User's commitment index has reached the 100-entry limit |

---

## Behavioral Mechanics

### Loss Aversion

The `loss-aversion-factor` (0-10) amplifies the cost of failure psychologically by making the reward for success proportionally larger. On successful completion, the owner receives their original stake back plus `staked-balance * loss-aversion-factor` as a bonus (minus the protocol fee on that bonus). This asymmetric payoff structure is grounded in prospect theory: the pain of forfeiting the stake is weighted more heavily than the equivalent monetary gain.

### Milestone Checkpoints

Milestones allow the owner to decompose a large goal into intermediate targets. Each milestone has an independent threshold and payout. Claiming milestone payouts before the final deadline is permitted and does not close the commitment. This supports implementation intentions, a behavioral technique that improves goal attainment by creating specific sub-goal plans.

### Peer Support and Social Accountability

Third parties can contribute to the reward pool directly via `contribute-peer-support`. This increases the owner's success payout and creates social obligations that act as external commitment devices. The `supporter-count` field tracks how many unique principals have pledged, providing a visible social signal.

### Behavioral Nudges

Nudge dispatchers can attach an STX incentive alongside a message to an active commitment. The incentive enters the reward pool and the message is stored on-chain. Nudges represent a hybrid of financial and social reinforcement consistent with nudge theory interventions.

### Credibility Score

The `credibility-score` starts at 50 for new users, increases by 5 on each successful finalization, and decreases by 5 on each declared failure. It is bounded between 0 and 100. This score can be used by peer supporters and verifiers to assess a user's historical reliability before pledging support.

### Designated Verifier

When an owner sets a `designated-verifier`, that address gains the exclusive ability to confirm or deny completion via `submit-verifier-decision`. This supports externally accountable commitment schemes where self-reporting alone is insufficient. A verifier decision of `true` transitions the commitment to `completed` and allows the owner to finalize. A decision of `false` transitions it to `verified-incomplete`.

---