;; title: TenantDAO
;; version: 1.0.0
;; summary: On-chain governance for apartment complexes
;; description: TenantDAO enables resident-driven building management and policy
;;   votes. Residents register as tenants, create proposals for building policies,
;;   and vote on them. A configurable quorum and approval threshold determine outcomes.

;; ========================================
;; Constants
;; ========================================

;; Contract deployer is the initial building manager
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_ALREADY_REGISTERED (err u101))
(define-constant ERR_NOT_REGISTERED (err u102))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u103))
(define-constant ERR_ALREADY_VOTED (err u104))
(define-constant ERR_VOTING_CLOSED (err u105))
(define-constant ERR_VOTING_STILL_OPEN (err u106))
(define-constant ERR_PROPOSAL_ALREADY_EXECUTED (err u107))
(define-constant ERR_INVALID_INPUT (err u108))
(define-constant ERR_QUORUM_NOT_MET (err u109))

;; Proposal status values
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PASSED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_EXECUTED u4)

;; ========================================
;; Data Variables
;; ========================================

;; Auto-incrementing proposal ID counter
(define-data-var proposal-count uint u0)

;; Total number of registered tenants (used for quorum calculations)
(define-data-var tenant-count uint u0)

;; Voting duration in blocks (~144 blocks per day on Stacks)
(define-data-var voting-duration uint u144)

;; Quorum percentage required (e.g. u50 = 50% of tenants must vote)
(define-data-var quorum-percentage uint u50)

;; Approval threshold percentage (e.g. u51 = simple majority)
(define-data-var approval-threshold uint u51)

;; Building manager address (can transfer management)
(define-data-var building-manager principal CONTRACT_OWNER)

;; ========================================
;; Data Maps
;; ========================================

;; Registered tenants: principal -> tenant info
(define-map tenants
  principal
  {
    unit-number: (string-ascii 10),
    registered-at: uint,
    is-active: bool
  }
)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    category: (string-ascii 20),
    start-block: uint,
    end-block: uint,
    votes-for: uint,
    votes-against: uint,
    status: uint,
    executed: bool
  }
)

;; Vote tracking: {proposal-id, voter} -> vote direction
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool }
)

;; ========================================
;; Private Functions
;; ========================================

;; Check if caller is the building manager
(define-private (is-manager)
  (is-eq tx-sender (var-get building-manager))
)

;; Check if a principal is a registered active tenant
(define-private (is-active-tenant (who principal))
  (match (map-get? tenants who)
    tenant (get is-active tenant)
    false
  )
)

;; Check if voting period is still active for a proposal
(define-private (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and
      (is-eq (get status proposal) STATUS_ACTIVE)
      (<= stacks-block-height (get end-block proposal))
    )
    false
  )
)

;; ========================================
;; Public Functions
;; ========================================

;; --- Tenant Management ---

;; Register a new tenant (only building manager can add tenants)
(define-public (register-tenant (tenant principal) (unit-number (string-ascii 10)))
  (begin
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (> (len unit-number) u0) ERR_INVALID_INPUT)
    (asserts! (is-none (map-get? tenants tenant)) ERR_ALREADY_REGISTERED)
    (map-set tenants tenant {
      unit-number: unit-number,
      registered-at: stacks-block-height,
      is-active: true
    })
    (var-set tenant-count (+ (var-get tenant-count) u1))
    (ok true)
  )
)

;; Deactivate a tenant (only building manager)
(define-public (deactivate-tenant (tenant principal))
  (let
    (
      (tenant-data (unwrap! (map-get? tenants tenant) ERR_NOT_REGISTERED))
    )
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active tenant-data) ERR_NOT_REGISTERED)
    (map-set tenants tenant (merge tenant-data { is-active: false }))
    (var-set tenant-count (- (var-get tenant-count) u1))
    (ok true)
  )
)

;; Reactivate a tenant (only building manager)
(define-public (reactivate-tenant (tenant principal))
  (let
    (
      (tenant-data (unwrap! (map-get? tenants tenant) ERR_NOT_REGISTERED))
    )
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (not (get is-active tenant-data)) ERR_ALREADY_REGISTERED)
    (map-set tenants tenant (merge tenant-data { is-active: true }))
    (var-set tenant-count (+ (var-get tenant-count) u1))
    (ok true)
  )
)

;; --- Proposal Management ---

