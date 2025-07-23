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