;; behavioral-commitment-engine
;; A decentralized accountability protocol that encodes behavioral economics principles into enforceable on-chain logic.
;; Users lock STX stakes against personal goals, earning back their stake plus multiplied rewards on verified completion,
;; or forfeiting the stake on failure. Loss aversion mechanics, milestone checkpoints, peer supporters, and
;; incentivized nudges create a layered accountability system grounded in behavioral intervention theory.

(define-constant contract-deployer tx-sender)

(define-constant ERR-CALLER-NOT-AUTHORIZED (err u100))
(define-constant ERR-RECORD-NOT-FOUND (err u101))
(define-constant ERR-ENTRY-ALREADY-EXISTS (err u102))
(define-constant ERR-AMOUNT-OUT-OF-RANGE (err u103))
(define-constant ERR-DURATION-OUT-OF-RANGE (err u104))
(define-constant ERR-COMMITMENT-STILL-ACTIVE (err u105))
(define-constant ERR-COMMITMENT-INACTIVE (err u106))
(define-constant ERR-DEADLINE-ALREADY-PASSED (err u107))
(define-constant ERR-DEADLINE-PENDING (err u108))
(define-constant ERR-GOAL-PROGRESS-INSUFFICIENT (err u109))
(define-constant ERR-STAKE-BELOW-MINIMUM (err u110))
(define-constant ERR-GOAL-TARGET-INVALID (err u111))
(define-constant ERR-MILESTONE-ALREADY-VERIFIED (err u112))
(define-constant ERR-VERIFIER-NOT-VALID (err u113))
(define-constant ERR-PARAMETER-OUT-OF-BOUNDS (err u114))
(define-constant ERR-INPUT-VALIDATION-FAILED (err u115))
(define-constant ERR-COMMITMENT-LIST-FULL (err u116))

;; Protocol configuration - controls fee rate, minimum stake, and maximum commitment window
(define-data-var next-commitment-id uint u0)
(define-data-var protocol-fee-rate uint u5)
(define-data-var minimum-stake-requirement uint u1000000)
(define-constant maximum-commitment-blocks u52560000)

;; Stores all commitment records indexed by their unique commitment id
(define-map commitment-records
    uint
    {
        owner: principal,
        goal-summary: (string-ascii 256),
        staked-balance: uint,
        accumulated-reward-pool: uint,
        creation-block: uint,
        expiry-block: uint,
        target-threshold: uint,
        progress-tracker: uint,
        commitment-status: (string-ascii 20),
        designated-verifier: (optional principal),
        supporter-count: uint,
        received-nudges: uint,
        loss-aversion-factor: uint
    }
)

;; Maps each user to the list of commitment ids they have opened
(define-map user-commitment-index
    principal
    (list 100 uint)
)

;; Milestone checkpoints for individual commitments, keyed by commitment ref and milestone ref
(define-map milestone-records
    {commitment-ref: uint, milestone-ref: uint}
    {
        milestone-threshold: uint,
        milestone-payout: uint,
        is-completed: bool,
        fulfilled-at-block: uint
    }
)

;; Tracks individual peer supporter pledges per commitment
(define-map peer-support-records
    {commitment-ref: uint, supporter-principal: principal}
    {
        pledged-amount: uint,
        has-sent-nudge: bool,
        pledge-block: uint
    }
)

;; Lifetime performance statistics per user, updated on each commitment outcome
(define-map user-performance-stats
    principal
    {
        lifetime-commitments: uint,
        successful-completions: uint,
        failed-attempts: uint,
        cumulative-staked: uint,
        cumulative-earned: uint,
        cumulative-lost: uint,
        completion-rate: uint,
        credibility-score: uint
    }
)

;; Nudge messages attached to a commitment, indexed by commitment id
(define-map nudge-records
    uint
    {
        nudge-category: (string-ascii 50),
        nudge-message: (string-ascii 256),
        nudge-sender: principal,
        sent-at-block: uint,
        attached-incentive: uint
    }
)

;; Behavioral time-preference profiles stored per user for off-chain analytics
(define-map user-time-preferences
    principal
    {
        time-discount-rate: uint,
        present-bias-score: uint,
        consistency-rating: uint,
        nudge-responsive: bool
    }
)

;; Returns the full commitment record for a given commitment id
(define-read-only (get-commitment-record (commitment-id uint))
    (ok (map-get? commitment-records commitment-id))
)

