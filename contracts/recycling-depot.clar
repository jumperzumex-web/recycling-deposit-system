;; Recycling Deposit Return System
;; A decentralized platform for tracking recyclable item deposits and distributing token rewards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-center-inactive (err u106))
(define-constant err-item-inactive (err u107))
(define-constant err-invalid-quantity (err u108))
(define-constant err-transfer-failed (err u109))
(define-constant err-system-paused (err u110))

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var total-items-recycled uint u0)
(define-data-var total-tokens-distributed uint u0)
(define-data-var next-item-id uint u1)
(define-data-var next-center-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var platform-fee-percentage uint u2)
(define-data-var bonus-threshold uint u100)
(define-data-var bonus-multiplier uint u15)

;; Data Maps

;; Recyclable item types with deposit and reward information
(define-map recyclable-items
  { item-id: uint }
  {
    name: (string-ascii 50),
    material-type: (string-ascii 20),
    deposit-amount: uint,
    reward-tokens: uint,
    total-recycled: uint,
    is-active: bool
  }
)

;; Collection centers authorized to process returns
(define-map collection-centers
  { center-id: uint }
  {
    operator: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    is-active: bool,
    items-processed: uint,
    total-rewards-issued: uint
  }
)

;; User token balances and statistics
(define-map user-balances
  { user: principal }
  {
    token-balance: uint,
    total-items-returned: uint,
    total-deposits-paid: uint,
    total-rewards-earned: uint,
    member-since: uint
  }
)

;; Deposit tracking for individual users and items
(define-map user-deposits
  { user: principal, item-id: uint }
  { quantity: uint, total-deposit: uint }
)

;; Transaction history for returns
(define-map return-transactions
  { transaction-id: uint }
  {
    user: principal,
    center-id: uint,
    item-id: uint,
    quantity: uint,
    tokens-awarded: uint,
    block-height: uint
  }
)

;; Center operators mapping for quick lookups
(define-map center-operators
  { operator: principal }
  { center-id: uint }
)

;; Item name to ID mapping
(define-map item-names
  { name: (string-ascii 50) }
  { item-id: uint }
)

;; Read-only functions

(define-read-only (get-recyclable-item (item-id uint))
  (map-get? recyclable-items { item-id: item-id })
)

(define-read-only (get-collection-center (center-id uint))
  (map-get? collection-centers { center-id: center-id })
)

(define-read-only (get-user-balance (user principal))
  (default-to 
    { token-balance: u0, total-items-returned: u0, total-deposits-paid: u0, total-rewards-earned: u0, member-since: u0 }
    (map-get? user-balances { user: user })
  )
)

(define-read-only (get-user-deposit (user principal) (item-id uint))
  (default-to
    { quantity: u0, total-deposit: u0 }
    (map-get? user-deposits { user: user, item-id: item-id })
  )
)

(define-read-only (get-transaction (transaction-id uint))
  (map-get? return-transactions { transaction-id: transaction-id })
)

(define-read-only (get-center-by-operator (operator principal))
  (map-get? center-operators { operator: operator })
)

(define-read-only (get-item-by-name (name (string-ascii 50)))
  (map-get? item-names { name: name })
)

(define-read-only (get-system-stats)
  (ok {
    total-items-recycled: (var-get total-items-recycled),
    total-tokens-distributed: (var-get total-tokens-distributed),
    next-item-id: (var-get next-item-id),
    next-center-id: (var-get next-center-id),
    next-transaction-id: (var-get next-transaction-id),
    contract-paused: (var-get contract-paused),
    platform-fee: (var-get platform-fee-percentage),
    bonus-threshold: (var-get bonus-threshold)
  })
)

(define-read-only (is-contract-owner (address principal))
  (is-eq address contract-owner)
)

(define-read-only (calculate-bonus-tokens (base-tokens uint) (user-total-items uint))
  (if (>= user-total-items (var-get bonus-threshold))
    (+ base-tokens (/ (* base-tokens (var-get bonus-multiplier)) u100))
    base-tokens
  )
)

(define-read-only (get-platform-fee-percentage)
  (ok (var-get platform-fee-percentage))
)

