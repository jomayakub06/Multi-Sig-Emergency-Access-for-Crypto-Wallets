(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-guardian (err u102))
(define-constant err-recovery-not-active (err u103))
(define-constant err-delay-not-met (err u104))
(define-constant err-already-recovered (err u105))
(define-constant err-insufficient-confirmations (err u106))
(define-constant err-wallet-not-found (err u107))
(define-constant err-guardian-already-exists (err u108))
(define-constant err-insufficient-balance (err u109))

(define-constant err-no-backup-guardians (err u110))
(define-constant err-rotation-cooldown (err u111))
(define-constant err-guardian-limit-reached (err u112))

(define-map wallets
  { wallet-id: uint }
  {
    owner: principal,
    balance: uint,
    required-confirmations: uint,
    recovery-delay: uint,
    is-locked: bool,
    recovery-initiated-at: (optional uint),
    recovery-by: (optional principal)
  }
)

(define-map guardians
  { wallet-id: uint, guardian: principal }
  { active: bool, added-at: uint }
)

(define-map recovery-confirmations
  { wallet-id: uint, guardian: principal }
  { confirmed: bool, confirmed-at: uint }
)

(define-map wallet-owners
  { owner: principal }
  { wallet-count: uint }
)

(define-data-var next-wallet-id uint u1)

(define-public (create-wallet (required-confirmations uint) (recovery-delay uint))
  (let
    (
      (wallet-id (var-get next-wallet-id))
      (current-count (default-to u0 (get wallet-count (map-get? wallet-owners { owner: tx-sender }))))
    )
    (map-set wallets
      { wallet-id: wallet-id }
      {
        owner: tx-sender,
        balance: u0,
        required-confirmations: required-confirmations,
        recovery-delay: recovery-delay,
        is-locked: false,
        recovery-initiated-at: none,
        recovery-by: none
      }
    )
    (map-set wallet-owners
      { owner: tx-sender }
      { wallet-count: (+ current-count u1) }
    )
    (var-set next-wallet-id (+ wallet-id u1))
    (ok wallet-id)
  )
)

