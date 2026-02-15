;; Halving Finance - Bitcoin-backed Lending Platform
;; A decentralized lending protocol on Stacks enabling BTC-collateralized loans

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-collateral (err u101))
(define-constant err-loan-not-found (err u102))
(define-constant err-already-has-loan (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-loan-not-active (err u105))
(define-constant err-undercollateralized (err u106))
(define-constant err-not-liquidatable (err u107))

;; Loan-to-Value ratio (150% = need $150 collateral for $100 loan)
(define-constant collateral-ratio u150)
;; Liquidation threshold (130% - loan gets liquidated below this)
(define-constant liquidation-threshold u130)
;; Annual interest rate in basis points (500 = 5%)
(define-constant interest-rate-bps u500)

;; Data Variables
(define-data-var total-loans uint u0)
(define-data-var total-collateral uint u0)
(define-data-var total-borrowed uint u0)
(define-data-var protocol-treasury uint u0)

;; Data Maps
(define-map loans
  principal
  {
    collateral-amount: uint,
    borrowed-amount: uint,
    interest-accrued: uint,
    created-at: uint,
    last-interaction: uint,
    is-active: bool
  }
)

(define-map user-stats
  principal
  {
    total-loans-taken: uint,
    total-repaid: uint,
    liquidation-count: uint
  }
)

;; Read-only functions

(define-read-only (get-loan (user principal))
  (map-get? loans user)
)

(define-read-only (get-user-stats (user principal))
  (default-to 
    { total-loans-taken: u0, total-repaid: u0, liquidation-count: u0 }
    (map-get? user-stats user)
  )
)

(define-read-only (get-protocol-stats)
  {
    total-loans: (var-get total-loans),
    total-collateral: (var-get total-collateral),
    total-borrowed: (var-get total-borrowed),
    protocol-treasury: (var-get protocol-treasury)
  }
)

(define-read-only (calculate-max-borrow (collateral-amount uint))
  ;; Max borrow = (collateral * 100) / collateral-ratio
  (/ (* collateral-amount u100) collateral-ratio)
)

(define-read-only (calculate-interest (principal-amount uint) (blocks-elapsed uint))
  ;; Simple interest calculation: (principal * rate * blocks) / (blocks-per-year * 10000)
  ;; Assuming ~4380 blocks per month (10 min blocks) = ~52,560 blocks/year
  (/ (* (* principal-amount interest-rate-bps) blocks-elapsed) (* u52560 u10000))
)

(define-read-only (get-loan-health (user principal))
  (let (
    (loan (unwrap! (map-get? loans user) (err err-loan-not-found)))
    (current-block block-height)
    (blocks-elapsed (- current-block (get last-interaction loan)))
    (interest (calculate-interest (get borrowed-amount loan) blocks-elapsed))
    (total-debt (+ (get borrowed-amount loan) interest))
    (collateral (get collateral-amount loan))
  )
    (if (is-eq total-debt u0)
      (ok u0)
      ;; Health ratio = (collateral * 100) / total-debt
      (ok (/ (* collateral u100) total-debt))
    )
  )
)

(define-read-only (is-liquidatable (user principal))
  (let (
    (health-ratio (unwrap! (get-loan-health user) (err err-loan-not-found)))
  )
    (ok (< health-ratio liquidation-threshold))
  )
)

;; Public functions

(define-public (deposit-collateral-and-borrow (collateral-amount uint) (borrow-amount uint))
  (let (
    (sender tx-sender)
    (max-borrow (calculate-max-borrow collateral-amount))
  )
    ;; Validation
    (asserts! (is-none (map-get? loans sender)) err-already-has-loan)
    (asserts! (<= borrow-amount max-borrow) err-insufficient-collateral)
    
    ;; Transfer collateral from user to contract
    (try! (stx-transfer? collateral-amount sender (as-contract tx-sender)))
    
    ;; Create loan record
    (map-set loans sender {
      collateral-amount: collateral-amount,
      borrowed-amount: borrow-amount,
      interest-accrued: u0,
      created-at: block-height,
      last-interaction: block-height,
      is-active: true
    })
    
    ;; Update user stats
    (let (
      (user-stat (get-user-stats sender))
    )
      (map-set user-stats sender {
        total-loans-taken: (+ (get total-loans-taken user-stat) u1),
        total-repaid: (get total-repaid user-stat),
        liquidation-count: (get liquidation-count user-stat)
      })
    )
    
    ;; Update protocol stats
    (var-set total-loans (+ (var-get total-loans) u1))
    (var-set total-collateral (+ (var-get total-collateral) collateral-amount))
    (var-set total-borrowed (+ (var-get total-borrowed) borrow-amount))
    
    ;; Transfer borrowed amount to user
    (try! (as-contract (stx-transfer? borrow-amount tx-sender sender)))
    
    (ok true)
  )
)

(define-public (repay-loan (repay-amount uint))
  (let (
    (sender tx-sender)
    (loan (unwrap! (map-get? loans sender) err-loan-not-found))
    (current-block block-height)
    (blocks-elapsed (- current-block (get last-interaction loan)))
    (interest (calculate-interest (get borrowed-amount loan) blocks-elapsed))
    (total-debt (+ (get borrowed-amount loan) interest))
  )
    ;; Validation
    (asserts! (get is-active loan) err-loan-not-active)
    
    ;; Transfer repayment from user to contract
    (try! (stx-transfer? repay-amount sender (as-contract tx-sender)))
    
    ;; Check if full repayment
    (if (>= repay-amount total-debt)
      (begin
        ;; Full repayment - return collateral
        (try! (as-contract (stx-transfer? (get collateral-amount loan) tx-sender sender)))
        
        ;; Calculate protocol fee (5% of interest)
        (let (
          (protocol-fee (/ interest u20))
        )
          (var-set protocol-treasury (+ (var-get protocol-treasury) protocol-fee))
        )
        
        ;; Update loan to inactive
        (map-set loans sender (merge loan { 
          is-active: false,
          borrowed-amount: u0,
          interest-accrued: u0,
          last-interaction: current-block
        }))
        
        ;; Update stats
        (let (
          (user-stat (get-user-stats sender))
        )
          (map-set user-stats sender (merge user-stat {
            total-repaid: (+ (get total-repaid user-stat) u1)
          }))
        )
        
        (var-set total-borrowed (- (var-get total-borrowed) (get borrowed-amount loan)))
        (var-set total-collateral (- (var-get total-collateral) (get collateral-amount loan)))
        
        (ok { fully-repaid: true, remaining-debt: u0 })
      )
      (begin
        ;; Partial repayment
        (let (
          (new-debt (- total-debt repay-amount))
        )
          (map-set loans sender (merge loan {
            borrowed-amount: new-debt,
            interest-accrued: u0,
            last-interaction: current-block
          }))
          
          (ok { fully-repaid: false, remaining-debt: new-debt })
        )
      )
    )
  )
)

(define-public (liquidate-loan (user principal))
  (let (
    (loan (unwrap! (map-get? loans user) err-loan-not-found))
    (liquidator tx-sender)
    (current-block block-height)
    (blocks-elapsed (- current-block (get last-interaction loan)))
    (interest (calculate-interest (get borrowed-amount loan) blocks-elapsed))
    (total-debt (+ (get borrowed-amount loan) interest))
    (health-ratio (unwrap! (get-loan-health user) err-loan-not-found))
  )
    ;; Validation
    (asserts! (get is-active loan) err-loan-not-active)
    (asserts! (< health-ratio liquidation-threshold) err-not-liquidatable)
    
    ;; Liquidator pays the debt
    (try! (stx-transfer? total-debt liquidator (as-contract tx-sender)))
    
    ;; Liquidator receives collateral (at a discount - gets full collateral for paying debt)
    (try! (as-contract (stx-transfer? (get collateral-amount loan) tx-sender liquidator)))
    
    ;; Update loan status
    (map-set loans user (merge loan {
      is-active: false,
      borrowed-amount: u0,
      interest-accrued: u0,
      last-interaction: current-block
    }))
    
    ;; Update user stats
    (let (
      (user-stat (get-user-stats user))
    )
      (map-set user-stats user (merge user-stat {
        liquidation-count: (+ (get liquidation-count user-stat) u1)
      }))
    )
    
    ;; Update protocol stats
    (var-set total-borrowed (- (var-get total-borrowed) (get borrowed-amount loan)))
    (var-set total-collateral (- (var-get total-collateral) (get collateral-amount loan)))
    
    (ok true)
  )
)

(define-public (add-collateral (additional-amount uint))
  (let (
    (sender tx-sender)
    (loan (unwrap! (map-get? loans sender) err-loan-not-found))
  )
    ;; Validation
    (asserts! (get is-active loan) err-loan-not-active)
    
    ;; Transfer additional collateral
    (try! (stx-transfer? additional-amount sender (as-contract tx-sender)))
    
    ;; Update loan
    (map-set loans sender (merge loan {
      collateral-amount: (+ (get collateral-amount loan) additional-amount),
      last-interaction: block-height
    }))
    
    ;; Update protocol stats
    (var-set total-collateral (+ (var-get total-collateral) additional-amount))
    
    (ok true)
  )
)

;; Admin functions
(define-public (withdraw-treasury (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get protocol-treasury)) err-insufficient-balance)
    
    (var-set protocol-treasury (- (var-get protocol-treasury) amount))
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    
    (ok true)
  )
)