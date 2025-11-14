;; Tokenized Local Talent Sponsorship Network
;; A decentralized platform for transparent investment in emerging athletes and artists

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-shares-exhausted (err u106))
(define-constant err-inactive-profile (err u107))
(define-constant err-milestone-incomplete (err u108))
(define-constant err-already-claimed (err u109))
(define-constant err-locked-period (err u110))
(define-constant err-invalid-parameters (err u111))
(define-constant err-transfer-failed (err u112))

;; Data Variables
(define-data-var talent-id-nonce uint u0)
(define-data-var milestone-id-nonce uint u0)
(define-data-var total-talents-registered uint u0)
(define-data-var total-shares-issued uint u0)
(define-data-var total-investment-volume uint u0)
(define-data-var platform-fee-percentage uint u2)

;; Data Maps

;; Talent Profile Storage
(define-map talent-profiles
  { talent-id: uint }
  {
    owner: principal,
    category: (string-ascii 20),
    name: (string-utf8 100),
    description: (string-utf8 500),
    funding-goal: uint,
    amount-raised: uint,
    share-price: uint,
    total-shares: uint,
    shares-available: uint,
    active: bool,
    verified: bool,
    registration-block: uint,
    total-milestones: uint,
    completed-milestones: uint
  }
)

;; Principal to Talent ID mapping
(define-map principal-to-talent
  { owner: principal }
  { talent-id: uint }
)

;; Sponsorship Share Balances
(define-map share-balances
  { talent-id: uint, investor: principal }
  {
    shares: uint,
    investment-amount: uint,
    purchase-block: uint,
    last-claim-block: uint,
    total-rewards-claimed: uint
  }
)

;; Investor Portfolio Tracking
(define-map investor-portfolios
  { investor: principal }
  {
    total-investments: uint,
    total-shares-owned: uint,
    total-rewards-earned: uint,
    active-positions: uint
  }
)

;; Milestone Registry
(define-map milestones
  { milestone-id: uint }
  {
    talent-id: uint,
    title: (string-utf8 100),
    description: (string-utf8 300),
    reward-pool: uint,
    completed: bool,
    completion-block: uint,
    distributed: bool,
    distribution-block: uint,
    total-recipients: uint
  }
)

;; Milestone Reward Claims
(define-map milestone-claims
  { milestone-id: uint, investor: principal }
  {
    claimed: bool,
    claim-amount: uint,
    claim-block: uint
  }
)

;; Talent Revenue Pool
(define-map talent-revenue-pools
  { talent-id: uint }
  {
    total-revenue: uint,
    distributed-revenue: uint,
    pending-distribution: uint,
    last-distribution-block: uint
  }
)

;; Share Transfer Locks
(define-map share-locks
  { talent-id: uint, investor: principal }
  {
    locked: bool,
    unlock-block: uint,
    lock-duration: uint
  }
)

;; Public Functions