;; Private functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (update-user-balance (user principal) (token-delta uint) (items-delta uint))
  (let
    (
      (current-balance (get-user-balance user))
      (new-token-balance (+ (get token-balance current-balance) token-delta))
      (new-items-total (+ (get total-items-returned current-balance) items-delta))
      (new-rewards-total (+ (get total-rewards-earned current-balance) token-delta))
    )
    (map-set user-balances
      { user: user }
      (merge current-balance {
        token-balance: new-token-balance,
        total-items-returned: new-items-total,
        total-rewards-earned: new-rewards-total
      })
    )
  )
)

;; Public functions

;; Administrative functions

(define-public (register-recyclable-item (name (string-ascii 50)) (material-type (string-ascii 20)) (deposit-amount uint) (reward-tokens uint))
  (let
    (
      (item-id (var-get next-item-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? item-names { name: name })) err-already-exists)
    (asserts! (> deposit-amount u0) err-invalid-amount)
    (asserts! (> reward-tokens u0) err-invalid-amount)
    
    (map-set recyclable-items
      { item-id: item-id }
      {
        name: name,
        material-type: material-type,
        deposit-amount: deposit-amount,
        reward-tokens: reward-tokens,
        total-recycled: u0,
        is-active: true
      }
    )
    (map-set item-names { name: name } { item-id: item-id })
    (var-set next-item-id (+ item-id u1))
    (ok item-id)
  )
)