;; Returns all commitment ids associated with a given user
(define-read-only (get-user-commitment-ids (user principal))
    (ok (default-to (list) (map-get? user-commitment-index user)))
)

;; Returns the lifetime performance statistics record for a user
(define-read-only (get-user-performance-stats (user principal))
    (ok (map-get? user-performance-stats user))
)

;; Returns a specific milestone record by commitment id and milestone id
(define-read-only (get-milestone-record (commitment-id uint) (milestone-id uint))
    (ok (map-get? milestone-records {commitment-ref: commitment-id, milestone-ref: milestone-id}))
)

;; Returns peer support data for a specific supporter on a given commitment
(define-read-only (get-peer-support-record (commitment-id uint) (supporter principal))
    (ok (map-get? peer-support-records {commitment-ref: commitment-id, supporter-principal: supporter}))
)

;; Returns the nudge record attached to a given commitment id
(define-read-only (get-nudge-record (commitment-id uint))
    (ok (map-get? nudge-records commitment-id))
)

;; Returns the behavioral time-preference profile for a given user
(define-read-only (get-user-time-preference (user principal))
    (ok (map-get? user-time-preferences user))
)

;; Calculates and returns the current goal completion rate for a user as a percentage (0-100)
(define-read-only (calculate-completion-rate (user principal))
    (let
        (
            (stats (default-to
                {
                    lifetime-commitments: u0,
                    successful-completions: u0,
                    failed-attempts: u0,
                    cumulative-staked: u0,
                    cumulative-earned: u0,
                    cumulative-lost: u0,
                    completion-rate: u0,
                    credibility-score: u0
                }
                (map-get? user-performance-stats user)
            ))
        )
        (if (> (get lifetime-commitments stats) u0)
            (ok (/ (* (get successful-completions stats) u100) (get lifetime-commitments stats)))
            (ok u0)
        )
    )
)

;; Returns the current protocol fee rate applied to earned bonus rewards
(define-read-only (get-protocol-fee-rate)
    (ok (var-get protocol-fee-rate))
)

;; Returns the minimum STX amount required to open a commitment
(define-read-only (get-minimum-stake-requirement)
    (ok (var-get minimum-stake-requirement))
)

;; Estimates the maximum gross payout for a commitment if fully completed with all rewards
(define-read-only (estimate-potential-payout (commitment-id uint))
    (match (map-get? commitment-records commitment-id)
        record
        (let
            (
                (staked (get staked-balance record))
                (reward-pool (get accumulated-reward-pool record))
                (loss-factor (get loss-aversion-factor record))
            )
            (ok (+ staked (+ reward-pool (* staked loss-factor))))
        )
        ERR-RECORD-NOT-FOUND
    )
)

;; Returns true if the given string-ascii field is non-empty
(define-private (string-is-non-empty (input (string-ascii 256)))
    (> (len input) u0)
)

;; Appends a new commitment id to the user's tracked commitment index
(define-private (append-commitment-to-user-index (user principal) (commitment-id uint))
    (let
        (
            (existing-ids (default-to (list) (map-get? user-commitment-index user)))
            (updated-ids (unwrap! (as-max-len? (append existing-ids commitment-id) u100) ERR-COMMITMENT-LIST-FULL))
        )
        (map-set user-commitment-index user updated-ids)
        (ok true)
    )
)

;; Computes the protocol fee deducted from a given reward amount
(define-private (compute-protocol-fee (reward-amount uint))
    (/ (* reward-amount (var-get protocol-fee-rate)) u100)
)

;; Seeds a blank performance stats entry for a first-time user
(define-private (seed-user-performance-stats (user principal))
    (if (is-none (map-get? user-performance-stats user))
        (map-set user-performance-stats user {
            lifetime-commitments: u0,
            successful-completions: u0,
            failed-attempts: u0,
            cumulative-staked: u0,
            cumulative-earned: u0,
            cumulative-lost: u0,
            completion-rate: u0,
            credibility-score: u50
        })
        true
    )
)

;; Adjusts the user's credibility score upward on success, downward on failure, capped at 0-100
(define-private (adjust-credibility-score (user principal) (goal-achieved bool))
    (let
        (
            (stats (unwrap! (map-get? user-performance-stats user) false))
            (current-credibility (get credibility-score stats))
            (updated-credibility (if goal-achieved
                (if (< current-credibility u100) (+ current-credibility u5) u100)
                (if (> current-credibility u5) (- current-credibility u5) u0)
            ))
        )
        (map-set user-performance-stats user (merge stats {credibility-score: updated-credibility}))
    )
)

