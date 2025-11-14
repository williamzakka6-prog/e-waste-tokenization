;; E-Waste Tokenization Program
;; A blockchain-based platform rewarding electronic recyclers with tokens for verified e-waste processing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-recycler-suspended (err u105))
(define-constant err-not-verified (err u106))
(define-constant err-already-verified (err u107))
(define-constant err-invalid-waste-type (err u108))
(define-constant err-self-transfer (err u109))
(define-constant err-unauthorized (err u110))

;; Waste type constants
(define-constant waste-type-computer u1)
(define-constant waste-type-phone u2)
(define-constant waste-type-monitor u3)
(define-constant waste-type-battery u4)
(define-constant waste-type-small-electronics u5)
(define-constant waste-type-large-appliance u6)

;; Data Variables
(define-data-var total-recyclers uint u0)
(define-data-var total-tokens-issued uint u0)
(define-data-var total-units-processed uint u0)
(define-data-var processing-submission-counter uint u0)
(define-data-var platform-paused bool false)

;; Token rate per waste type (tokens per unit)
(define-map token-rates
  uint
  uint
)

;; Recycler data structure
(define-map recyclers
  principal
  {
    name: (string-ascii 50),
    registration-block: uint,
    total-units-processed: uint,
    total-tokens-earned: uint,
    is-active: bool,
    certification-level: uint
  }
)

;; Token balances
(define-map token-balances
  principal
  uint
)

;; Processing submissions
(define-map processing-submissions
  uint
  {
    recycler: principal,
    batch-id: (string-ascii 50),
    waste-type: uint,
    units: uint,
    weight-kg: uint,
    submission-block: uint,
    verified: bool,
    verifier: (optional principal),
    tokens-awarded: uint
  }
)

;; Batch ID tracking to prevent duplicates
(define-map batch-id-registry
  (string-ascii 50)
  bool
)

;; Transfer history
(define-map transfer-history
  uint
  {
    from: principal,
    to: principal,
    amount: uint,
    block-height: uint
  }
)

(define-data-var transfer-counter uint u0)

;; Redemption tracking
(define-map redemptions
  uint
  {
    recycler: principal,
    tokens-redeemed: uint,
    redemption-block: uint,
    redemption-type: (string-ascii 30)
  }
)

(define-data-var redemption-counter uint u0)

;; Initialize token rates
(map-set token-rates waste-type-computer u100)
(map-set token-rates waste-type-phone u50)
(map-set token-rates waste-type-monitor u75)
(map-set token-rates waste-type-battery u25)
(map-set token-rates waste-type-small-electronics u30)
(map-set token-rates waste-type-large-appliance u150)

;; Private Functions

(define-private (is-valid-waste-type (waste-type uint))
  (or
    (is-eq waste-type waste-type-computer)
    (is-eq waste-type waste-type-phone)
    (is-eq waste-type waste-type-monitor)
    (is-eq waste-type waste-type-battery)
    (is-eq waste-type waste-type-small-electronics)
    (is-eq waste-type waste-type-large-appliance)
  )
)

(define-private (calculate-token-reward (waste-type uint) (units uint))
  (let
    (
      (rate (default-to u0 (map-get? token-rates waste-type)))
    )
    (* rate units)
  )
)

;; Read-only Functions

(define-read-only (get-recycler-info (recycler principal))
  (map-get? recyclers recycler)
)

(define-read-only (get-token-balance (recycler principal))
  (default-to u0 (map-get? token-balances recycler))
)

(define-read-only (get-processing-submission (submission-id uint))
  (map-get? processing-submissions submission-id)
)

(define-read-only (get-token-rate (waste-type uint))
  (map-get? token-rates waste-type)
)

(define-read-only (get-platform-stats)
  {
    total-recyclers: (var-get total-recyclers),
    total-tokens-issued: (var-get total-tokens-issued),
    total-units-processed: (var-get total-units-processed),
    platform-paused: (var-get platform-paused)
  }
)

(define-read-only (is-recycler-registered (recycler principal))
  (is-some (map-get? recyclers recycler))
)

(define-read-only (is-recycler-active (recycler principal))
  (match (map-get? recyclers recycler)
    recycler-data (get is-active recycler-data)
    false
  )
)

(define-read-only (get-batch-status (batch-id (string-ascii 50)))
  (default-to false (map-get? batch-id-registry batch-id))
)

(define-read-only (get-transfer-details (transfer-id uint))
  (map-get? transfer-history transfer-id)
)

(define-read-only (get-redemption-details (redemption-id uint))
  (map-get? redemptions redemption-id)
)

;; Public Functions

(define-public (register-recycler (name (string-ascii 50)))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-none (map-get? recyclers caller)) err-already-exists)
    
    (map-set recyclers caller {
      name: name,
      registration-block: current-block,
      total-units-processed: u0,
      total-tokens-earned: u0,
      is-active: true,
      certification-level: u1
    })
    
    (map-set token-balances caller u0)
    (var-set total-recyclers (+ (var-get total-recyclers) u1))
    
    (ok true)
  )
)