(define-public (add-guardian (wallet-id uint) (guardian principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (asserts! (is-none (map-get? guardians { wallet-id: wallet-id, guardian: guardian })) err-guardian-already-exists)
    (map-set guardians
      { wallet-id: wallet-id, guardian: guardian }
      { active: true, added-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (remove-guardian (wallet-id uint) (guardian principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (map-delete guardians { wallet-id: wallet-id, guardian: guardian })
    (ok true)
  )
)

(define-public (deposit (wallet-id uint) (amount uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (asserts! (not (get is-locked wallet)) err-recovery-not-active)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set wallets
      { wallet-id: wallet-id }
      (merge wallet { balance: (+ (get balance wallet) amount) })
    )
    (ok true)
  )
)

(define-public (withdraw (wallet-id uint) (amount uint) (recipient principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (asserts! (not (get is-locked wallet)) err-recovery-not-active)
    (asserts! (>= (get balance wallet) amount) err-insufficient-balance)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (map-set wallets
      { wallet-id: wallet-id }
      (merge wallet { balance: (- (get balance wallet) amount) })
    )
    (ok true)
  )
)

(define-public (initiate-recovery (wallet-id uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (guardian-info (unwrap! (map-get? guardians { wallet-id: wallet-id, guardian: tx-sender }) err-invalid-guardian))
    )
    (asserts! (get active guardian-info) err-invalid-guardian)
    (asserts! (not (get is-locked wallet)) err-already-recovered)
    (map-set wallets
      { wallet-id: wallet-id }
      (merge wallet {
        is-locked: true,
        recovery-initiated-at: (some stacks-block-height),
        recovery-by: (some tx-sender)
      })
    )
    (ok true)
  )
)

(define-public (confirm-recovery (wallet-id uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (guardian-info (unwrap! (map-get? guardians { wallet-id: wallet-id, guardian: tx-sender }) err-invalid-guardian))
    )
    (asserts! (get active guardian-info) err-invalid-guardian)
    (asserts! (get is-locked wallet) err-recovery-not-active)
    (map-set recovery-confirmations
      { wallet-id: wallet-id, guardian: tx-sender }
      { confirmed: true, confirmed-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (execute-recovery (wallet-id uint) (new-owner principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (recovery-start (unwrap! (get recovery-initiated-at wallet) err-recovery-not-active))
      (confirmations (get-confirmation-count wallet-id))
    )
    (asserts! (get is-locked wallet) err-recovery-not-active)
    (asserts! (>= (- stacks-block-height recovery-start) (get recovery-delay wallet)) err-delay-not-met)
    (asserts! (>= confirmations (get required-confirmations wallet)) err-insufficient-confirmations)
    
    (map-set wallets
      { wallet-id: wallet-id }
      (merge wallet {
        owner: new-owner,
        is-locked: false,
        recovery-initiated-at: none,
        recovery-by: none
      })
    )
    (ok true)
  )
)

(define-private (get-confirmation-count (wallet-id uint))
  u0
)

(define-private (is-guardian-confirmed (wallet-id uint) (guardian principal))
  (match (map-get? recovery-confirmations { wallet-id: wallet-id, guardian: guardian })
    confirmation (if (get confirmed confirmation) u1 u0)
    u0
  )
)

(define-private (clear-confirmations (wallet-id uint))
  (ok true)
)

(define-read-only (get-wallet-info (wallet-id uint))
  (map-get? wallets { wallet-id: wallet-id })
)

(define-read-only (is-guardian (wallet-id uint) (guardian principal))
  (match (map-get? guardians { wallet-id: wallet-id, guardian: guardian })
    guardian-info (get active guardian-info)
    false
  )
)

(define-read-only (get-recovery-status (wallet-id uint))
  (match (map-get? wallets { wallet-id: wallet-id })
    wallet (some {
      is-locked: (get is-locked wallet),
      initiated-at: (get recovery-initiated-at wallet),
      initiated-by: (get recovery-by wallet),
      delay-blocks: (get recovery-delay wallet)
    })
    none
  )
)

(define-map guardian-activity
  { wallet-id: uint, guardian: principal }
  {
    last-active: uint,
    total-confirmations: uint,
    avg-response-time: uint,
    reliability-score: uint
  }
)

(define-map recovery-metrics
  { wallet-id: uint }
  {
    total-recoveries: uint,
    fastest-recovery: uint,
    slowest-recovery: uint,
    guardian-participation-rate: uint
  }
)

(define-public (ping-guardian (wallet-id uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (guardian-info (unwrap! (map-get? guardians { wallet-id: wallet-id, guardian: tx-sender }) err-invalid-guardian))
      (current-activity (default-to 
        { last-active: u0, total-confirmations: u0, avg-response-time: u0, reliability-score: u0 }
        (map-get? guardian-activity { wallet-id: wallet-id, guardian: tx-sender })))
    )
    (asserts! (get active guardian-info) err-invalid-guardian)
    (map-set guardian-activity
      { wallet-id: wallet-id, guardian: tx-sender }
      (merge current-activity { last-active: stacks-block-height })
    )
    (ok true)
  )
)

(define-private (update-guardian-activity (wallet-id uint) (guardian principal))
  (let
    (
      (current-activity (default-to 
        { last-active: u0, total-confirmations: u0, avg-response-time: u0, reliability-score: u0 }
        (map-get? guardian-activity { wallet-id: wallet-id, guardian: guardian })))
      (new-confirmations (+ (get total-confirmations current-activity) u1))
      (reliability (calculate-reliability-score wallet-id guardian))
    )
    (map-set guardian-activity
      { wallet-id: wallet-id, guardian: guardian }
      {
        last-active: stacks-block-height,
        total-confirmations: new-confirmations,
        avg-response-time: (get avg-response-time current-activity),
        reliability-score: reliability
      }
    )
  )
)

(define-private (calculate-reliability-score (wallet-id uint) (guardian principal))
  (let
    (
      (activity (default-to 
        { last-active: u0, total-confirmations: u0, avg-response-time: u0, reliability-score: u0 }
        (map-get? guardian-activity { wallet-id: wallet-id, guardian: guardian })))
      (blocks-since-active (- stacks-block-height (get last-active activity)))
      (base-score u100)
    )
    (if (> blocks-since-active u1008)
      (/ base-score u2)
      base-score
    )
  )
)

(define-read-only (get-guardian-activity (wallet-id uint) (guardian principal))
  (map-get? guardian-activity { wallet-id: wallet-id, guardian: guardian })
)

(define-read-only (get-inactive-guardians (wallet-id uint))
  (let
    (
      (threshold u1008)
    )
    (ok threshold)
  )
)

(define-read-only (get-wallet-guardian-health (wallet-id uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (metrics (default-to 
        { total-recoveries: u0, fastest-recovery: u0, slowest-recovery: u0, guardian-participation-rate: u0 }
        (map-get? recovery-metrics { wallet-id: wallet-id })))
    )
    (ok {
      total-guardians: u0,
      active-guardians: u0,
      avg-reliability: u0,
      last-activity-check: stacks-block-height
    })
  )
)


(define-map backup-guardians
  { wallet-id: uint, backup-guardian: principal }
  { added-at: uint, promotion-score: uint }
)

(define-map rotation-settings
  { wallet-id: uint }
  {
    max-guardians: uint,
    inactivity-threshold: uint,
    rotation-cooldown: uint,
    last-rotation: uint,
    auto-rotation-enabled: bool
  }
)

(define-public (add-backup-guardian (wallet-id uint) (backup-guardian principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (map-set backup-guardians
      { wallet-id: wallet-id, backup-guardian: backup-guardian }
      { added-at: stacks-block-height, promotion-score: u50 }
    )
    (ok true)
  )
)

(define-public (enable-auto-rotation (wallet-id uint) (max-guardians uint) (inactivity-threshold uint))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (map-set rotation-settings
      { wallet-id: wallet-id }
      {
        max-guardians: max-guardians,
        inactivity-threshold: inactivity-threshold,
        rotation-cooldown: u144,
        last-rotation: u0,
        auto-rotation-enabled: true
      }
    )
    (ok true)
  )
)

(define-public (rotate-guardian (wallet-id uint) (inactive-guardian principal) (backup-guardian principal))
  (let
    (
      (wallet (unwrap! (map-get? wallets { wallet-id: wallet-id }) err-wallet-not-found))
      (settings (unwrap! (map-get? rotation-settings { wallet-id: wallet-id }) err-wallet-not-found))
      (backup-info (unwrap! (map-get? backup-guardians { wallet-id: wallet-id, backup-guardian: backup-guardian }) err-no-backup-guardians))

    )
    (asserts! (is-eq tx-sender (get owner wallet)) err-not-authorized)
    (asserts! (get auto-rotation-enabled settings) err-not-authorized)
    (asserts! (> (- stacks-block-height (get last-rotation settings)) (get rotation-cooldown settings)) err-rotation-cooldown)
    (asserts! (is-guardian-inactive wallet-id inactive-guardian (get inactivity-threshold settings)) err-not-authorized)
    
    (map-delete guardians { wallet-id: wallet-id, guardian: inactive-guardian })
    (map-set guardians
      { wallet-id: wallet-id, guardian: backup-guardian }
      { active: true, added-at: stacks-block-height }
    )
    (map-delete backup-guardians { wallet-id: wallet-id, backup-guardian: backup-guardian })
    (map-set rotation-settings
      { wallet-id: wallet-id }
      (merge settings { last-rotation: stacks-block-height })
    )
    (ok true)
  )
)

(define-private (is-guardian-inactive (wallet-id uint) (guardian principal) (threshold uint))
  (match (map-get? guardian-activity { wallet-id: wallet-id, guardian: guardian })
    activity (> (- stacks-block-height (get last-active activity)) threshold)
    true
  )
)

(define-read-only (get-backup-guardians (wallet-id uint))
  (ok true)
)

(define-read-only (get-rotation-eligibility (wallet-id uint))
  (match (map-get? rotation-settings { wallet-id: wallet-id })
    settings (ok {
      enabled: (get auto-rotation-enabled settings),
      cooldown-remaining: (- (get rotation-cooldown settings) (- stacks-block-height (get last-rotation settings))),
      threshold: (get inactivity-threshold settings)
    })
    err-wallet-not-found
  )
)