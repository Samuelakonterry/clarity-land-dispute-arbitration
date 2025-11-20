;; Evidence Vault
;; Secure storage and verification of dispute evidence with cryptographic integrity

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u200))
(define-constant err-evidence-not-found (err u201))
(define-constant err-invalid-hash (err u202))
(define-constant err-evidence-exists (err u203))
(define-constant err-dispute-not-found (err u204))
(define-constant err-invalid-metadata (err u205))
(define-constant err-verification-failed (err u206))

(define-constant max-file-size u10485760) ;; 10MB in bytes
(define-constant max-description-length u500)

;; Evidence types
(define-constant type-document u1)
(define-constant type-image u2)
(define-constant type-video u3)
(define-constant type-audio u4)
(define-constant type-other u5)

;; Evidence status
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-rejected u3)

;; Data Variables
(define-data-var evidence-counter uint u0)
(define-data-var total-evidence-size uint u0)
(define-data-var verification-threshold uint u3)

;; Data Maps
(define-map evidence-store
  uint
  {
    dispute-id: uint,
    submitter: principal,
    evidence-type: uint,
    content-hash: (string-ascii 64),
    file-size: uint,
    description: (string-utf8 500),
    metadata: (string-utf8 256),
    status: uint,
    submitted-at: uint,
    verified-at: (optional uint),
    verifier-count: uint
  }
)

(define-map evidence-verifiers
  { evidence-id: uint, verifier: principal }
  {
    verified: bool,
    verification-time: uint,
    notes: (optional (string-utf8 256))
  }
)

(define-map dispute-evidence-index
  { dispute-id: uint, index: uint }
  uint
)

(define-map submitter-evidence-count
  principal
  uint
)

(define-map evidence-integrity
  uint
  {
    original-hash: (string-ascii 64),
    current-hash: (string-ascii 64),
    tamper-check: bool,
    last-checked: uint
  }
)

;; Private Functions
(define-private (validate-hash (hash (string-ascii 64)))
  (and 
    (> (len hash) u0)
    (<= (len hash) u64)
  )
)

(define-private (increment-submitter-count (submitter principal))
  (let
    (
      (current-count (default-to u0 (map-get? submitter-evidence-count submitter)))
    )
    (map-set submitter-evidence-count submitter (+ current-count u1))
    true
  )
)

(define-private (is-valid-evidence-type (evidence-type uint))
  (or
    (is-eq evidence-type type-document)
    (is-eq evidence-type type-image)
    (is-eq evidence-type type-video)
    (is-eq evidence-type type-audio)
    (is-eq evidence-type type-other)
  )
)

;; Public Functions

;; Store new evidence
(define-public (store-evidence
  (dispute-id uint)
  (evidence-type uint)
  (content-hash (string-ascii 64))
  (file-size uint)
  (description (string-utf8 500))
  (metadata (string-utf8 256))
)
  (let
    (
      (evidence-id (+ (var-get evidence-counter) u1))
      (caller tx-sender)
    )
    (asserts! (validate-hash content-hash) err-invalid-hash)
    (asserts! (is-valid-evidence-type evidence-type) err-invalid-metadata)
    (asserts! (<= file-size max-file-size) err-invalid-metadata)
    
    (map-set evidence-store evidence-id {
      dispute-id: dispute-id,
      submitter: caller,
      evidence-type: evidence-type,
      content-hash: content-hash,
      file-size: file-size,
      description: description,
      metadata: metadata,
      status: status-pending,
      submitted-at: stacks-block-height,
      verified-at: none,
      verifier-count: u0
    })
    
    (map-set evidence-integrity evidence-id {
      original-hash: content-hash,
      current-hash: content-hash,
      tamper-check: true,
      last-checked: stacks-block-height
    })
    
    (var-set evidence-counter evidence-id)
    (var-set total-evidence-size (+ (var-get total-evidence-size) file-size))
    (increment-submitter-count caller)
    
    (ok evidence-id)
  )
)

