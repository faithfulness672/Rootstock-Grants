;; ============================================================
;; Rootstock Grants - On-Chain Grants Platform on Stacks
;; ============================================================
;; Milestone-based grant disbursement with on-chain governance.
;; Proposals are voted on by token holders. Funds are locked in
;; escrow and released incrementally as milestones are approved.
;; ============================================================

;; -------------------------------------------------------
;; Constants
;; -------------------------------------------------------
(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND      (err u101))
(define-constant ERR-PROPOSAL-NOT-ACTIVE     (err u102))
(define-constant ERR-ALREADY-VOTED           (err u103))
(define-constant ERR-VOTING-CLOSED           (err u104))
(define-constant ERR-VOTING-OPEN             (err u105))
(define-constant ERR-INSUFFICIENT-FUNDS      (err u106))
(define-constant ERR-MILESTONE-NOT-FOUND     (err u107))
(define-constant ERR-MILESTONE-ALREADY-DONE  (err u108))
(define-constant ERR-PROPOSAL-NOT-APPROVED   (err u109))
(define-constant ERR-INVALID-AMOUNT          (err u110))
(define-constant ERR-INVALID-MILESTONES      (err u111))
(define-constant ERR-TRANSFER-FAILED         (err u112))
(define-constant ERR-ALREADY-REVIEWER        (err u113))
(define-constant ERR-NOT-REVIEWER            (err u114))
(define-constant ERR-QUORUM-NOT-MET          (err u115))

;; Governance parameters
(define-constant VOTING-PERIOD-BLOCKS   u1440)
(define-constant QUORUM-THRESHOLD       u3)
(define-constant MAX-MILESTONES         u10)
(define-constant MIN-GRANT-AMOUNT       u1000000)
(define-constant MAX-GRANT-AMOUNT       u1000000000000)

;; -------------------------------------------------------
;; Data vars
;; -------------------------------------------------------
(define-data-var proposal-nonce uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var total-grants-disbursed uint u0)
(define-data-var total-proposals-funded uint u0)

;; -------------------------------------------------------
;; Data maps
;; -------------------------------------------------------

(define-map proposals
  { proposal-id: uint }
  {
    proposer:          principal,
    title:             (string-ascii 80),
    description:       (string-utf8 500),
    requested-amount:  uint,
    approved-amount:   uint,
    disbursed-amount:  uint,
    milestone-count:   uint,
    milestones-done:   uint,
    yes-votes:         uint,
    no-votes:          uint,
    status:            (string-ascii 20),
    created-at-block:  uint,
    voting-ends-block: uint,
    funded-at-block:   (optional uint)
  }
)

(define-map milestones
  { proposal-id: uint, milestone-index: uint }
  {
    description:    (string-utf8 200),
    payout-amount:  uint,
    completed:      bool,
    approved:       bool,
    submitted-at:   (optional uint),
    approved-at:    (optional uint),
    proof-url:      (optional (string-utf8 200))
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool }
)

(define-map reviewers
  { reviewer: principal }
  { active: bool }
)

(define-map milestone-approvals
  { proposal-id: uint, milestone-index: uint, reviewer: principal }
  { approved: bool }
)

(define-map milestone-approval-count
  { proposal-id: uint, milestone-index: uint }
  { count: uint }
)

;; -------------------------------------------------------
;; Read-only helpers
;; -------------------------------------------------------

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-milestone (proposal-id uint) (milestone-index uint))
  (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (is-reviewer (addr principal))
  (default-to false (get active (map-get? reviewers { reviewer: addr })))
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-total-disbursed)
  (var-get total-grants-disbursed)
)

(define-read-only (get-proposal-count)
  (var-get proposal-nonce)
)

(define-read-only (get-milestone-approval-count (proposal-id uint) (milestone-index uint))
  (default-to u0
    (get count (map-get? milestone-approval-count
      { proposal-id: proposal-id, milestone-index: milestone-index })))
)

(define-read-only (has-approved-milestone (proposal-id uint) (milestone-index uint) (reviewer principal))
  (default-to false
    (get approved (map-get? milestone-approvals
      { proposal-id: proposal-id, milestone-index: milestone-index, reviewer: reviewer })))
)

(define-read-only (is-voting-open (proposal-id uint))
  (match (get-proposal proposal-id)
    proposal (and
      (is-eq (get status proposal) "active")
      (<= block-height (get voting-ends-block proposal)))
    false
  )
)

;; -------------------------------------------------------
;; Admin: Reviewer management
;; -------------------------------------------------------