;; Register new talent profile
(define-public (register-talent 
    (category (string-ascii 20))
    (name (string-utf8 100))
    (description (string-utf8 500))
    (funding-goal uint)
    (share-price uint)
    (total-shares uint))
  (let
    (
      (new-talent-id (+ (var-get talent-id-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (> funding-goal u0) err-invalid-parameters)
    (asserts! (> share-price u0) err-invalid-parameters)
    (asserts! (> total-shares u0) err-invalid-parameters)
    (asserts! (is-none (map-get? principal-to-talent { owner: caller })) err-already-exists)
    
    (map-set talent-profiles
      { talent-id: new-talent-id }
      {
        owner: caller,
        category: category,
        name: name,
        description: description,
        funding-goal: funding-goal,
        amount-raised: u0,
        share-price: share-price,
        total-shares: total-shares,
        shares-available: total-shares,
        active: true,
        verified: false,
        registration-block: burn-block-height,
        total-milestones: u0,
        completed-milestones: u0
      }
    )
    
    (map-set principal-to-talent
      { owner: caller }
      { talent-id: new-talent-id }
    )
    
    (map-set talent-revenue-pools
      { talent-id: new-talent-id }
      {
        total-revenue: u0,
        distributed-revenue: u0,
        pending-distribution: u0,
        last-distribution-block: burn-block-height
      }
    )
    
    (var-set talent-id-nonce new-talent-id)
    (var-set total-talents-registered (+ (var-get total-talents-registered) u1))
    
    (ok new-talent-id)
  )
)

;; Purchase sponsorship shares
(define-public (purchase-shares (talent-id uint) (share-quantity uint))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (investor tx-sender)
      (purchase-amount (* share-quantity (get share-price talent)))
      (current-balance (default-to 
        { shares: u0, investment-amount: u0, purchase-block: burn-block-height, last-claim-block: burn-block-height, total-rewards-claimed: u0 }
        (map-get? share-balances { talent-id: talent-id, investor: investor })
      ))
      (investor-portfolio (default-to
        { total-investments: u0, total-shares-owned: u0, total-rewards-earned: u0, active-positions: u0 }
        (map-get? investor-portfolios { investor: investor })
      ))
    )
    (asserts! (get active talent) err-inactive-profile)
    (asserts! (> share-quantity u0) err-invalid-amount)
    (asserts! (>= (get shares-available talent) share-quantity) err-shares-exhausted)
    (asserts! (>= (stx-get-balance investor) purchase-amount) err-insufficient-funds)
    
    (try! (stx-transfer? purchase-amount investor (get owner talent)))
    
    (map-set share-balances
      { talent-id: talent-id, investor: investor }
      {
        shares: (+ (get shares current-balance) share-quantity),
        investment-amount: (+ (get investment-amount current-balance) purchase-amount),
        purchase-block: burn-block-height,
        last-claim-block: (get last-claim-block current-balance),
        total-rewards-claimed: (get total-rewards-claimed current-balance)
      }
    )
    
    (map-set talent-profiles
      { talent-id: talent-id }
      (merge talent {
        shares-available: (- (get shares-available talent) share-quantity),
        amount-raised: (+ (get amount-raised talent) purchase-amount)
      })
    )
    
    (map-set investor-portfolios
      { investor: investor }
      {
        total-investments: (+ (get total-investments investor-portfolio) purchase-amount),
        total-shares-owned: (+ (get total-shares-owned investor-portfolio) share-quantity),
        total-rewards-earned: (get total-rewards-earned investor-portfolio),
        active-positions: (if (is-eq (get shares current-balance) u0)
          (+ (get active-positions investor-portfolio) u1)
          (get active-positions investor-portfolio)
        )
      }
    )
    
    (var-set total-shares-issued (+ (var-get total-shares-issued) share-quantity))
    (var-set total-investment-volume (+ (var-get total-investment-volume) purchase-amount))
    
    (ok true)
  )
)

;; Create milestone for talent
(define-public (create-milestone
    (talent-id uint)
    (title (string-utf8 100))
    (description (string-utf8 300))
    (reward-pool uint))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (caller tx-sender)
      (new-milestone-id (+ (var-get milestone-id-nonce) u1))
    )
    (asserts! (is-eq caller (get owner talent)) err-unauthorized)
    (asserts! (> reward-pool u0) err-invalid-amount)
    (asserts! (>= (stx-get-balance caller) reward-pool) err-insufficient-funds)
    
    (try! (stx-transfer? reward-pool caller (as-contract tx-sender)))
    
    (map-set milestones
      { milestone-id: new-milestone-id }
      {
        talent-id: talent-id,
        title: title,
        description: description,
        reward-pool: reward-pool,
        completed: false,
        completion-block: u0,
        distributed: false,
        distribution-block: u0,
        total-recipients: u0
      }
    )
    
    (map-set talent-profiles
      { talent-id: talent-id }
      (merge talent {
        total-milestones: (+ (get total-milestones talent) u1)
      })
    )
    
    (var-set milestone-id-nonce new-milestone-id)
    
    (ok new-milestone-id)
  )
)

