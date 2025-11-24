;; title: OptionPrime
;; version: 1.0.0
;; summary: AMM pool for synthetic Bitcoin options and derivatives trading
;; description: Provides liquidity for call/put options on synthetic BTC with automated market making

;; traits
;;

;; token definitions
;; LP token for liquidity providers
(define-fungible-token lp-token)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-enough-balance (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-pool-empty (err u103))
(define-constant err-option-not-found (err u104))
(define-constant err-option-expired (err u105))
(define-constant err-option-not-expired (err u106))
(define-constant err-not-option-owner (err u107))
(define-constant err-invalid-strike (err u108))
(define-constant err-invalid-expiry (err u109))
(define-constant err-insufficient-collateral (err u110))
(define-constant err-already-exercised (err u111))
(define-constant err-paused (err u112))

;; Protocol parameters
(define-constant basis-points u10000)
(define-constant min-premium-rate u50) ;; 0.5% minimum premium
(define-constant protocol-fee-rate u30) ;; 0.3% protocol fee
(define-constant min-expiry-blocks u144) ;; ~1 day minimum
(define-constant max-expiry-blocks u4320) ;; ~30 days maximum

;; data vars
(define-data-var pool-balance uint u0)
(define-data-var total-lp-supply uint u0)
(define-data-var option-nonce uint u0)
(define-data-var oracle-price uint u50000000000) ;; Price in micro-units (50,000 USD default)
(define-data-var protocol-fees uint u0)
(define-data-var is-paused bool false)
(define-data-var total-locked-collateral uint u0)

;; data maps
;; Option position details
(define-map options
  { option-id: uint }
  {
    owner: principal,
    option-type: (string-ascii 4), ;; "call" or "put"
    strike-price: uint,
    expiry-block: uint,
    size: uint,
    premium-paid: uint,
    collateral-locked: uint,
    is-exercised: bool
  }
)

;; LP positions tracking
(define-map lp-deposits
  { provider: principal }
  { amount: uint, block-deposited: uint }
)

;; User option holdings
(define-map user-options
  { user: principal }
  { option-ids: (list 50 uint) }
)

;; public functions

;; Add liquidity to the pool
(define-public (add-liquidity (amount uint))
  (let
    (
      (current-pool (var-get pool-balance))
      (current-supply (var-get total-lp-supply))
      (lp-to-mint (if (is-eq current-supply u0)
                      amount
                      (/ (* amount current-supply) current-pool)))
    )
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> amount u0) err-invalid-amount)

    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Mint LP tokens
    (try! (ft-mint? lp-token lp-to-mint tx-sender))

    ;; Update state
    (var-set pool-balance (+ current-pool amount))
    (var-set total-lp-supply (+ current-supply lp-to-mint))

    ;; Update LP deposit record
    (map-set lp-deposits
      { provider: tx-sender }
      { amount: (+ (get-lp-deposit tx-sender) amount), block-deposited: stacks-block-height }
    )

    (ok lp-to-mint)
  )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-amount uint))
  (let
    (
      (current-pool (var-get pool-balance))
      (current-supply (var-get total-lp-supply))
      (locked-collateral (var-get total-locked-collateral))
      (available-pool (- current-pool locked-collateral))
      (stx-to-return (/ (* lp-amount available-pool) current-supply))
      (sender-balance (ft-get-balance lp-token tx-sender))
    )
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> lp-amount u0) err-invalid-amount)
    (asserts! (<= lp-amount sender-balance) err-not-enough-balance)
    (asserts! (> available-pool u0) err-pool-empty)
    (asserts! (<= stx-to-return available-pool) err-insufficient-collateral)

    ;; Burn LP tokens
    (try! (ft-burn? lp-token lp-amount tx-sender))

    ;; Transfer STX back to user
    (try! (as-contract (stx-transfer? stx-to-return tx-sender tx-sender)))

    ;; Update state
    (var-set pool-balance (- current-pool stx-to-return))
    (var-set total-lp-supply (- current-supply lp-amount))

    (ok stx-to-return)
  )
)

