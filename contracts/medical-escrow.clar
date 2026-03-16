;; Medical Tourism Payment Escrow Contract
;; Secure payment system for international healthcare services

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-expired (err u107))
(define-constant err-not-verified (err u108))
(define-constant err-already-completed (err u109))
(define-constant err-dispute-active (err u110))
(define-constant err-invalid-rating (err u111))
(define-constant err-too-early (err u112))
(define-constant err-banned (err u113))
(define-constant err-invalid-milestone (err u114))

;; Status codes
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-completed u2)
(define-constant status-disputed u3)
(define-constant status-cancelled u4)
(define-constant status-refunded u5)

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var provider-count uint u0)
(define-data-var escrow-count uint u0)
(define-data-var dispute-count uint u0)
(define-data-var platform-fee-percent uint u2)
(define-data-var minimum-escrow-amount uint u1000000)
(define-data-var maximum-dispute-duration uint u10080)

;; Data Maps
(define-map healthcare-providers
  { provider-id: uint }
  {
    wallet: principal,
    name: (string-ascii 100),
    country: (string-ascii 50),
    specialty: (string-ascii 100),
    is-verified: bool,
    is-banned: bool,
    registration-block: uint,
    total-escrows: uint,
    completed-escrows: uint,
    total-earned: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

(define-map provider-by-wallet
  { wallet: principal }
  { provider-id: uint }
)

(define-map medical-services
  { service-id: uint }
  {
    provider-id: uint,
    service-name: (string-ascii 100),
    description: (string-ascii 500),
    price: uint,
    estimated-duration: uint,
    is-active: bool
  }
)

(define-map escrow-agreements
  { escrow-id: uint }
  {
    patient: principal,
    provider-id: uint,
    service-id: uint,
    amount: uint,
    platform-fee: uint,
    status: uint,
    created-block: uint,
    expiry-block: uint,
    completion-block: uint,
    milestones-total: uint,
    milestones-completed: uint,
    patient-approved: bool,
    provider-confirmed: bool
  }
)

(define-map escrow-milestones
  { escrow-id: uint, milestone-index: uint }
  {
    description: (string-ascii 200),
    percentage: uint,
    is-completed: bool,
    completed-block: uint,
    verified-by: (optional principal)
  }
)

(define-map disputes
  { dispute-id: uint }
  {
    escrow-id: uint,
    filed-by: principal,
    reason: (string-ascii 500),
    evidence: (string-ascii 500),
    filed-block: uint,
    resolution-deadline: uint,
    resolved: bool,
    resolution: (optional (string-ascii 500)),
    refund-amount: uint
  }
)

(define-map patient-ratings
  { escrow-id: uint }
  {
    rating: uint,
    comment: (string-ascii 300),
    rated-block: uint
  }
)

(define-map banned-users
  { user: principal }
  { banned: bool, reason: (string-ascii 200) }
)

;; Read-only functions
(define-read-only (get-provider (provider-id uint))
  (map-get? healthcare-providers { provider-id: provider-id })
)

(define-read-only (get-provider-by-wallet (wallet principal))
  (match (map-get? provider-by-wallet { wallet: wallet })
    entry (map-get? healthcare-providers { provider-id: (get provider-id entry) })
    none
  )
)

(define-read-only (get-service (service-id uint))
  (map-get? medical-services { service-id: service-id })
)

(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrow-agreements { escrow-id: escrow-id })
)

(define-read-only (get-milestone (escrow-id uint) (milestone-index uint))
  (map-get? escrow-milestones { escrow-id: escrow-id, milestone-index: milestone-index })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-rating (escrow-id uint))
  (map-get? patient-ratings { escrow-id: escrow-id })
)

(define-read-only (is-user-banned (user principal))
  (default-to false (get banned (map-get? banned-users { user: user })))
)

(define-read-only (get-contract-stats)
  (ok {
    provider-count: (var-get provider-count),
    escrow-count: (var-get escrow-count),
    dispute-count: (var-get dispute-count),
    platform-fee: (var-get platform-fee-percent),
    contract-paused: (var-get contract-paused)
  })
)

(define-read-only (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percent)) u100)
)

(define-read-only (get-provider-rating (provider-id uint))
  (match (map-get? healthcare-providers { provider-id: provider-id })
    provider
      (if (> (get rating-count provider) u0)
        (ok (/ (get rating-sum provider) (get rating-count provider)))
        (ok u0)
      )
    (err err-not-found)
  )
)

;; Public functions
(define-public (register-provider (name (string-ascii 100)) (country (string-ascii 50)) (specialty (string-ascii 100)))
  (let
    (
      (new-provider-id (+ (var-get provider-count) u1))
      (caller tx-sender)
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (is-none (map-get? provider-by-wallet { wallet: caller })) err-already-exists)
    (asserts! (not (is-user-banned caller)) err-banned)
    
    (map-set healthcare-providers
      { provider-id: new-provider-id }
      {
        wallet: caller,
        name: name,
        country: country,
        specialty: specialty,
        is-verified: false,
        is-banned: false,
        registration-block: stacks-block-height,
        total-escrows: u0,
        completed-escrows: u0,
        total-earned: u0,
        rating-sum: u0,
        rating-count: u0
      }
    )
    
    (map-set provider-by-wallet
      { wallet: caller }
      { provider-id: new-provider-id }
    )
    
    (var-set provider-count new-provider-id)
    (ok new-provider-id)
  )
)