(define-public (update-recyclable-item (item-id uint) (deposit-amount uint) (reward-tokens uint) (is-active bool))
  (let
    (
      (item (unwrap! (map-get? recyclable-items { item-id: item-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> deposit-amount u0) err-invalid-amount)
    (asserts! (> reward-tokens u0) err-invalid-amount)
    
    (map-set recyclable-items
      { item-id: item-id }
      (merge item {
        deposit-amount: deposit-amount,
        reward-tokens: reward-tokens,
        is-active: is-active
      })
    )
    (ok true)
  )
)

(define-public (register-collection-center (operator principal) (name (string-ascii 100)) (location (string-ascii 100)))
  (let
    (
      (center-id (var-get next-center-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? center-operators { operator: operator })) err-already-exists)
    
    (map-set collection-centers
      { center-id: center-id }
      {
        operator: operator,
        name: name,
        location: location,
        is-active: true,
        items-processed: u0,
        total-rewards-issued: u0
      }
    )
    (map-set center-operators { operator: operator } { center-id: center-id })
    (var-set next-center-id (+ center-id u1))
    (ok center-id)
  )
)

(define-public (update-collection-center (center-id uint) (is-active bool))
  (let
    (
      (center (unwrap! (map-get? collection-centers { center-id: center-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set collection-centers
      { center-id: center-id }
      (merge center { is-active: is-active })
    )
    (ok true)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

(define-public (set-bonus-parameters (threshold uint) (multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> threshold u0) err-invalid-amount)
    (asserts! (<= multiplier u50) err-invalid-amount)
    (var-set bonus-threshold threshold)
    (var-set bonus-multiplier multiplier)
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

;; User functions

(define-public (pay-deposit (item-id uint) (quantity uint))
  (let
    (
      (item (unwrap! (map-get? recyclable-items { item-id: item-id }) err-not-found))
      (deposit-per-item (get deposit-amount item))
      (total-deposit (* deposit-per-item quantity))
      (current-deposit (get-user-deposit tx-sender item-id))
      (user-balance (get-user-balance tx-sender))
    )
    (asserts! (not (var-get contract-paused)) err-system-paused)
    (asserts! (get is-active item) err-item-inactive)
    (asserts! (> quantity u0) err-invalid-quantity)
    
    (map-set user-deposits
      { user: tx-sender, item-id: item-id }
      {
        quantity: (+ (get quantity current-deposit) quantity),
        total-deposit: (+ (get total-deposit current-deposit) total-deposit)
      }
    )
    
    (if (is-eq (get member-since user-balance) u0)
      (map-set user-balances
        { user: tx-sender }
        {
          token-balance: u0,
          total-items-returned: u0,
          total-deposits-paid: total-deposit,
          total-rewards-earned: u0,
          member-since: stacks-block-height
        }
      )
      (map-set user-balances
        { user: tx-sender }
        (merge user-balance {
          total-deposits-paid: (+ (get total-deposits-paid user-balance) total-deposit)
        })
      )
    )
    (ok total-deposit)
  )
)

(define-public (process-return (user principal) (item-id uint) (quantity uint))
  (let
    (
      (center-info (unwrap! (map-get? center-operators { operator: tx-sender }) err-unauthorized))
      (center-id (get center-id center-info))
      (center (unwrap! (map-get? collection-centers { center-id: center-id }) err-not-found))
      (item (unwrap! (map-get? recyclable-items { item-id: item-id }) err-not-found))
      (user-deposit (get-user-deposit user item-id))
      (reward-per-item (get reward-tokens item))
      (base-reward (* reward-per-item quantity))
      (user-stats (get-user-balance user))
      (final-reward (calculate-bonus-tokens base-reward (get total-items-returned user-stats)))
      (platform-fee (calculate-platform-fee final-reward))
      (net-reward (- final-reward platform-fee))
      (transaction-id (var-get next-transaction-id))
    )
    (asserts! (not (var-get contract-paused)) err-system-paused)
    (asserts! (get is-active center) err-center-inactive)
    (asserts! (get is-active item) err-item-inactive)
    (asserts! (> quantity u0) err-invalid-quantity)
    (asserts! (>= (get quantity user-deposit) quantity) err-insufficient-balance)
    
    ;; Update user deposit
    (map-set user-deposits
      { user: user, item-id: item-id }
      {
        quantity: (- (get quantity user-deposit) quantity),
        total-deposit: (- (get total-deposit user-deposit) (* (get deposit-amount item) quantity))
      }
    )
    
    ;; Update user balance and stats
    (update-user-balance user net-reward quantity)
    
    ;; Update item stats
    (map-set recyclable-items
      { item-id: item-id }
      (merge item {
        total-recycled: (+ (get total-recycled item) quantity)
      })
    )
    
    ;; Update center stats
    (map-set collection-centers
      { center-id: center-id }
      (merge center {
        items-processed: (+ (get items-processed center) quantity),
        total-rewards-issued: (+ (get total-rewards-issued center) net-reward)
      })
    )
    
    ;; Record transaction
    (map-set return-transactions
      { transaction-id: transaction-id }
      {
        user: user,
        center-id: center-id,
        item-id: item-id,
        quantity: quantity,
        tokens-awarded: net-reward,
        block-height: stacks-block-height
      }
    )
    
    ;; Update global stats
    (var-set total-items-recycled (+ (var-get total-items-recycled) quantity))
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) net-reward))
    (var-set next-transaction-id (+ transaction-id u1))
    
    (ok { tokens-awarded: net-reward, transaction-id: transaction-id })
  )
)

(define-public (withdraw-tokens (amount uint))
  (let
    (
      (user-balance (get-user-balance tx-sender))
      (current-tokens (get token-balance user-balance))
    )
    (asserts! (not (var-get contract-paused)) err-system-paused)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-tokens amount) err-insufficient-balance)
    
    (map-set user-balances
      { user: tx-sender }
      (merge user-balance {
        token-balance: (- current-tokens amount)
      })
    )
    (ok amount)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-balance (get-user-balance tx-sender))
      (sender-tokens (get token-balance sender-balance))
      (recipient-balance (get-user-balance recipient))
    )
    (asserts! (not (var-get contract-paused)) err-system-paused)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= sender-tokens amount) err-insufficient-balance)
    
    (map-set user-balances
      { user: tx-sender }
      (merge sender-balance {
        token-balance: (- sender-tokens amount)
      })
    )
    
    (if (is-eq (get member-since recipient-balance) u0)
      (map-set user-balances
        { user: recipient }
        {
          token-balance: amount,
          total-items-returned: u0,
          total-deposits-paid: u0,
          total-rewards-earned: u0,
          member-since: stacks-block-height
        }
      )
      (map-set user-balances
        { user: recipient }
        (merge recipient-balance {
          token-balance: (+ (get token-balance recipient-balance) amount)
        })
      )
    )
    (ok true)
  )
)

;; title: recycling-depot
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

