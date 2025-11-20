;; Land Dispute Arbitration Engine
;; Coordinates dispute cases, mediator selection, evidence submission, voting, and final verdict publishing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-dispute-not-found (err u101))
(define-constant err-already-voted (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-dispute-closed (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-not-mediator (err u106))
(define-constant err-already-mediator (err u107))
(define-constant err-invalid-vote (err u108))

(define-constant min-mediator-stake u1000000)
(define-constant dispute-fee u50000)

;; Dispute status
(define-constant status-open u1)
(define-constant status-voting u2)
(define-constant status-closed u3)

;; Vote options
(define-constant vote-plaintiff u1)
(define-constant vote-defendant u2)

;; Data Variables
(define-data-var dispute-nonce uint u0)
(define-data-var evidence-nonce uint u0)
(define-data-var total-mediators uint u0)

;; Data Maps
(define-map disputes
  uint
  {
    plaintiff: principal,
    defendant: principal,
    land-id: (string-ascii 64),
    description: (string-utf8 500),
    status: uint,
    created-at: uint,
    total-votes-plaintiff: uint,
    total-votes-defendant: uint,
    verdict: (optional uint),
    reward-pool: uint
  }
)

(define-map mediators
  principal
  {
    stake-amount: uint,
    total-cases: uint,
    active: bool,
    registered-at: uint
  }
)

(define-map dispute-mediators
  { dispute-id: uint, mediator: principal }
  {
    voted: bool,
    vote: (optional uint),
    vote-weight: uint
  }
)

(define-map evidence-records
  uint
  {
    dispute-id: uint,
    submitter: principal,
    evidence-hash: (string-ascii 64),
    description: (string-utf8 256),
    submitted-at: uint
  }
)

;; Private Functions
(define-private (is-dispute-party (dispute-id uint) (party principal))
  (match (map-get? disputes dispute-id)
    dispute (or 
      (is-eq party (get plaintiff dispute))
      (is-eq party (get defendant dispute))
    )
    false
  )
)

(define-private (calculate-vote-weight (stake uint))
  (/ stake u100000)
)

;; Public Functions

;; Register as a mediator by staking tokens
(define-public (register-mediator (stake-amount uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (>= stake-amount min-mediator-stake) err-insufficient-stake)
    (asserts! (is-none (map-get? mediators caller)) err-already-mediator)
    
    (map-set mediators caller {
      stake-amount: stake-amount,
      total-cases: u0,
      active: true,
      registered-at: stacks-block-height
    })
    
    (var-set total-mediators (+ (var-get total-mediators) u1))
    (ok true)
  )
)

;; Create a new land dispute
(define-public (create-dispute 
  (defendant principal)
  (land-id (string-ascii 64))
  (description (string-utf8 500))
)
  (let
    (
      (dispute-id (+ (var-get dispute-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (not (is-eq caller defendant)) err-not-authorized)
    
    (map-set disputes dispute-id {
      plaintiff: caller,
      defendant: defendant,
      land-id: land-id,
      description: description,
      status: status-open,
      created-at: stacks-block-height,
      total-votes-plaintiff: u0,
      total-votes-defendant: u0,
      verdict: none,
      reward-pool: dispute-fee
    })
    
    (var-set dispute-nonce dispute-id)
    (ok dispute-id)
  )
)

;; Submit evidence for a dispute
(define-public (submit-evidence
  (dispute-id uint)
  (evidence-hash (string-ascii 64))
  (description (string-utf8 256))
)
  (let
    (
      (evidence-id (+ (var-get evidence-nonce) u1))
      (caller tx-sender)
      (dispute (unwrap! (map-get? disputes dispute-id) err-dispute-not-found))
    )
    (asserts! (is-dispute-party dispute-id caller) err-not-authorized)
    (asserts! (< (get status dispute) status-closed) err-dispute-closed)
    
    (map-set evidence-records evidence-id {
      dispute-id: dispute-id,
      submitter: caller,
      evidence-hash: evidence-hash,
      description: description,
      submitted-at: stacks-block-height
    })
    
    (var-set evidence-nonce evidence-id)
    (ok evidence-id)
  )
)

;; Join a dispute as a mediator
(define-public (join-as-mediator (dispute-id uint))
  (let
    (
      (caller tx-sender)
      (dispute (unwrap! (map-get? disputes dispute-id) err-dispute-not-found))
      (mediator-info (unwrap! (map-get? mediators caller) err-not-mediator))
    )
    (asserts! (get active mediator-info) err-not-authorized)
    (asserts! (is-eq (get status dispute) status-open) err-invalid-status)
    
    (map-set dispute-mediators { dispute-id: dispute-id, mediator: caller } {
      voted: false,
      vote: none,
      vote-weight: (calculate-vote-weight (get stake-amount mediator-info))
    })
    
    (ok true)
  )
)

;; Move dispute to voting phase
(define-public (start-voting (dispute-id uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-dispute-not-found))
    )
    (asserts! 
      (or 
        (is-eq tx-sender (get plaintiff dispute))
        (is-eq tx-sender (get defendant dispute))
      )
      err-not-authorized
    )
    (asserts! (is-eq (get status dispute) status-open) err-invalid-status)
    
    (map-set disputes dispute-id (merge dispute { status: status-voting }))
    (ok true)
  )
)

;; Cast a vote on a dispute
(define-public (cast-vote (dispute-id uint) (vote-choice uint))
  (let
    (
      (caller tx-sender)
      (dispute (unwrap! (map-get? disputes dispute-id) err-dispute-not-found))
      (mediator-record (unwrap! 
        (map-get? dispute-mediators { dispute-id: dispute-id, mediator: caller })
        err-not-mediator
      ))
    )
    (asserts! (is-eq (get status dispute) status-voting) err-invalid-status)
    (asserts! (not (get voted mediator-record)) err-already-voted)
    (asserts! 
      (or (is-eq vote-choice vote-plaintiff) (is-eq vote-choice vote-defendant))
      err-invalid-vote
    )
    
    (let
      (
        (weight (get vote-weight mediator-record))
        (updated-plaintiff-votes 
          (if (is-eq vote-choice vote-plaintiff)
            (+ (get total-votes-plaintiff dispute) weight)
            (get total-votes-plaintiff dispute)
          )
        )
        (updated-defendant-votes
          (if (is-eq vote-choice vote-defendant)
            (+ (get total-votes-defendant dispute) weight)
            (get total-votes-defendant dispute)
          )
        )
      )
      
      (map-set dispute-mediators { dispute-id: dispute-id, mediator: caller } 
        (merge mediator-record { voted: true, vote: (some vote-choice) })
      )
      
      (map-set disputes dispute-id (merge dispute {
        total-votes-plaintiff: updated-plaintiff-votes,
        total-votes-defendant: updated-defendant-votes
      }))
      
      (ok true)
    )
  )
)

;; Finalize dispute and publish verdict
(define-public (finalize-dispute (dispute-id uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-dispute-not-found))
    )
    (asserts! (is-eq (get status dispute) status-voting) err-invalid-status)
    (asserts! 
      (or 
        (is-eq tx-sender (get plaintiff dispute))
        (is-eq tx-sender (get defendant dispute))
        (is-eq tx-sender contract-owner)
      )
      err-not-authorized
    )
    
    (let
      (
        (plaintiff-votes (get total-votes-plaintiff dispute))
        (defendant-votes (get total-votes-defendant dispute))
        (winner (if (> plaintiff-votes defendant-votes) vote-plaintiff vote-defendant))
      )
      
      (map-set disputes dispute-id (merge dispute {
        status: status-closed,
        verdict: (some winner)
      }))
      
      (ok winner)
    )
  )
)

;; Read-Only Functions

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes dispute-id)
)

(define-read-only (get-mediator (mediator principal))
  (map-get? mediators mediator)
)

(define-read-only (get-evidence (evidence-id uint))
  (map-get? evidence-records evidence-id)
)

(define-read-only (get-mediator-vote (dispute-id uint) (mediator principal))
  (map-get? dispute-mediators { dispute-id: dispute-id, mediator: mediator })
)

(define-read-only (get-dispute-count)
  (var-get dispute-nonce)
)

(define-read-only (get-total-mediators)
  (var-get total-mediators)
)