(define-public (verify-provider (provider-id uint))
  (let
    (
      (provider (unwrap! (map-get? healthcare-providers { provider-id: provider-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set healthcare-providers
      { provider-id: provider-id }
      (merge provider { is-verified: true })
    )
    (ok true)
  )
)

(define-public (create-service (service-id uint) (service-name (string-ascii 100)) (description (string-ascii 500)) (price uint) (duration uint))
  (let
    (
      (provider-data (unwrap! (map-get? provider-by-wallet { wallet: tx-sender }) err-unauthorized))
      (provider-id (get provider-id provider-data))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: provider-id }) err-not-found))
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (get is-verified provider) err-not-verified)
    (asserts! (not (get is-banned provider)) err-banned)
    (asserts! (> price u0) err-invalid-amount)
    
    (map-set medical-services
      { service-id: service-id }
      {
        provider-id: provider-id,
        service-name: service-name,
        description: description,
        price: price,
        estimated-duration: duration,
        is-active: true
      }
    )
    (ok service-id)
  )
)

(define-public (create-escrow (service-id uint) (expiry-blocks uint) (milestones uint))
  (let
    (
      (service (unwrap! (map-get? medical-services { service-id: service-id }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id service) }) err-not-found))
      (new-escrow-id (+ (var-get escrow-count) u1))
      (amount (get price service))
      (fee (calculate-platform-fee amount))
      (total-amount (+ amount fee))
      (caller tx-sender)
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (get is-verified provider) err-not-verified)
    (asserts! (not (get is-banned provider)) err-banned)
    (asserts! (not (is-user-banned caller)) err-banned)
    (asserts! (get is-active service) err-invalid-status)
    (asserts! (>= amount (var-get minimum-escrow-amount)) err-invalid-amount)
    (asserts! (and (> milestones u0) (<= milestones u10)) err-invalid-milestone)
    
    (try! (stx-transfer? total-amount caller (as-contract tx-sender)))
    
    (map-set escrow-agreements
      { escrow-id: new-escrow-id }
      {
        patient: caller,
        provider-id: (get provider-id service),
        service-id: service-id,
        amount: amount,
        platform-fee: fee,
        status: status-pending,
        created-block: stacks-block-height,
        expiry-block: (+ stacks-block-height expiry-blocks),
        completion-block: u0,
        milestones-total: milestones,
        milestones-completed: u0,
        patient-approved: false,
        provider-confirmed: false
      }
    )
    
    (map-set healthcare-providers
      { provider-id: (get provider-id service) }
      (merge provider { total-escrows: (+ (get total-escrows provider) u1) })
    )
    
    (var-set escrow-count new-escrow-id)
    (ok new-escrow-id)
  )
)

(define-public (add-milestone (escrow-id uint) (milestone-index uint) (description (string-ascii 200)) (percentage uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get patient escrow)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-pending) err-invalid-status)
    (asserts! (< milestone-index (get milestones-total escrow)) err-invalid-milestone)
    (asserts! (and (> percentage u0) (<= percentage u100)) err-invalid-amount)
    
    (map-set escrow-milestones
      { escrow-id: escrow-id, milestone-index: milestone-index }
      {
        description: description,
        percentage: percentage,
        is-completed: false,
        completed-block: u0,
        verified-by: none
      }
    )
    (ok true)
  )
)

(define-public (activate-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get wallet provider)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-pending) err-invalid-status)
    (asserts! (< stacks-block-height (get expiry-block escrow)) err-expired)
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow { status: status-active, provider-confirmed: true })
    )
    (ok true)
  )
)

(define-public (complete-milestone (escrow-id uint) (milestone-index uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (milestone (unwrap! (map-get? escrow-milestones { escrow-id: escrow-id, milestone-index: milestone-index }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get wallet provider)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-active) err-invalid-status)
    (asserts! (not (get is-completed milestone)) err-already-completed)
    
    (map-set escrow-milestones
      { escrow-id: escrow-id, milestone-index: milestone-index }
      (merge milestone {
        is-completed: true,
        completed-block: stacks-block-height,
        verified-by: (some caller)
      })
    )
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow { milestones-completed: (+ (get milestones-completed escrow) u1) })
    )
    (ok true)
  )
)

