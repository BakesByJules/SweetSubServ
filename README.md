# Sweet Subscription Service (SweetSubServ)

A Clarity smart contract for managing recurring confectionery subscription services on the Stacks blockchain.

## Overview

Sweet Subscription Service enables businesses to create and manage subscription-based confectionery boxes with automated payment processing, customer balance management, and delivery tracking.

## Features

- **Subscription Plan Management**: Create and manage multiple subscription tiers
- **Customer Subscriptions**: Allow customers to subscribe to plans with automatic billing
- **Balance System**: Pre-paid balance system for seamless recurring payments
- **Delivery Tracking**: Track box deliveries for each customer
- **Auto-Pay Support**: Optional automatic payment processing
- **Plan Activation/Deactivation**: Owner can enable or disable plans

## Contract Constants

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `err-owner-only` | Action requires contract owner privileges |
| u101 | `err-not-found` | Resource not found |
| u102 | `err-insufficient-balance` | Customer balance too low |
| u103 | `err-subscription-inactive` | Subscription is not active |
| u104 | `err-already-subscribed` | Customer already has an active subscription |
| u105 | `err-invalid-plan` | Invalid plan parameters |
| u106 | `err-payment-not-due` | Payment not yet due |

### Configuration

- **Blocks per month**: ~4,320 blocks (approximately 30 days)
- **Contract Owner**: Set at deployment time (`tx-sender`)

## Data Structures

### Subscription Plans

```clarity
{
  plan-name: (string-ascii 50),
  monthly-price: uint,
  items-per-box: uint,
  plan-category: (string-ascii 30),
  is-active: bool,
  total-subscribers: uint
}
```

### Customer Subscriptions

```clarity
{
  plan-id: uint,
  start-block: uint,
  last-payment-block: uint,
  total-payments: uint,
  subscription-status: (string-ascii 20),
  boxes-delivered: uint
}
```

### Customer Balances

```clarity
{
  balance: uint,
  auto-pay: bool
}
```

## Public Functions

### Owner Functions

#### `create-subscription-plan`

Create a new subscription plan.

```clarity
(create-subscription-plan 
  (plan-name (string-ascii 50))
  (monthly-price uint)
  (items-per-box uint)
  (plan-category (string-ascii 30)))
```

**Parameters:**
- `plan-name`: Name of the subscription plan
- `monthly-price`: Cost per month in micro-STX
- `items-per-box`: Number of items included per box
- `plan-category`: Category (e.g., "chocolate", "candy", "mixed")

**Returns:** `(ok plan-id)` or error

**Example:**
```clarity
(contract-call? .sweet-subserv create-subscription-plan 
  "Premium Chocolate Box" 
  u1000000 
  u10 
  "chocolate")
```

---

#### `mark-box-delivered`

Mark a box as delivered for a customer.

```clarity
(mark-box-delivered (customer principal))
```

**Parameters:**
- `customer`: Principal address of the customer

**Returns:** `(ok true)` or error

---

#### `deactivate-plan`

Deactivate a subscription plan (prevents new subscriptions).

```clarity
(deactivate-plan (plan-id uint))
```

**Parameters:**
- `plan-id`: ID of the plan to deactivate

**Returns:** `(ok true)` or error

---

### Customer Functions

#### `subscribe-to-plan`

Subscribe to a subscription plan.

```clarity
(subscribe-to-plan (plan-id uint))
```

**Parameters:**
- `plan-id`: ID of the plan to subscribe to

**Requirements:**
- Customer must have sufficient balance
- Plan must be active
- Customer must not already have an active subscription

**Returns:** `(ok true)` or error

**Example:**
```clarity
(contract-call? .sweet-subserv subscribe-to-plan u1)
```

---

#### `deposit-balance`

Deposit funds to your account balance.

```clarity
(deposit-balance (amount uint))
```

**Parameters:**
- `amount`: Amount to deposit in micro-STX

**Returns:** `(ok true)` or error

**Example:**
```clarity
(contract-call? .sweet-subserv deposit-balance u5000000)
```

---

#### `cancel-subscription`

Cancel your active subscription.

```clarity
(cancel-subscription)
```

**Returns:** `(ok true)` or error

---

#### `set-auto-pay`

Enable or disable automatic payment processing.