;; Buy an option (call or put)
(define-public (buy-option (option-type (string-ascii 4)) (strike-price uint) (expiry-blocks uint) (size uint))
  (let
    (
      (option-id (var-get option-nonce))
      (current-price (var-get oracle-price))
      (premium (calculate-premium option-type strike-price expiry-blocks size current-price))
      (collateral-required (calculate-collateral option-type strike-price size))
      (protocol-fee (/ (* premium protocol-fee-rate) basis-points))
      (total-cost (+ premium protocol-fee))
      (available-collateral (- (var-get pool-balance) (var-get total-locked-collateral)))
    )
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> size u0) err-invalid-amount)
    (asserts! (> strike-price u0) err-invalid-strike)
    (asserts! (>= expiry-blocks min-expiry-blocks) err-invalid-expiry)
    (asserts! (<= expiry-blocks max-expiry-blocks) err-invalid-expiry)
    (asserts! (or (is-eq option-type "call") (is-eq option-type "put")) err-invalid-amount)
    (asserts! (<= collateral-required available-collateral) err-insufficient-collateral)

    ;; Transfer premium to contract
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))

    ;; Create option
    (map-set options
      { option-id: option-id }
      {
        owner: tx-sender,
        option-type: option-type,
        strike-price: strike-price,
        expiry-block: (+ stacks-block-height expiry-blocks),
        size: size,
        premium-paid: premium,
        collateral-locked: collateral-required,
        is-exercised: false
      }
    )

    ;; Update user's option list
    (update-user-options tx-sender option-id)

    ;; Update state
    (var-set option-nonce (+ option-id u1))
    (var-set pool-balance (+ (var-get pool-balance) total-cost))
    (var-set protocol-fees (+ (var-get protocol-fees) protocol-fee))
    (var-set total-locked-collateral (+ (var-get total-locked-collateral) collateral-required))

    (ok option-id)
  )
)

;; Exercise an option
(define-public (exercise-option (option-id uint))
  (let
    (
      (option (unwrap! (map-get? options { option-id: option-id }) err-option-not-found))
      (current-price (var-get oracle-price))
      (payout (calculate-payout
                (get option-type option)
                (get strike-price option)
                (get size option)
                current-price))
    )
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (is-eq (get owner option) tx-sender) err-not-option-owner)
    (asserts! (<= stacks-block-height (get expiry-block option)) err-option-expired)
    (asserts! (not (get is-exercised option)) err-already-exercised)
    (asserts! (> payout u0) err-invalid-amount)

    ;; Transfer payout to option holder
    (try! (as-contract (stx-transfer? payout tx-sender tx-sender)))

    ;; Mark option as exercised
    (map-set options
      { option-id: option-id }
      (merge option { is-exercised: true })
    )

    ;; Update pool state
    (var-set pool-balance (- (var-get pool-balance) payout))
    (var-set total-locked-collateral (- (var-get total-locked-collateral) (get collateral-locked option)))

    (ok payout)
  )
)

;; Expire worthless option (anyone can call to free up collateral)
(define-public (expire-option (option-id uint))
  (let
    (
      (option (unwrap! (map-get? options { option-id: option-id }) err-option-not-found))
    )
    (asserts! (> stacks-block-height (get expiry-block option)) err-option-not-expired)
    (asserts! (not (get is-exercised option)) err-already-exercised)

    ;; Mark option as exercised (expired)
    (map-set options
      { option-id: option-id }
      (merge option { is-exercised: true })
    )

    ;; Release locked collateral
    (var-set total-locked-collateral (- (var-get total-locked-collateral) (get collateral-locked option)))

    (ok true)
  )
)

;; Admin: Update oracle price
(define-public (set-oracle-price (new-price uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-price u0) err-invalid-amount)
    (var-set oracle-price new-price)
    (ok true)
  )
)

;; Admin: Pause/unpause contract
(define-public (set-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set is-paused paused)
    (ok true)
  )
)

;; Admin: Withdraw protocol fees
(define-public (withdraw-fees (recipient principal))
  (let
    (
      (fees (var-get protocol-fees))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> fees u0) err-invalid-amount)

    (try! (as-contract (stx-transfer? fees tx-sender recipient)))
    (var-set protocol-fees u0)
    (var-set pool-balance (- (var-get pool-balance) fees))

    (ok fees)
  )
)

;; read only functions

