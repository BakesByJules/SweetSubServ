;; sweet-subserv
;; Sweet Subscription Service
;; Manage recurring confectionery subscriptions

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-subscription-inactive (err u103))
(define-constant err-already-subscribed (err u104))
(define-constant err-invalid-plan (err u105))
(define-constant err-payment-not-due (err u106))

(define-map subscription-plans
  { plan-id: uint }
  {
    plan-name: (string-ascii 50),
    monthly-price: uint,
    items-per-box: uint,
    plan-category: (string-ascii 30),
    is-active: bool,
    total-subscribers: uint
  }
)

(define-map customer-subscriptions
  { customer: principal }
  {
    plan-id: uint,
    start-block: uint,
    last-payment-block: uint,
    total-payments: uint,
    subscription-status: (string-ascii 20),
    boxes-delivered: uint
  }
)

(define-map customer-balances
  { customer: principal }
  { balance: uint, auto-pay: bool }
)

(define-data-var next-plan-id uint u1)
(define-data-var blocks-per-month uint u4320) ;; Approximate blocks in 30 days

;; Create a new subscription plan (owner only)
(define-public (create-subscription-plan 
    (plan-name (string-ascii 50)) 
    (monthly-price uint) 
    (items-per-box uint) 
    (plan-category (string-ascii 30)))
  (let ((plan-id (var-get next-plan-id)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> monthly-price u0) err-invalid-plan)
    (asserts! (> items-per-box u0) err-invalid-plan)
    (map-set subscription-plans
      { plan-id: plan-id }
      {
        plan-name: plan-name,
        monthly-price: monthly-price,
        items-per-box: items-per-box,
        plan-category: plan-category,
        is-active: true,
        total-subscribers: u0
      }
    )
    (var-set next-plan-id (+ plan-id u1))
    (ok plan-id)
  )
)

;; Subscribe to a plan
(define-public (subscribe-to-plan (plan-id uint))
  (let (
    (plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) err-not-found))
    (customer-balance (get-customer-balance tx-sender))
    (monthly-price (get monthly-price plan))
  )
    (asserts! (get is-active plan) err-subscription-inactive)
    (asserts! (>= customer-balance monthly-price) err-insufficient-balance)
    (asserts! (is-none (map-get? customer-subscriptions { customer: tx-sender })) err-already-subscribed)

    ;; Deduct payment first
    (try! (deduct-balance tx-sender monthly-price))

    ;; Create subscription
    (map-set customer-subscriptions
      { customer: tx-sender }
      {
        plan-id: plan-id,
        start-block: block-height,
        last-payment-block: block-height,
        total-payments: u1,
        subscription-status: "active",
        boxes-delivered: u0
      }
    )

    ;; Update plan subscriber count
    (map-set subscription-plans
      { plan-id: plan-id }
      (merge plan { total-subscribers: (+ (get total-subscribers plan) u1) })
    )
    (ok true)
  )
)

;; Process monthly payment for a customer
(define-public (process-monthly-payment (customer principal))
  (let (
    (subscription (unwrap! (map-get? customer-subscriptions { customer: customer }) err-not-found))
    (plan (unwrap! (map-get? subscription-plans { plan-id: (get plan-id subscription) }) err-not-found))
    (customer-balance (get-customer-balance customer))
    (monthly-price (get monthly-price plan))
    (blocks-since-payment (- block-height (get last-payment-block subscription)))
  )
    (asserts! (is-eq (get subscription-status subscription) "active") err-subscription-inactive)
    (asserts! (>= blocks-since-payment (var-get blocks-per-month)) err-payment-not-due)
    (asserts! (>= customer-balance monthly-price) err-insufficient-balance)

    ;; Deduct payment
    (try! (deduct-balance customer monthly-price))

    ;; Update subscription
    (map-set customer-subscriptions
      { customer: customer }
      (merge subscription {
        last-payment-block: block-height,
        total-payments: (+ (get total-payments subscription) u1)
      })
    )
    (ok true)
  )
)

;; Cancel subscription
(define-public (cancel-subscription)
  (let ((subscription (unwrap! (map-get? customer-subscriptions { customer: tx-sender }) err-not-found)))
    (asserts! (is-eq (get subscription-status subscription) "active") err-subscription-inactive)
    (map-set customer-subscriptions
      { customer: tx-sender }
      (merge subscription { subscription-status: "cancelled" })
    )
    (ok true)
  )
)

;; Deposit balance to account
(define-public (deposit-balance (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-plan)
    (let ((current-balance (get-customer-balance tx-sender)))
      (update-customer-balance tx-sender (+ current-balance amount))
      (ok true)
    )
  )
)

;; Mark box as delivered (owner only)
(define-public (mark-box-delivered (customer principal))
  (let ((subscription (unwrap! (map-get? customer-subscriptions { customer: customer }) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get subscription-status subscription) "active") err-subscription-inactive)
    (map-set customer-subscriptions
      { customer: customer }
      (merge subscription { boxes-delivered: (+ (get boxes-delivered subscription) u1) })
    )
    (ok true)
  )
)

;; Toggle auto-pay setting
(define-public (set-auto-pay (enabled bool))
  (let (
    (current-data (default-to { balance: u0, auto-pay: false } 
                              (map-get? customer-balances { customer: tx-sender })))
  )
    (map-set customer-balances
      { customer: tx-sender }
      (merge current-data { auto-pay: enabled })
    )
    (ok true)
  )
)

;; Deactivate a subscription plan (owner only)
(define-public (deactivate-plan (plan-id uint))
  (let ((plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set subscription-plans
      { plan-id: plan-id }
      (merge plan { is-active: false })
    )
    (ok true)
  )
)

;; Private helper: Get customer balance
(define-private (get-customer-balance (customer principal))
  (default-to u0 (get balance (map-get? customer-balances { customer: customer })))
)

;; Private helper: Update customer balance
(define-private (update-customer-balance (customer principal) (new-balance uint))
  (let (
    (current-data (default-to { balance: u0, auto-pay: false } 
                              (map-get? customer-balances { customer: customer })))
  )
    (map-set customer-balances
      { customer: customer }
      (merge current-data { balance: new-balance })
    )
  )
)

;; Private helper: Deduct balance from customer
(define-private (deduct-balance (customer principal) (amount uint))
  (let ((current-balance (get-customer-balance customer)))
    (asserts! (>= current-balance amount) err-insufficient-balance)
    (update-customer-balance customer (- current-balance amount))
    (ok true)
  )
)

;; Read-only: Get subscription plan details
(define-read-only (get-subscription-plan (plan-id uint))
  (map-get? subscription-plans { plan-id: plan-id })
)

;; Read-only: Get customer subscription details
(define-read-only (get-customer-subscription (customer principal))
  (map-get? customer-subscriptions { customer: customer })
)

;; Read-only: Get customer balance info
(define-read-only (get-balance-info (customer principal))
  (map-get? customer-balances { customer: customer })
)

;; Read-only: Check if payment is due for a customer
(define-read-only (is-payment-due (customer principal))
  (match (map-get? customer-subscriptions { customer: customer })
    subscription
      (let ((blocks-since-payment (- block-height (get last-payment-block subscription))))
        (ok (>= blocks-since-payment (var-get blocks-per-month)))
      )
    (ok false)
  )
)

;; Read-only: Get total active plans
(define-read-only (get-next-plan-id)
  (ok (var-get next-plan-id))
)