;; Create a new proposal (only active tenants)
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-utf8 500))
    (category (string-ascii 20))
  )
  (let
    (
      (new-id (+ (var-get proposal-count) u1))
      (end-block (+ stacks-block-height (var-get voting-duration)))
    )
    (asserts! (is-active-tenant tx-sender) ERR_NOT_REGISTERED)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (map-set proposals new-id {
      proposer: tx-sender,
      title: title,
      description: description,
      category: category,
      start-block: stacks-block-height,
      end-block: end-block,
      votes-for: u0,
      votes-against: u0,
      status: STATUS_ACTIVE,
      executed: false
    })
    (var-set proposal-count new-id)
    (ok new-id)
  )
)

;; Cast a vote on a proposal (only active tenants, one vote per proposal)
(define-public (vote (proposal-id uint) (in-favor bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-active-tenant tx-sender) ERR_NOT_REGISTERED)
    (asserts! (is-voting-open proposal-id) ERR_VOTING_CLOSED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { in-favor: in-favor }
    )
    ;; Update vote tallies
    (if in-favor
      (map-set proposals proposal-id
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
      )
      (map-set proposals proposal-id
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    (ok true)
  )
)

;; Close voting and determine outcome (anyone can call after voting period ends)
(define-public (close-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      (current-tenant-count (var-get tenant-count))
      (quorum-needed (/ (* current-tenant-count (var-get quorum-percentage)) u100))
      (threshold (var-get approval-threshold))
    )
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_PROPOSAL_ALREADY_EXECUTED)
    (asserts! (> stacks-block-height (get end-block proposal)) ERR_VOTING_STILL_OPEN)
    ;; Check quorum
    (asserts! (>= total-votes quorum-needed) ERR_QUORUM_NOT_MET)
    ;; Determine pass/fail based on approval threshold
    (if (>= (* (get votes-for proposal) u100) (* total-votes threshold))
      (map-set proposals proposal-id
        (merge proposal { status: STATUS_PASSED })
      )
      (map-set proposals proposal-id
        (merge proposal { status: STATUS_REJECTED })
      )
    )
    (ok true)
  )
)

;; Mark a passed proposal as executed (only building manager)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS_PASSED) ERR_PROPOSAL_NOT_FOUND)
    (asserts! (not (get executed proposal)) ERR_PROPOSAL_ALREADY_EXECUTED)
    (map-set proposals proposal-id
      (merge proposal { status: STATUS_EXECUTED, executed: true })
    )
    (ok true)
  )
)

;; --- Governance Settings (manager only) ---

;; Update voting duration (in blocks)
(define-public (set-voting-duration (new-duration uint))
  (begin
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (> new-duration u0) ERR_INVALID_INPUT)
    (var-set voting-duration new-duration)
    (ok true)
  )
)

;; Update quorum percentage
(define-public (set-quorum-percentage (new-quorum uint))
  (begin
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (and (> new-quorum u0) (<= new-quorum u100)) ERR_INVALID_INPUT)
    (var-set quorum-percentage new-quorum)
    (ok true)
  )
)

;; Update approval threshold
(define-public (set-approval-threshold (new-threshold uint))
  (begin
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (asserts! (and (> new-threshold u0) (<= new-threshold u100)) ERR_INVALID_INPUT)
    (var-set approval-threshold new-threshold)
    (ok true)
  )
)

;; Transfer building manager role
(define-public (transfer-management (new-manager principal))
  (begin
    (asserts! (is-manager) ERR_NOT_AUTHORIZED)
    (var-set building-manager new-manager)
    (ok true)
  )
)

;; ========================================
;; Read-Only Functions
;; ========================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get tenant info
(define-read-only (get-tenant (who principal))
  (map-get? tenants who)
)

;; Check if a principal has voted on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get total proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

;; Get total active tenant count
(define-read-only (get-tenant-count)
  (var-get tenant-count)
)

;; Get current voting duration
(define-read-only (get-voting-duration)
  (var-get voting-duration)
)

;; Get current quorum percentage
(define-read-only (get-quorum-percentage)
  (var-get quorum-percentage)
)

;; Get current approval threshold
(define-read-only (get-approval-threshold)
  (var-get approval-threshold)
)

;; Get the building manager
(define-read-only (get-building-manager)
  (var-get building-manager)
)

;; Check if a principal is an active tenant
(define-read-only (is-tenant (who principal))
  (is-active-tenant who)
)