(define-public (submit-processing 
  (batch-id (string-ascii 50))
  (waste-type uint)
  (units uint)
  (weight-kg uint)
)
  (let
    (
      (caller tx-sender)
      (submission-id (var-get processing-submission-counter))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-some (map-get? recyclers caller)) err-not-found)
    (asserts! (is-recycler-active caller) err-recycler-suspended)
    (asserts! (is-valid-waste-type waste-type) err-invalid-waste-type)
    (asserts! (> units u0) err-invalid-amount)
    (asserts! (> weight-kg u0) err-invalid-amount)
    (asserts! (is-none (map-get? batch-id-registry batch-id)) err-already-exists)
    
    (map-set processing-submissions submission-id {
      recycler: caller,
      batch-id: batch-id,
      waste-type: waste-type,
      units: units,
      weight-kg: weight-kg,
      submission-block: current-block,
      verified: false,
      verifier: none,
      tokens-awarded: u0
    })
    
    (map-set batch-id-registry batch-id true)
    (var-set processing-submission-counter (+ submission-id u1))
    
    (ok submission-id)
  )
)

(define-public (verify-processing (submission-id uint))
  (let
    (
      (caller tx-sender)
      (submission (unwrap! (map-get? processing-submissions submission-id) err-not-found))
      (recycler (get recycler submission))
      (waste-type (get waste-type submission))
      (units (get units submission))
      (tokens-to-award (calculate-token-reward waste-type units))
      (current-balance (get-token-balance recycler))
      (recycler-data (unwrap! (map-get? recyclers recycler) err-not-found))
    )
    (asserts! (is-eq caller contract-owner) err-owner-only)
    (asserts! (not (get verified submission)) err-already-verified)
    
    (map-set processing-submissions submission-id
      (merge submission {
        verified: true,
        verifier: (some caller),
        tokens-awarded: tokens-to-award
      })
    )
    
    (map-set token-balances recycler (+ current-balance tokens-to-award))
    
    (map-set recyclers recycler
      (merge recycler-data {
        total-units-processed: (+ (get total-units-processed recycler-data) units),
        total-tokens-earned: (+ (get total-tokens-earned recycler-data) tokens-to-award)
      })
    )
    
    (var-set total-tokens-issued (+ (var-get total-tokens-issued) tokens-to-award))
    (var-set total-units-processed (+ (var-get total-units-processed) units))
    
    (ok tokens-to-award)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender tx-sender)
      (sender-balance (get-token-balance sender))
      (recipient-balance (get-token-balance recipient))
      (transfer-id (var-get transfer-counter))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (not (is-eq sender recipient)) err-self-transfer)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= sender-balance amount) err-insufficient-balance)
    (asserts! (is-recycler-active sender) err-recycler-suspended)
    (asserts! (is-some (map-get? recyclers recipient)) err-not-found)
    
    (map-set token-balances sender (- sender-balance amount))
    (map-set token-balances recipient (+ recipient-balance amount))
    
    (map-set transfer-history transfer-id {
      from: sender,
      to: recipient,
      amount: amount,
      block-height: current-block
    })
    
    (var-set transfer-counter (+ transfer-id u1))
    
    (ok true)
  )
)

(define-public (redeem-tokens (amount uint) (redemption-type (string-ascii 30)))
  (let
    (
      (caller tx-sender)
      (current-balance (get-token-balance caller))
      (redemption-id (var-get redemption-counter))
      (current-block stacks-block-height)
    )
    (asserts! (not (var-get platform-paused)) err-unauthorized)
    (asserts! (is-recycler-active caller) err-recycler-suspended)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-balance amount) err-insufficient-balance)
    
    (map-set token-balances caller (- current-balance amount))
    
    (map-set redemptions redemption-id {
      recycler: caller,
      tokens-redeemed: amount,
      redemption-block: current-block,
      redemption-type: redemption-type
    })
    
    (var-set redemption-counter (+ redemption-id u1))
    
    (ok redemption-id)
  )
)

(define-public (update-certification-level (recycler principal) (new-level uint))
  (let
    (
      (caller tx-sender)
      (recycler-data (unwrap! (map-get? recyclers recycler) err-not-found))
    )
    (asserts! (is-eq caller contract-owner) err-owner-only)
    
    (map-set recyclers recycler
      (merge recycler-data { certification-level: new-level })
    )
    
    (ok true)
  )
)

;; Administrative Functions

(define-public (update-token-rate (waste-type uint) (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-valid-waste-type waste-type) err-invalid-waste-type)
    (asserts! (> new-rate u0) err-invalid-amount)
    
    (map-set token-rates waste-type new-rate)
    (ok true)
  )
)

(define-public (suspend-recycler (recycler principal))
  (let
    (
      (recycler-data (unwrap! (map-get? recyclers recycler) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set recyclers recycler
      (merge recycler-data { is-active: false })
    )
    
    (ok true)
  )
)

(define-public (reactivate-recycler (recycler principal))
  (let
    (
      (recycler-data (unwrap! (map-get? recyclers recycler) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set recyclers recycler
      (merge recycler-data { is-active: true })
    )
    
    (ok true)
  )
)

(define-public (toggle-platform-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set platform-paused (not (var-get platform-paused)))
    (ok (var-get platform-paused))
  )
)

(define-public (update-recycler-name (new-name (string-ascii 50)))
  (let
    (
      (caller tx-sender)
      (recycler-data (unwrap! (map-get? recyclers caller) err-not-found))
    )
    (map-set recyclers caller
      (merge recycler-data { name: new-name })
    )
    (ok true)
  )
)

;; title: e-waste-recycler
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