;; Creates a new commitment with a stake deposit, goal parameters, and an optional designated verifier
(define-public (create-commitment
    (goal-summary (string-ascii 256))
    (stake-amount uint)
    (duration-in-blocks uint)
    (target-threshold uint)
    (loss-aversion-factor uint)
    (designated-verifier (optional principal))
)
    (let
        (
            (commitment-id (var-get next-commitment-id))
            (caller tx-sender)
        )
        (asserts! (string-is-non-empty goal-summary) ERR-INPUT-VALIDATION-FAILED)
        (asserts! (>= stake-amount (var-get minimum-stake-requirement)) ERR-STAKE-BELOW-MINIMUM)
        (asserts! (and (> duration-in-blocks u0) (<= duration-in-blocks maximum-commitment-blocks)) ERR-DURATION-OUT-OF-RANGE)
        (asserts! (> target-threshold u0) ERR-GOAL-TARGET-INVALID)
        (asserts! (<= loss-aversion-factor u10) ERR-PARAMETER-OUT-OF-BOUNDS)
        (asserts! (match designated-verifier
            verifier-addr (not (is-eq verifier-addr caller))
            true
        ) ERR-VERIFIER-NOT-VALID)

        (try! (stx-transfer? stake-amount caller (as-contract tx-sender)))

        (map-set commitment-records commitment-id {
            owner: caller,
            goal-summary: goal-summary,
            staked-balance: stake-amount,
            accumulated-reward-pool: u0,
            creation-block: stacks-block-height,
            expiry-block: (+ stacks-block-height duration-in-blocks),
            target-threshold: target-threshold,
            progress-tracker: u0,
            commitment-status: "active",
            designated-verifier: designated-verifier,
            supporter-count: u0,
            received-nudges: u0,
            loss-aversion-factor: loss-aversion-factor
        })

        (begin
            (seed-user-performance-stats caller)
            (try! (append-commitment-to-user-index caller commitment-id))
            (var-set next-commitment-id (+ commitment-id u1))

            (let
                (
                    (stats (unwrap! (map-get? user-performance-stats caller) ERR-RECORD-NOT-FOUND))
                )
                (map-set user-performance-stats caller (merge stats {
                    lifetime-commitments: (+ (get lifetime-commitments stats) u1),
                    cumulative-staked: (+ (get cumulative-staked stats) stake-amount)
                }))
            )

            (ok commitment-id)
        )
    )
)

;; Records a new progress value against an active commitment, must not exceed the target threshold
(define-public (record-progress (commitment-id uint) (progress-value uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (caller tx-sender)
        )
        (asserts! (is-eq (get owner record) caller) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (<= stacks-block-height (get expiry-block record)) ERR-DEADLINE-ALREADY-PASSED)
        (asserts! (<= progress-value (get target-threshold record)) ERR-PARAMETER-OUT-OF-BOUNDS)

        (map-set commitment-records commitment-id (merge record {
            progress-tracker: progress-value
        }))

        (ok true)
    )
)

;; Allows the designated verifier to confirm or reject goal completion on behalf of the owner
(define-public (submit-verifier-decision (commitment-id uint) (goal-was-achieved bool))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (verifier-addr (unwrap! (get designated-verifier record) ERR-VERIFIER-NOT-VALID))
        )
        (asserts! (is-eq tx-sender verifier-addr) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)

        (if goal-was-achieved
            (map-set commitment-records commitment-id (merge record {
                commitment-status: "completed",
                progress-tracker: (get target-threshold record)
            }))
            (map-set commitment-records commitment-id (merge record {
                commitment-status: "verified-incomplete"
            }))
        )

        (ok true)
    )
)