(define-public (add-reviewer (reviewer principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-reviewer reviewer)) ERR-ALREADY-REVIEWER)
    (map-set reviewers { reviewer: reviewer } { active: true })
    (ok true)
  )
)

(define-public (remove-reviewer (reviewer principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-reviewer reviewer) ERR-NOT-REVIEWER)
    (map-set reviewers { reviewer: reviewer } { active: false })
    (ok true)
  )
)

;; -------------------------------------------------------
;; Treasury
;; -------------------------------------------------------

(define-public (fund-treasury (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok (var-get treasury-balance))
  )
)

;; -------------------------------------------------------
;; Proposals: Submit
;; -------------------------------------------------------

(define-public (submit-proposal
    (title (string-ascii 80))
    (description (string-utf8 500))
    (requested-amount uint)
    (milestone-amounts (list 10 uint))
    (milestone-descs (list 10 (string-utf8 200))))
  (let
    (
      (proposal-id (+ (var-get proposal-nonce) u1))
      (milestone-count (len milestone-amounts))
      (amount-sum (fold + milestone-amounts u0))
    )
    (asserts! (>= requested-amount MIN-GRANT-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts! (<= requested-amount MAX-GRANT-AMOUNT) ERR-INVALID-AMOUNT)
    (asserts! (> milestone-count u0) ERR-INVALID-MILESTONES)
    (asserts! (<= milestone-count MAX-MILESTONES) ERR-INVALID-MILESTONES)
    (asserts! (is-eq (len milestone-descs) milestone-count) ERR-INVALID-MILESTONES)
    (asserts! (is-eq amount-sum requested-amount) ERR-INVALID-AMOUNT)

    (map-set proposals { proposal-id: proposal-id }
      {
        proposer:          tx-sender,
        title:             title,
        description:       description,
        requested-amount:  requested-amount,
        approved-amount:   u0,
        disbursed-amount:  u0,
        milestone-count:   milestone-count,
        milestones-done:   u0,
        yes-votes:         u0,
        no-votes:          u0,
        status:            "active",
        created-at-block:  block-height,
        voting-ends-block: (+ block-height VOTING-PERIOD-BLOCKS),
        funded-at-block:   none
      }
    )
(var-set proposal-nonce proposal-id)
    (ok proposal-id)
  )
)

(define-public (add-milestone
    (proposal-id uint)
    (index uint)
    (description (string-utf8 200))
    (payout-amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set milestones
      { proposal-id: proposal-id, milestone-index: index }
      {
        description:    description,
        payout-amount:  payout-amount,
        completed:      false,
        approved:       false,
        submitted-at:   none,
        approved-at:    none,
        proof-url:      none
      }
    )
    (ok true)
  )
)

;; -------------------------------------------------------
;; Voting
;; -------------------------------------------------------

(define-public (cast-vote (proposal-id uint) (vote bool))
  (let
    (
      (proposal (unwrap! (get-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts! (is-eq (get status proposal) "active") ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (<= block-height (get voting-ends-block proposal)) ERR-VOTING-CLOSED)
    (asserts! (is-none (get-vote proposal-id tx-sender)) ERR-ALREADY-VOTED)

    (map-set votes { proposal-id: proposal-id, voter: tx-sender } { vote: vote })

    (if vote
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { yes-votes: (+ (get yes-votes proposal) u1) }))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { no-votes: (+ (get no-votes proposal) u1) }))
    )
    (ok true)
  )
)

;; -------------------------------------------------------
;; Finalize vote
;; -------------------------------------------------------