;; Get pool statistics
(define-read-only (get-pool-stats)
  {
    pool-balance: (var-get pool-balance),
    total-lp-supply: (var-get total-lp-supply),
    oracle-price: (var-get oracle-price),
    protocol-fees: (var-get protocol-fees),
    locked-collateral: (var-get total-locked-collateral),
    available-liquidity: (- (var-get pool-balance) (var-get total-locked-collateral)),
    is-paused: (var-get is-paused)
  }
)

;; Get option details
(define-read-only (get-option (option-id uint))
  (map-get? options { option-id: option-id })
)

;; Get LP deposit for a provider
(define-read-only (get-lp-deposit (provider principal))
  (default-to u0 (get amount (map-get? lp-deposits { provider: provider })))
)

;; Get LP token balance
(define-read-only (get-lp-balance (account principal))
  (ft-get-balance lp-token account)
)

;; Calculate option premium
(define-read-only (get-option-quote (option-type (string-ascii 4)) (strike-price uint) (expiry-blocks uint) (size uint))
  (let
    (
      (current-price (var-get oracle-price))
      (premium (calculate-premium option-type strike-price expiry-blocks size current-price))
      (protocol-fee (/ (* premium protocol-fee-rate) basis-points))
    )
    {
      premium: premium,
      protocol-fee: protocol-fee,
      total-cost: (+ premium protocol-fee),
      collateral-required: (calculate-collateral option-type strike-price size)
    }
  )
)

;; Calculate current value of LP tokens
(define-read-only (get-lp-value (lp-amount uint))
  (let
    (
      (current-pool (var-get pool-balance))
      (current-supply (var-get total-lp-supply))
      (locked (var-get total-locked-collateral))
    )
    (if (is-eq current-supply u0)
        u0
        (/ (* lp-amount (- current-pool locked)) current-supply))
  )
)

;; private functions

;; Calculate premium for an option
(define-private (calculate-premium (option-type (string-ascii 4)) (strike-price uint) (expiry-blocks uint) (size uint) (current-price uint))
  (let
    (
      ;; Time value component (longer expiry = higher premium)
      (time-factor (/ (* expiry-blocks u100) max-expiry-blocks))

      ;; Intrinsic value component
      (intrinsic-value (if (is-eq option-type "call")
                           (if (> current-price strike-price)
                               (- current-price strike-price)
                               u0)
                           (if (> strike-price current-price)
                               (- strike-price current-price)
                               u0)))

      ;; Moneyness factor (OTM options are cheaper)
      (moneyness-factor (if (is-eq option-type "call")
                            (/ (* strike-price u100) current-price)
                            (/ (* current-price u100) strike-price)))

      ;; Base premium calculation
      (base-premium (/ (* size min-premium-rate) basis-points))

      ;; Time premium
      (time-premium (/ (* base-premium time-factor) u100))

      ;; Volatility premium (simplified - uses moneyness as proxy)
      (vol-premium (/ (* base-premium moneyness-factor) u200))
    )
    ;; Total premium with minimum floor
    (+ intrinsic-value (+ base-premium (+ time-premium vol-premium)))
  )
)

;; Calculate collateral required for an option
(define-private (calculate-collateral (option-type (string-ascii 4)) (strike-price uint) (size uint))
  (if (is-eq option-type "call")
      ;; Call: collateral is the potential upside (capped at 2x strike)
      (/ (* size strike-price) u1000000)
      ;; Put: collateral is the strike price (max loss)
      (/ (* size strike-price) u1000000))
)

;; Calculate payout for exercising an option
(define-private (calculate-payout (option-type (string-ascii 4)) (strike-price uint) (size uint) (current-price uint))
  (if (is-eq option-type "call")
      ;; Call payout: max(0, current - strike) * size
      (if (> current-price strike-price)
          (/ (* (- current-price strike-price) size) u1000000)
          u0)
      ;; Put payout: max(0, strike - current) * size
      (if (> strike-price current-price)
          (/ (* (- strike-price current-price) size) u1000000)
          u0))
)

;; Update user's option list
(define-private (update-user-options (user principal) (option-id uint))
  (let
    (
      (current-options (default-to { option-ids: (list) } (map-get? user-options { user: user })))
      (updated-list (unwrap! (as-max-len? (append (get option-ids current-options) option-id) u50) false))
    )
    (map-set user-options
      { user: user }
      { option-ids: updated-list }
    )
    true
  )
)
