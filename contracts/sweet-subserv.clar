;; sweet-subserv
;; Sweet Subscription Service
;; Manage recurring confectionery subscriptions

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-subscription-inactive (err u103))
(define-constant err-already-subscribed (err u104))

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

(define-public (create-subscription-plan (plan-name (string-ascii 50)) (monthly-price uint) (items-per-box uint) (plan-category (string-ascii 30)))
  (let ((plan-id (var-get next-plan-id)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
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

(define-public (subscribe-to-plan (plan-id uint))
  (let ((plan (unwrap! (map-get? subscription-plans { plan-id: plan-id }) err-not-found))
        (customer-balance (get-customer-balance tx-sender)))
    (asserts! (get is-active plan) err-subscription-inactive)
    (asserts! (>= customer-balance (get monthly-price plan)) err-insufficient-balance)
    (asserts! (is-none (map-get? customer-subscriptions { customer: tx-sender })) err-already-subscribed)
    (map-set customer-subscriptions
      { customer: tx-sender }
      {
        plan-id: plan-id,
        start-block: stacks-block-height,
        last-payment-block: stacks-block-height,
        total-payments: u1,
        subscription-status: "active",
        boxes-delivered: u0
      }
    )
    (update-customer-balance tx-sender (- customer-balance (get monthly-price plan)))
    (map-set subscription-plans
      { plan-id: plan-id }
      (merge plan { total-subscribers: (+ (get total-subscribers plan) u1) })
    )
    (ok true)
  )
)

(define-public (process-monthly-payment (customer principal))
  (let ((subscription (unwrap! (map-get? customer-subscriptions { customer: customer }) err-not-found))
        (plan (unwrap! (map-get? subscription-plans { plan-id: (get plan-id subscription) }) err-not-found))
        (customer-balance (get-customer-balance customer)))
    (asserts! (is-eq (get subscription-status subscription) "active") err-subscription-inactive)
    (asserts! (>= (- stacks-block-height (get last-payment-block subscription)) (var-get blocks-per-month)) err-subscription-inactive)
    (asserts! (>= customer-balance (get monthly-price plan)) err-insufficient-balance)
    (map-set customer-subscriptions
      { customer: customer }
      (merge subscription {
        last-payment-block: stacks-block-height,
        total-payments: (+ (get total-payments subscription) u1)
      })
    )
    (update-customer-balance customer (- customer-balance (get monthly-price plan)))
    (ok true)
  )
)

(define-public (cancel-subscription)
  (let ((subscription (unwrap! (map-get? customer-subscriptions { customer: tx-sender }) err-not-found)))
    (map-set customer-subscriptions
      { customer: tx-sender }
      (merge subscription { subscription-status: "cancelled" })
    )
    (ok true)
  )
)

(define-public (deposit-balance (amount uint))
  (let ((current-balance (get-customer-balance tx-sender)))
    (update-customer-balance tx-sender (+ current-balance amount))
    (ok true)
  )
)

(define-public (mark-box-delivered (customer principal))
  (let ((subscription (unwrap! (map-get? customer-subscriptions { customer: customer }) err-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set customer-subscriptions
      { customer: customer }
      (merge subscription { boxes-delivered: (+ (get boxes-delivered subscription) u1) })
    )
    (ok true)
  )
)

(define-private (get-customer-balance (customer principal))
  (default-to u0 (get balance (map-get? customer-balances { customer: customer })))
)

(define-private (update-customer-balance (customer principal) (new-balance uint))
  (let ((current-data (default-to { balance: u0, auto-pay: false } 
                                  (map-get? customer-balances { customer: customer }))))
    (map-set customer-balances
      { customer: customer }
      (merge current-data { balance: new-balance })
    )
  )
)

(define-read-only (get-subscription-plan (plan-id uint))
  (map-get? subscription-plans { plan-id: plan-id })
)

(define-read-only (get-customer-subscription (customer principal))
  (map-get? customer-subscriptions { customer: customer })
)

(define-read-only (get-balance-info (customer principal))
  (map-get? customer-balances { customer: customer })
)