(define-constant err-not-authorized (err u101))
(define-constant err-wallet-not-found (err u107))
(define-constant err-schedule-not-found (err u201))
(define-constant err-time-lock-active (err u202))
(define-constant err-already-executed (err u203))
(define-constant err-insufficient-balance (err u204))

(define-map scheduled-withdrawals
  { wallet-id: uint, schedule-id: uint }
  {
    recipient: principal,
    amount: uint,
    unlock-height: uint,
    created-by: principal,
    created-at: uint,
    executed: bool,
    cancelled: bool
  }
)

(define-map wallet-schedule-counts
  { wallet-id: uint }
  { count: uint }
)

(define-data-var schedule-counter uint u1)

(define-public (schedule-withdrawal 
    (wallet-id uint) 
    (recipient principal) 
    (amount uint) 
    (delay-blocks uint))
  (let
    (
      (schedule-id (var-get schedule-counter))
      (unlock-height (+ stacks-block-height delay-blocks))
      (current-count (default-to u0 
        (get count (map-get? wallet-schedule-counts { wallet-id: wallet-id }))))
    )
    (map-set scheduled-withdrawals
      { wallet-id: wallet-id, schedule-id: schedule-id }
      {
        recipient: recipient,
        amount: amount,
        unlock-height: unlock-height,
        created-by: tx-sender,
        created-at: stacks-block-height,
        executed: false,
        cancelled: false
      }
    )
    (map-set wallet-schedule-counts
      { wallet-id: wallet-id }
      { count: (+ current-count u1) }
    )
    (var-set schedule-counter (+ schedule-id u1))
    (ok schedule-id)
  )
)

(define-public (execute-scheduled-withdrawal (wallet-id uint) (schedule-id uint))
  (let
    (
      (schedule (unwrap! 
        (map-get? scheduled-withdrawals { wallet-id: wallet-id, schedule-id: schedule-id }) 
        err-schedule-not-found))
    )
    (asserts! (not (get executed schedule)) err-already-executed)
    (asserts! (not (get cancelled schedule)) err-already-executed)
    (asserts! (>= stacks-block-height (get unlock-height schedule)) err-time-lock-active)
    (map-set scheduled-withdrawals
      { wallet-id: wallet-id, schedule-id: schedule-id }
      (merge schedule { executed: true })
    )
    (ok true)
  )
)

(define-public (cancel-scheduled-withdrawal (wallet-id uint) (schedule-id uint))
  (let
    (
      (schedule (unwrap! 
        (map-get? scheduled-withdrawals { wallet-id: wallet-id, schedule-id: schedule-id }) 
        err-schedule-not-found))
    )
    (asserts! (is-eq tx-sender (get created-by schedule)) err-not-authorized)
    (asserts! (not (get executed schedule)) err-already-executed)
    (map-set scheduled-withdrawals
      { wallet-id: wallet-id, schedule-id: schedule-id }
      (merge schedule { cancelled: true })
    )
    (ok true)
  )
)

(define-read-only (get-schedule (wallet-id uint) (schedule-id uint))
  (ok (map-get? scheduled-withdrawals { wallet-id: wallet-id, schedule-id: schedule-id }))
)

(define-read-only (get-schedule-status (wallet-id uint) (schedule-id uint))
  (match (map-get? scheduled-withdrawals { wallet-id: wallet-id, schedule-id: schedule-id })
    schedule (ok {
      is-executable: (>= stacks-block-height (get unlock-height schedule)),
      blocks-remaining: (if (>= stacks-block-height (get unlock-height schedule)) 
        u0 
        (- (get unlock-height schedule) stacks-block-height)),
      executed: (get executed schedule),
      cancelled: (get cancelled schedule)
    })
    err-schedule-not-found
  )
)