;; Finalizes a successful commitment and releases the staked balance plus earned rewards to the owner
(define-public (finalize-successful-commitment (commitment-id uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (owner (get owner record))
            (stats (unwrap! (map-get? user-performance-stats owner) ERR-RECORD-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender owner) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (>= (get progress-tracker record) (get target-threshold record)) ERR-GOAL-PROGRESS-INSUFFICIENT)
        (asserts! (<= stacks-block-height (get expiry-block record)) ERR-DEADLINE-ALREADY-PASSED)

        (let
            (
                (staked (get staked-balance record))
                (reward-pool (get accumulated-reward-pool record))
                (loss-factor (get loss-aversion-factor record))
                (loss-aversion-bonus (* staked loss-factor))
                (gross-payout (+ staked (+ reward-pool loss-aversion-bonus)))
                (protocol-fee (compute-protocol-fee loss-aversion-bonus))
                (net-payout (- gross-payout protocol-fee))
            )

            (try! (as-contract (stx-transfer? net-payout tx-sender owner)))

            (map-set commitment-records commitment-id (merge record {
                commitment-status: "completed"
            }))

            (map-set user-performance-stats owner (merge stats {
                successful-completions: (+ (get successful-completions stats) u1),
                cumulative-earned: (+ (get cumulative-earned stats) net-payout),
                completion-rate: (/ (* (+ (get successful-completions stats) u1) u100) (get lifetime-commitments stats))
            }))

            (adjust-credibility-score owner true)

            (ok net-payout)
        )
    )
)

;; Marks an expired or abandoned commitment as failed and forfeits the staked balance
(define-public (declare-commitment-failed (commitment-id uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (owner (get owner record))
            (stats (unwrap! (map-get? user-performance-stats owner) ERR-RECORD-NOT-FOUND))
        )
        (asserts! (or (is-eq tx-sender owner) (> stacks-block-height (get expiry-block record))) ERR-COMMITMENT-STILL-ACTIVE)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (or
            (> stacks-block-height (get expiry-block record))
            (< (get progress-tracker record) (get target-threshold record))
        ) ERR-DEADLINE-PENDING)

        (let
            (
                (forfeited-stake (get staked-balance record))
            )

            (map-set commitment-records commitment-id (merge record {
                commitment-status: "failed"
            }))

            (map-set user-performance-stats owner (merge stats {
                failed-attempts: (+ (get failed-attempts stats) u1),
                cumulative-lost: (+ (get cumulative-lost stats) forfeited-stake),
                completion-rate: (/ (* (get successful-completions stats) u100) (get lifetime-commitments stats))
            }))

            (adjust-credibility-score owner false)

            (ok true)
        )
    )
)

;; Allows a third party to contribute funds to a commitment's reward pool as peer support
(define-public (contribute-peer-support (commitment-id uint) (pledge-amount uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (supporter tx-sender)
        )
        (asserts! (not (is-eq supporter (get owner record))) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (> pledge-amount u0) ERR-AMOUNT-OUT-OF-RANGE)

        (try! (stx-transfer? pledge-amount supporter (as-contract tx-sender)))

        (map-set peer-support-records
            {commitment-ref: commitment-id, supporter-principal: supporter}
            {
                pledged-amount: pledge-amount,
                has-sent-nudge: false,
                pledge-block: stacks-block-height
            }
        )

        (map-set commitment-records commitment-id (merge record {
            accumulated-reward-pool: (+ (get accumulated-reward-pool record) pledge-amount),
            supporter-count: (+ (get supporter-count record) u1)
        }))

        (ok true)
    )
)

;; Dispatches an incentivized behavioral nudge to a commitment, adding an STX incentive to the reward pool
(define-public (dispatch-behavioral-nudge (commitment-id uint) (message-content (string-ascii 256)) (attached-incentive uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (nudge-dispatcher tx-sender)
            (validated-message (begin
                (asserts! (string-is-non-empty message-content) ERR-INPUT-VALIDATION-FAILED)
                message-content
            ))
        )
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (> attached-incentive u0) ERR-AMOUNT-OUT-OF-RANGE)

        (try! (stx-transfer? attached-incentive nudge-dispatcher (as-contract tx-sender)))

        (map-set nudge-records commitment-id {
            nudge-category: "peer-encouragement",
            nudge-message: validated-message,
            nudge-sender: nudge-dispatcher,
            sent-at-block: stacks-block-height,
            attached-incentive: attached-incentive
        })

        (map-set commitment-records commitment-id (merge record {
            received-nudges: (+ (get received-nudges record) u1),
            accumulated-reward-pool: (+ (get accumulated-reward-pool record) attached-incentive)
        }))

        (ok true)
    )
)