(define-public (finalize-vote (proposal-id uint))
  (let
    (
      (proposal (unwrap! (get-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts! (is-eq (get status proposal) "active") ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (> block-height (get voting-ends-block proposal)) ERR-VOTING-OPEN)

    (let
      (
        (yes-votes (get yes-votes proposal))
        (no-votes  (get no-votes proposal))
        (quorum-met (>= yes-votes QUORUM-THRESHOLD))
        (majority (> yes-votes no-votes))
        (new-status (if (and quorum-met majority) "approved" "rejected"))
      )
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal
          {
            status: new-status,
            approved-amount: (if (and quorum-met majority)
                                 (get requested-amount proposal) u0),
            funded-at-block: (if (and quorum-met majority)
                                 (some block-height) none)
          }
        )
      )
      (if (and quorum-met majority)
        (begin
          (asserts! (>= (var-get treasury-balance) (get requested-amount proposal))
                    ERR-INSUFFICIENT-FUNDS)
          (var-set total-proposals-funded (+ (var-get total-proposals-funded) u1))
        )
        true
      )
      (ok new-status)
    )
  )
)

;; -------------------------------------------------------
;; Milestones: Proposer submits proof
;; -------------------------------------------------------

(define-public (submit-milestone-completion
    (proposal-id uint)
    (milestone-index uint)
    (proof-url (string-utf8 200)))
  (let
    (
      (proposal  (unwrap! (get-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
      (milestone (unwrap! (get-milestone proposal-id milestone-index) ERR-MILESTONE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get proposer proposal)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) "approved") ERR-PROPOSAL-NOT-APPROVED)
    (asserts! (not (get completed milestone)) ERR-MILESTONE-ALREADY-DONE)

    (map-set milestones
      { proposal-id: proposal-id, milestone-index: milestone-index }
      (merge milestone
        {
          completed:    true,
          submitted-at: (some block-height),
          proof-url:    (some proof-url)
        }
      )
    )
    (ok true)
  )
)

;; -------------------------------------------------------
;; Milestones: Reviewer approves + triggers payout
;; -------------------------------------------------------

(define-public (approve-milestone (proposal-id uint) (milestone-index uint))
  (let
    (
      (proposal  (unwrap! (get-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
      (milestone (unwrap! (get-milestone proposal-id milestone-index) ERR-MILESTONE-NOT-FOUND))
      (approvals (get-milestone-approval-count proposal-id milestone-index))
    )
    (asserts! (is-reviewer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status proposal) "approved") ERR-PROPOSAL-NOT-APPROVED)
    (asserts! (get completed milestone) ERR-MILESTONE-NOT-FOUND)
    (asserts! (not (get approved milestone)) ERR-MILESTONE-ALREADY-DONE)
    (asserts! (not (has-approved-milestone proposal-id milestone-index tx-sender)) ERR-ALREADY-VOTED)

    (map-set milestone-approvals
      { proposal-id: proposal-id, milestone-index: milestone-index, reviewer: tx-sender }
      { approved: true }
    )
    (map-set milestone-approval-count
      { proposal-id: proposal-id, milestone-index: milestone-index }
      { count: (+ approvals u1) }
    )

    (if (>= (+ approvals u1) u2)
      (try! (release-milestone-funds proposal-id milestone-index proposal milestone))
      true
    )
    (ok true)
  )
)

(define-private (release-milestone-funds
    (proposal-id uint)
    (milestone-index uint)
    (proposal {
      proposer: principal, title: (string-ascii 80),
      description: (string-utf8 500), requested-amount: uint,
      approved-amount: uint, disbursed-amount: uint,
      milestone-count: uint, milestones-done: uint,
      yes-votes: uint, no-votes: uint, status: (string-ascii 20),
      created-at-block: uint, voting-ends-block: uint,
      funded-at-block: (optional uint)
    })
    (milestone {
      description: (string-utf8 200), payout-amount: uint,
      completed: bool, approved: bool,
      submitted-at: (optional uint), approved-at: (optional uint),
      proof-url: (optional (string-utf8 200))
    }))
  (let
    (
      (payout        (get payout-amount milestone))
      (new-disbursed (+ (get disbursed-amount proposal) payout))
      (new-done      (+ (get milestones-done proposal) u1))
      (all-done      (is-eq new-done (get milestone-count proposal)))
    )
    (asserts! (>= (var-get treasury-balance) payout) ERR-INSUFFICIENT-FUNDS)

    (try! (as-contract (stx-transfer? payout tx-sender (get proposer proposal))))

    (var-set treasury-balance (- (var-get treasury-balance) payout))
    (var-set total-grants-disbursed (+ (var-get total-grants-disbursed) payout))

    (map-set milestones
      { proposal-id: proposal-id, milestone-index: milestone-index }
      (merge milestone { approved: true, approved-at: (some block-height) })
    )

    (map-set proposals { proposal-id: proposal-id }
      (merge proposal
        {
          disbursed-amount: new-disbursed,
          milestones-done:  new-done,
          status: (if all-done "completed" "approved")
        }
      )
    )
    (ok true)
  )
)

;; -------------------------------------------------------
;; Admin: Cancel proposal
;; -------------------------------------------------------

(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (get-proposal proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
    (asserts!
      (or (is-eq tx-sender CONTRACT-OWNER)
          (is-eq tx-sender (get proposer proposal)))
      ERR-NOT-AUTHORIZED)
    (asserts!
      (or (is-eq (get status proposal) "active")
          (is-eq (get status proposal) "approved"))
      ERR-PROPOSAL-NOT-ACTIVE)
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal { status: "cancelled" })
    )
    (ok true)
  )
)

;; -------------------------------------------------------
;; Admin: Withdraw excess treasury
;; -------------------------------------------------------

(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok true)
  )
)