```clarity
(set-auto-pay (enabled bool))
```

**Parameters:**
- `enabled`: `true` to enable auto-pay, `false` to disable

**Returns:** `(ok true)` or error

---

#### `process-monthly-payment`

Process a monthly payment for a customer (can be called by anyone).

```clarity
(process-monthly-payment (customer principal))
```

**Parameters:**
- `customer`: Principal address of the customer

**Requirements:**
- At least one month (4,320 blocks) must have passed since last payment
- Customer must have sufficient balance
- Subscription must be active

**Returns:** `(ok true)` or error

---

## Read-Only Functions

#### `get-subscription-plan`

Get details of a subscription plan.

```clarity
(get-subscription-plan (plan-id uint))
```

**Returns:** Plan details or `none`

---

#### `get-customer-subscription`

Get a customer's subscription details.

```clarity
(get-customer-subscription (customer principal))
```

**Returns:** Subscription details or `none`

---

#### `get-balance-info`

Get a customer's balance information.

```clarity
(get-balance-info (customer principal))
```

**Returns:** Balance info or `none`

---

#### `is-payment-due`

Check if a payment is due for a customer.

```clarity
(is-payment-due (customer principal))
```

**Returns:** `(ok true)` if payment is due, `(ok false)` otherwise

---

#### `get-next-plan-id`

Get the next plan ID that will be assigned.

```clarity
(get-next-plan-id)
```

**Returns:** `(ok next-plan-id)`

---

## Usage Flow

### For Contract Owners

1. **Deploy the contract**
2. **Create subscription plans** using `create-subscription-plan`
3. **Monitor subscriptions** using read-only functions
4. **Mark deliveries** using `mark-box-delivered`
5. **Deactivate plans** if needed using `deactivate-plan`

### For Customers

1. **Deposit funds** using `deposit-balance`
2. **Subscribe to a plan** using `subscribe-to-plan`
3. **Enable auto-pay** (optional) using `set-auto-pay`
4. **Process monthly payments** manually or wait for automatic processing
5. **Cancel subscription** if needed using `cancel-subscription`

## Example Workflow

```clarity
;; Owner creates a plan
(contract-call? .sweet-subserv create-subscription-plan 
  "Deluxe Candy Box" 
  u2000000 
  u15 
  "mixed")
;; Returns: (ok u1)

;; Customer deposits balance
(contract-call? .sweet-subserv deposit-balance u10000000)
;; Returns: (ok true)

;; Customer subscribes
(contract-call? .sweet-subserv subscribe-to-plan u1)
;; Returns: (ok true)

;; Customer enables auto-pay
(contract-call? .sweet-subserv set-auto-pay true)
;; Returns: (ok true)

;; Check subscription status
(contract-call? .sweet-subserv get-customer-subscription tx-sender)

;; After 4,320 blocks, process payment
(contract-call? .sweet-subserv process-monthly-payment tx-sender)
;; Returns: (ok true)

;; Owner marks delivery
(contract-call? .sweet-subserv mark-box-delivered 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
;; Returns: (ok true)
```

## Testing

Run Clarinet checks:

```bash
clarinet check
```

Run tests:

```bash
clarinet test
```

## Development

### Requirements

- Clarinet 0.31.1 or later
- Clarity 2

### Project Structure

```
.
├── contracts/
│   └── sweet-subserv.clar
├── tests/
│   └── sweet-subserv_test.ts
├── settings/
│   └── Devnet.toml
└── Clarinet.toml
```

## Security Considerations

1. **Balance Management**: Always ensure customers have sufficient balance before processing payments
2. **Owner Privileges**: Only the contract owner can create plans, deactivate them, and mark deliveries
3. **Subscription Limits**: Customers can only have one active subscription at a time
4. **Payment Timing**: Payments can only be processed once per month (4,320 blocks)
5. **No Refunds**: The contract does not include automatic refund functionality

## Future Enhancements

- Multi-subscription support per customer
- Referral program
- Loyalty rewards system
- Gift subscriptions
- Pause/resume functionality
- Partial refunds on cancellation
- STX token integration for payments

## License

MIT License

## Contact

For questions or support, please open an issue in the repository.

---

**Note**: This contract is provided as-is. Always audit smart contracts before deploying to production.