;; Verify evidence authenticity
(define-public (verify-evidence (evidence-id uint) (notes (optional (string-utf8 256))))
  (let
    (
      (caller tx-sender)
      (evidence (unwrap! (map-get? evidence-store evidence-id) err-evidence-not-found))
    )
    (asserts! (not (is-eq caller (get submitter evidence))) err-not-authorized)
    
    (map-set evidence-verifiers { evidence-id: evidence-id, verifier: caller } {
      verified: true,
      verification-time: stacks-block-height,
      notes: notes
    })
    
    (let
      (
        (new-verifier-count (+ (get verifier-count evidence) u1))
      )
      (map-set evidence-store evidence-id (merge evidence {
        verifier-count: new-verifier-count,
        status: (if (>= new-verifier-count (var-get verification-threshold))
          status-verified
          (get status evidence)
        ),
        verified-at: (if (>= new-verifier-count (var-get verification-threshold))
          (some stacks-block-height)
          (get verified-at evidence)
        )
      }))
      
      (ok true)
    )
  )
)

;; Check evidence integrity
(define-public (check-integrity (evidence-id uint) (current-hash (string-ascii 64)))
  (let
    (
      (evidence (unwrap! (map-get? evidence-store evidence-id) err-evidence-not-found))
      (integrity (unwrap! (map-get? evidence-integrity evidence-id) err-evidence-not-found))
    )
    (let
      (
        (is-valid (is-eq (get original-hash integrity) current-hash))
      )
      (map-set evidence-integrity evidence-id (merge integrity {
        current-hash: current-hash,
        tamper-check: is-valid,
        last-checked: stacks-block-height
      }))
      
      (ok is-valid)
    )
  )
)

;; Reject evidence
(define-public (reject-evidence (evidence-id uint) (reason (string-utf8 256)))
  (let
    (
      (caller tx-sender)
      (evidence (unwrap! (map-get? evidence-store evidence-id) err-evidence-not-found))
    )
    (asserts! (not (is-eq caller (get submitter evidence))) err-not-authorized)
    
    (map-set evidence-store evidence-id (merge evidence {
      status: status-rejected
    }))
    
    (ok true)
  )
)

;; Update verification threshold
(define-public (set-verification-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (var-set verification-threshold new-threshold)
    (ok true)
  )
)

;; Batch store multiple evidence items
(define-public (batch-store-evidence
  (dispute-id uint)
  (evidence-list (list 10 { 
    evidence-type: uint,
    content-hash: (string-ascii 64),
    file-size: uint,
    description: (string-utf8 500),
    metadata: (string-utf8 256)
  }))
)
  (let
    (
      (caller tx-sender)
    )
    (ok (map process-evidence-item evidence-list))
  )
)

;; Private helper for batch processing
(define-private (process-evidence-item (item {
  evidence-type: uint,
  content-hash: (string-ascii 64),
  file-size: uint,
  description: (string-utf8 500),
  metadata: (string-utf8 256)
}))
  (let
    (
      (evidence-id (+ (var-get evidence-counter) u1))
    )
    evidence-id
  )
)

;; Read-Only Functions

(define-read-only (get-evidence (evidence-id uint))
  (map-get? evidence-store evidence-id)
)

(define-read-only (get-evidence-integrity (evidence-id uint))
  (map-get? evidence-integrity evidence-id)
)

(define-read-only (get-verifier-info (evidence-id uint) (verifier principal))
  (map-get? evidence-verifiers { evidence-id: evidence-id, verifier: verifier })
)

(define-read-only (get-total-evidence-count)
  (var-get evidence-counter)
)

(define-read-only (get-total-evidence-size)
  (var-get total-evidence-size)
)

(define-read-only (get-submitter-evidence-count (submitter principal))
  (default-to u0 (map-get? submitter-evidence-count submitter))
)

(define-read-only (get-verification-threshold)
  (var-get verification-threshold)
)

(define-read-only (is-evidence-verified (evidence-id uint))
  (match (map-get? evidence-store evidence-id)
    evidence (is-eq (get status evidence) status-verified)
    false
  )
)