;; Registers a new milestone checkpoint on a commitment with a progress threshold and payout reward
(define-public (register-milestone (commitment-id uint) (milestone-id uint) (threshold uint) (payout-reward uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (validated-milestone-id (begin
                (asserts! (< milestone-id u1000) ERR-PARAMETER-OUT-OF-BOUNDS)
                milestone-id
            ))
            (validated-payout (begin
                (asserts! (> payout-reward u0) ERR-AMOUNT-OUT-OF-RANGE)
                payout-reward
            ))
        )
        (asserts! (is-eq tx-sender (get owner record)) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (and (> threshold u0) (<= threshold (get target-threshold record))) ERR-GOAL-TARGET-INVALID)
        (asserts! (is-none (map-get? milestone-records {commitment-ref: commitment-id, milestone-ref: validated-milestone-id})) ERR-ENTRY-ALREADY-EXISTS)

        (map-set milestone-records
            {commitment-ref: commitment-id, milestone-ref: validated-milestone-id}
            {
                milestone-threshold: threshold,
                milestone-payout: validated-payout,
                is-completed: false,
                fulfilled-at-block: u0
            }
        )

        (ok true)
    )
)

;; Claims the payout for a completed milestone once the progress tracker meets or exceeds its threshold
(define-public (claim-milestone-payout (commitment-id uint) (milestone-id uint))
    (let
        (
            (record (unwrap! (map-get? commitment-records commitment-id) ERR-RECORD-NOT-FOUND))
            (validated-milestone-id (begin
                (asserts! (< milestone-id u1000) ERR-PARAMETER-OUT-OF-BOUNDS)
                milestone-id
            ))
            (milestone (unwrap! (map-get? milestone-records {commitment-ref: commitment-id, milestone-ref: validated-milestone-id}) ERR-RECORD-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get owner record)) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (is-eq (get commitment-status record) "active") ERR-COMMITMENT-INACTIVE)
        (asserts! (>= (get progress-tracker record) (get milestone-threshold milestone)) ERR-GOAL-PROGRESS-INSUFFICIENT)
        (asserts! (not (get is-completed milestone)) ERR-MILESTONE-ALREADY-VERIFIED)

        (try! (as-contract (stx-transfer? (get milestone-payout milestone) tx-sender (get owner record))))

        (map-set milestone-records
            {commitment-ref: commitment-id, milestone-ref: validated-milestone-id}
            (merge milestone {
                is-completed: true,
                fulfilled-at-block: stacks-block-height
            })
        )

        (ok true)
    )
)

;; Saves a user's behavioral time-preference profile capturing discount rate, present bias, and nudge responsiveness
(define-public (save-time-preference-profile
    (time-discount-rate uint)
    (present-bias-score uint)
    (consistency-rating uint)
    (nudge-responsive bool)
)
    (begin
        (asserts! (<= time-discount-rate u100) ERR-PARAMETER-OUT-OF-BOUNDS)
        (asserts! (<= present-bias-score u100) ERR-PARAMETER-OUT-OF-BOUNDS)
        (asserts! (<= consistency-rating u100) ERR-PARAMETER-OUT-OF-BOUNDS)

        (map-set user-time-preferences tx-sender {
            time-discount-rate: time-discount-rate,
            present-bias-score: present-bias-score,
            consistency-rating: consistency-rating,
            nudge-responsive: nudge-responsive
        })

        (ok true)
    )
)

;; Updates the protocol fee rate applied to earned bonus rewards on successful commitment completion
(define-public (update-protocol-fee-rate (updated-fee-rate uint))
    (begin
        (asserts! (is-eq tx-sender contract-deployer) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (<= updated-fee-rate u20) ERR-PARAMETER-OUT-OF-BOUNDS)
        (var-set protocol-fee-rate updated-fee-rate)
        (ok true)
    )
)

;; Updates the minimum STX stake required to open a new commitment
(define-public (update-minimum-stake-requirement (updated-minimum uint))
    (begin
        (asserts! (is-eq tx-sender contract-deployer) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (> updated-minimum u0) ERR-AMOUNT-OUT-OF-RANGE)
        (var-set minimum-stake-requirement updated-minimum)
        (ok true)
    )
)

;; Withdraws accumulated protocol fees from the contract balance to the deployer's principal
(define-public (withdraw-accumulated-fees (withdrawal-amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-deployer) ERR-CALLER-NOT-AUTHORIZED)
        (asserts! (> withdrawal-amount u0) ERR-AMOUNT-OUT-OF-RANGE)
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender contract-deployer)))
        (ok true)
    )
)