(define-public (release-payment (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))
      (caller tx-sender)
      (amount (get amount escrow))
    )
    (asserts! (is-eq caller (get patient escrow)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-active) err-invalid-status)
    (asserts! (is-eq (get milestones-completed escrow) (get milestones-total escrow)) err-invalid-status)
    
    (try! (as-contract (stx-transfer? amount tx-sender (get wallet provider))))
    (try! (as-contract (stx-transfer? (get platform-fee escrow) tx-sender contract-owner)))
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow {
        status: status-completed,
        completion-block: stacks-block-height,
        patient-approved: true
      })
    )
    
    (map-set healthcare-providers
      { provider-id: (get provider-id escrow) }
      (merge provider {
        completed-escrows: (+ (get completed-escrows provider) u1),
        total-earned: (+ (get total-earned provider) amount)
      })
    )
    (ok true)
  )
)

(define-public (file-dispute (escrow-id uint) (reason (string-ascii 500)) (evidence (string-ascii 500)))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (new-dispute-id (+ (var-get dispute-count) u1))
      (caller tx-sender)
    )
    (asserts! (or (is-eq caller (get patient escrow))
                  (is-eq caller (get wallet (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))))
              err-unauthorized)
    (asserts! (is-eq (get status escrow) status-active) err-invalid-status)
    
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        escrow-id: escrow-id,
        filed-by: caller,
        reason: reason,
        evidence: evidence,
        filed-block: stacks-block-height,
        resolution-deadline: (+ stacks-block-height (var-get maximum-dispute-duration)),
        resolved: false,
        resolution: none,
        refund-amount: u0
      }
    )
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow { status: status-disputed })
    )
    
    (var-set dispute-count new-dispute-id)
    (ok new-dispute-id)
  )
)

(define-public (resolve-dispute (dispute-id uint) (refund-percent uint) (resolution-text (string-ascii 500)))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: (get escrow-id dispute) }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))
      (refund-amount (/ (* (get amount escrow) refund-percent) u100))
      (provider-amount (- (get amount escrow) refund-amount))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get resolved dispute)) err-already-completed)
    (asserts! (<= refund-percent u100) err-invalid-amount)
    
    (if (> refund-amount u0)
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get patient escrow))))
      true
    )
    
    (if (> provider-amount u0)
      (try! (as-contract (stx-transfer? provider-amount tx-sender (get wallet provider))))
      true
    )
    
    (try! (as-contract (stx-transfer? (get platform-fee escrow) tx-sender contract-owner)))
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        resolved: true,
        resolution: (some resolution-text),
        refund-amount: refund-amount
      })
    )
    
    (map-set escrow-agreements
      { escrow-id: (get escrow-id dispute) }
      (merge escrow { status: status-completed, completion-block: stacks-block-height })
    )
    (ok true)
  )
)

(define-public (rate-service (escrow-id uint) (rating uint) (comment (string-ascii 300)))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (provider (unwrap! (map-get? healthcare-providers { provider-id: (get provider-id escrow) }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get patient escrow)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-completed) err-invalid-status)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (is-none (map-get? patient-ratings { escrow-id: escrow-id })) err-already-exists)
    
    (map-set patient-ratings
      { escrow-id: escrow-id }
      {
        rating: rating,
        comment: comment,
        rated-block: stacks-block-height
      }
    )
    
    (map-set healthcare-providers
      { provider-id: (get provider-id escrow) }
      (merge provider {
        rating-sum: (+ (get rating-sum provider) rating),
        rating-count: (+ (get rating-count provider) u1)
      })
    )
    (ok true)
  )
)

(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (total-amount (+ (get amount escrow) (get platform-fee escrow)))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get patient escrow)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-pending) err-invalid-status)
    
    (try! (as-contract (stx-transfer? total-amount tx-sender (get patient escrow))))
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow { status: status-cancelled })
    )
    (ok true)
  )
)

(define-public (request-refund (escrow-id uint))
  (let
    (
      (escrow (unwrap! (map-get? escrow-agreements { escrow-id: escrow-id }) err-not-found))
      (total-amount (+ (get amount escrow) (get platform-fee escrow)))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get patient escrow)) err-unauthorized)
    (asserts! (is-eq (get status escrow) status-pending) err-invalid-status)
    (asserts! (>= stacks-block-height (get expiry-block escrow)) err-too-early)
    (asserts! (not (get provider-confirmed escrow)) err-invalid-status)
    
    (try! (as-contract (stx-transfer? total-amount tx-sender (get patient escrow))))
    
    (map-set escrow-agreements
      { escrow-id: escrow-id }
      (merge escrow { status: status-refunded })
    )
    (ok true)
  )
)

(define-public (ban-user (user principal) (reason (string-ascii 200)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set banned-users
      { user: user }
      { banned: true, reason: reason }
    )
    (ok true)
  )
)

(define-public (unban-user (user principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-delete banned-users { user: user })
    (ok true)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount)
    (var-set platform-fee-percent new-fee)
    (ok true)
  )
)

(define-public (update-minimum-escrow (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set minimum-escrow-amount new-minimum)
    (ok true)
  )
)

;; title: medical-escrow
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

