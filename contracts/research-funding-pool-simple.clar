;; Research Funding Pool
;; Decentralized funding for promising anti-aging research projects
;; Simplified version for demonstration

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-NOT-FOUND (err u301))
(define-constant ERR-INSUFFICIENT-FUNDS (err u303))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data maps
(define-map funding-pool
  { pool-id: uint }
  { total-balance: uint, proposals-count: uint }
)

(define-map proposals
  { proposal-id: uint }
  {
    title: (string-ascii 200),
    researcher: principal,
    funding-requested: uint,
    status: (string-ascii 20)
  }
)

;; Variables
(define-data-var next-proposal-id uint u1)
(define-data-var total-balance uint u0)

;; Public functions
(define-public (submit-proposal
  (title (string-ascii 200))
  (funding-requested uint))
  (let ((proposal-id (var-get next-proposal-id)))
    (map-set proposals
      { proposal-id: proposal-id }
      {
        title: title,
        researcher: tx-sender,
        funding-requested: funding-requested,
        status: "pending"
      }
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

(define-public (contribute-funds (amount uint))
  (begin
    (var-set total-balance (+ (var-get total-balance) amount))
    (ok amount)
  )
)

;; Read-only functions
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-total-balance)
  (var-get total-balance)
)