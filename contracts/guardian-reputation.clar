(define-constant err-wallet-not-found (err u107))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-guardian (err u102))
(define-constant err-no-data (err u200))

(define-map trust-scores
  { wallet-id: uint, guardian: principal }
  {
    total-recoveries-participated: uint,
    total-recoveries-missed: uint,
    avg-response-blocks: uint,
    total-pings: uint,
    last-active-block: uint,
    trust-score: uint
  }
)

(define-map global-rankings
  { guardian: principal }
  {
    total-wallets-guarding: uint,
    overall-trust-score: uint,
    total-successful-recoveries: uint
  }
)

(define-public (record-guardian-participation 
    (wallet-id uint) 
    (guardian principal) 
    (response-blocks uint) 
    (participated bool))
  (let
    (
      (current-data (default-to 
        {
          total-recoveries-participated: u0,
          total-recoveries-missed: u0,
          avg-response-blocks: u0,
          total-pings: u0,
          last-active-block: u0,
          trust-score: u100
        }
        (map-get? trust-scores { wallet-id: wallet-id, guardian: guardian })))
      (new-participated (if participated 
        (+ (get total-recoveries-participated current-data) u1)
        (get total-recoveries-participated current-data)))
      (new-missed (if participated 
        (get total-recoveries-missed current-data)
        (+ (get total-recoveries-missed current-data) u1)))
      (total-events (+ new-participated new-missed))
      (new-trust-score (calculate-trust-score new-participated total-events response-blocks))
    )
    (map-set trust-scores
      { wallet-id: wallet-id, guardian: guardian }
      {
        total-recoveries-participated: new-participated,
        total-recoveries-missed: new-missed,
        avg-response-blocks: response-blocks,
        total-pings: (get total-pings current-data),
        last-active-block: stacks-block-height,
        trust-score: new-trust-score
      }
    )
    (update-global-ranking guardian new-trust-score participated)
    (ok new-trust-score)
  )
)

(define-private (calculate-trust-score 
    (participated uint) 
    (total uint) 
    (response-blocks uint))
  (if (is-eq total u0)
    u100
    (let
      (
        (participation-rate (/ (* participated u100) total))
        (speed-score (if (< response-blocks u144) u100 u50))
      )
      (/ (+ participation-rate speed-score) u2)
    )
  )
)

(define-private (update-global-ranking (guardian principal) (new-score uint) (participated bool))
  (let
    (
      (current-global (default-to 
        { total-wallets-guarding: u0, overall-trust-score: u0, total-successful-recoveries: u0 }
        (map-get? global-rankings { guardian: guardian })))
    )
    (map-set global-rankings
      { guardian: guardian }
      {
        total-wallets-guarding: (get total-wallets-guarding current-global),
        overall-trust-score: new-score,
        total-successful-recoveries: (if participated 
          (+ (get total-successful-recoveries current-global) u1)
          (get total-successful-recoveries current-global))
      }
    )
    true
  )
)

(define-read-only (get-guardian-trust-score (wallet-id uint) (guardian principal))
  (ok (map-get? trust-scores { wallet-id: wallet-id, guardian: guardian }))
)

(define-read-only (get-global-guardian-ranking (guardian principal))
  (ok (map-get? global-rankings { guardian: guardian }))
)

(define-read-only (compare-guardians (wallet-id uint) (guardian-a principal) (guardian-b principal))
  (let
    (
      (data-a (map-get? trust-scores { wallet-id: wallet-id, guardian: guardian-a }))
      (data-b (map-get? trust-scores { wallet-id: wallet-id, guardian: guardian-b }))
      (score-a (match data-a score (get trust-score score) u0))
      (score-b (match data-b score (get trust-score score) u0))
    )
    (ok {
      guardian-a-score: score-a,
      guardian-b-score: score-b,
      more-reliable: (if (> score-a score-b) guardian-a guardian-b)
    })
  )
)