;; Complete milestone and trigger reward distribution
(define-public (complete-milestone (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (talent (unwrap! (map-get? talent-profiles { talent-id: (get talent-id milestone) }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner talent)) err-unauthorized)
    (asserts! (not (get completed milestone)) err-already-claimed)
    
    (map-set milestones
      { milestone-id: milestone-id }
      (merge milestone {
        completed: true,
        completion-block: burn-block-height
      })
    )
    
    (map-set talent-profiles
      { talent-id: (get talent-id milestone) }
      (merge talent {
        completed-milestones: (+ (get completed-milestones talent) u1)
      })
    )
    
    (ok true)
  )
)

;; Claim milestone rewards
(define-public (claim-milestone-reward (milestone-id uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones { milestone-id: milestone-id }) err-not-found))
      (talent (unwrap! (map-get? talent-profiles { talent-id: (get talent-id milestone) }) err-not-found))
      (investor tx-sender)
      (investor-shares (unwrap! (map-get? share-balances { talent-id: (get talent-id milestone), investor: investor }) err-not-found))
      (already-claimed (default-to
        { claimed: false, claim-amount: u0, claim-block: u0 }
        (map-get? milestone-claims { milestone-id: milestone-id, investor: investor })
      ))
      (share-percentage (/ (* (get shares investor-shares) u10000) (get total-shares talent)))
      (reward-amount (/ (* (get reward-pool milestone) share-percentage) u10000))
    )
    (asserts! (get completed milestone) err-milestone-incomplete)
    (asserts! (not (get claimed already-claimed)) err-already-claimed)
    (asserts! (> (get shares investor-shares) u0) err-not-found)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender investor)))
    
    (map-set milestone-claims
      { milestone-id: milestone-id, investor: investor }
      {
        claimed: true,
        claim-amount: reward-amount,
        claim-block: burn-block-height
      }
    )
    
    (let
      (
        (updated-investor-shares (merge investor-shares {
          total-rewards-claimed: (+ (get total-rewards-claimed investor-shares) reward-amount),
          last-claim-block: burn-block-height
        }))
        (investor-portfolio (default-to
          { total-investments: u0, total-shares-owned: u0, total-rewards-earned: u0, active-positions: u0 }
          (map-get? investor-portfolios { investor: investor })
        ))
      )
      (map-set share-balances
        { talent-id: (get talent-id milestone), investor: investor }
        updated-investor-shares
      )
      
      (map-set investor-portfolios
        { investor: investor }
        (merge investor-portfolio {
          total-rewards-earned: (+ (get total-rewards-earned investor-portfolio) reward-amount)
        })
      )
    )
    
    (ok reward-amount)
  )
)

;; Transfer shares between investors
(define-public (transfer-shares (talent-id uint) (recipient principal) (share-quantity uint))
  (let
    (
      (sender tx-sender)
      (sender-balance (unwrap! (map-get? share-balances { talent-id: talent-id, investor: sender }) err-not-found))
      (recipient-balance (default-to
        { shares: u0, investment-amount: u0, purchase-block: burn-block-height, last-claim-block: burn-block-height, total-rewards-claimed: u0 }
        (map-get? share-balances { talent-id: talent-id, investor: recipient })
      ))
      (lock-status (default-to
        { locked: false, unlock-block: u0, lock-duration: u0 }
        (map-get? share-locks { talent-id: talent-id, investor: sender })
      ))
    )
    (asserts! (> share-quantity u0) err-invalid-amount)
    (asserts! (>= (get shares sender-balance) share-quantity) err-insufficient-funds)
    (asserts! (not (and (get locked lock-status) (< burn-block-height (get unlock-block lock-status)))) err-locked-period)
    
    (map-set share-balances
      { talent-id: talent-id, investor: sender }
      (merge sender-balance {
        shares: (- (get shares sender-balance) share-quantity)
      })
    )
    
    (map-set share-balances
      { talent-id: talent-id, investor: recipient }
      (merge recipient-balance {
        shares: (+ (get shares recipient-balance) share-quantity)
      })
    )
    
    (ok true)
  )
)

;; Update talent profile status
(define-public (update-talent-status (talent-id uint) (active-status bool))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get owner talent)) err-unauthorized)
    
    (map-set talent-profiles
      { talent-id: talent-id }
      (merge talent { active: active-status })
    )
    
    (ok true)
  )
)

;; Deposit revenue to talent pool
(define-public (deposit-revenue (talent-id uint) (amount uint))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (caller tx-sender)
      (revenue-pool (unwrap! (map-get? talent-revenue-pools { talent-id: talent-id }) err-not-found))
    )
    (asserts! (is-eq caller (get owner talent)) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= (stx-get-balance caller) amount) err-insufficient-funds)
    
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    
    (map-set talent-revenue-pools
      { talent-id: talent-id }
      {
        total-revenue: (+ (get total-revenue revenue-pool) amount),
        distributed-revenue: (get distributed-revenue revenue-pool),
        pending-distribution: (+ (get pending-distribution revenue-pool) amount),
        last-distribution-block: (get last-distribution-block revenue-pool)
      }
    )
    
    (ok true)
  )
)

;; Distribute revenue to shareholders
(define-public (claim-revenue-share (talent-id uint))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (investor tx-sender)
      (investor-shares (unwrap! (map-get? share-balances { talent-id: talent-id, investor: investor }) err-not-found))
      (revenue-pool (unwrap! (map-get? talent-revenue-pools { talent-id: talent-id }) err-not-found))
      (share-percentage (/ (* (get shares investor-shares) u10000) (get total-shares talent)))
      (revenue-share (/ (* (get pending-distribution revenue-pool) share-percentage) u10000))
    )
    (asserts! (> (get shares investor-shares) u0) err-not-found)
    (asserts! (> revenue-share u0) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? revenue-share tx-sender investor)))
    
    (map-set talent-revenue-pools
      { talent-id: talent-id }
      (merge revenue-pool {
        distributed-revenue: (+ (get distributed-revenue revenue-pool) revenue-share),
        pending-distribution: (- (get pending-distribution revenue-pool) revenue-share),
        last-distribution-block: burn-block-height
      })
    )
    
    (map-set share-balances
      { talent-id: talent-id, investor: investor }
      (merge investor-shares {
        total-rewards-claimed: (+ (get total-rewards-claimed investor-shares) revenue-share),
        last-claim-block: burn-block-height
      })
    )
    
    (ok revenue-share)
  )
)

;; Read-Only Functions

;; Get talent profile details
(define-read-only (get-talent-profile (talent-id uint))
  (ok (map-get? talent-profiles { talent-id: talent-id }))
)

;; Get investor share balance
(define-read-only (get-share-balance (talent-id uint) (investor principal))
  (ok (map-get? share-balances { talent-id: talent-id, investor: investor }))
)

;; Get investor portfolio summary
(define-read-only (get-investor-portfolio (investor principal))
  (ok (map-get? investor-portfolios { investor: investor }))
)

;; Get milestone details
(define-read-only (get-milestone (milestone-id uint))
  (ok (map-get? milestones { milestone-id: milestone-id }))
)

;; Get talent revenue pool
(define-read-only (get-revenue-pool (talent-id uint))
  (ok (map-get? talent-revenue-pools { talent-id: talent-id }))
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-talents: (var-get total-talents-registered),
    total-shares: (var-get total-shares-issued),
    total-volume: (var-get total-investment-volume)
  })
)

;; Get talent ID from principal
(define-read-only (get-talent-id-by-principal (owner principal))
  (ok (map-get? principal-to-talent { owner: owner }))
)

;; Calculate pending rewards for investor
(define-read-only (calculate-pending-rewards (talent-id uint) (investor principal))
  (let
    (
      (talent (unwrap! (map-get? talent-profiles { talent-id: talent-id }) err-not-found))
      (investor-shares (unwrap! (map-get? share-balances { talent-id: talent-id, investor: investor }) err-not-found))
      (revenue-pool (unwrap! (map-get? talent-revenue-pools { talent-id: talent-id }) err-not-found))
      (share-percentage (/ (* (get shares investor-shares) u10000) (get total-shares talent)))
      (pending-amount (/ (* (get pending-distribution revenue-pool) share-percentage) u10000))
    )
    (ok pending-amount)
  )
)

;; Get milestone claim status
(define-read-only (get-milestone-claim-status (milestone-id uint) (investor principal))
  (ok (map-get? milestone-claims { milestone-id: milestone-id, investor: investor }))
)

;; Check if shares are locked
(define-read-only (get-share-lock-status (talent-id uint) (investor principal))
  (ok (map-get? share-locks { talent-id: talent-id, investor: investor }))
)

;; title: talent-sponsorship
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

