;; Research Funding Pool
;; Decentralized funding for promising anti-aging research projects
;; This contract manages funding contributions, research proposals, community voting,
;; milestone-based fund distribution, and impact tracking.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-NOT-FOUND (err u301))
(define-constant ERR-INVALID-PROPOSAL (err u302))
(define-constant ERR-INSUFFICIENT-FUNDS (err u303))
(define-constant ERR-VOTING-CLOSED (err u304))
(define-constant ERR-ALREADY-VOTED (err u305))
(define-constant ERR-MILESTONE-NOT-READY (err u306))
(define-constant ERR-INVALID-MILESTONE (err u307))
(define-constant ERR-PROPOSAL-NOT-APPROVED (err u308))
(define-constant ERR-INVALID-AMOUNT (err u309))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Funding parameters
(define-constant MIN-PROPOSAL-AMOUNT u1000000) ;; 1 STX minimum
(define-constant MAX-PROPOSAL-AMOUNT u100000000000) ;; 100,000 STX maximum
(define-constant VOTING-PERIOD u1008) ;; ~1 week in blocks
(define-constant MIN-VOTES-REQUIRED u10)
(define-constant APPROVAL-THRESHOLD u60) ;; 60% approval needed

;; Research proposal categories
(define-constant CATEGORY-BASIC-RESEARCH "basic-research")
(define-constant CATEGORY-CLINICAL-TRIAL "clinical-trial")
(define-constant CATEGORY-INFRASTRUCTURE "infrastructure")
(define-constant CATEGORY-EDUCATION "education")

;; Research proposals
(define-map research-proposals
  { proposal-id: uint }
  {
    title: (string-ascii 200),
    description: (string-ascii 1000),
    category: (string-ascii 30),
    researcher: principal,
    institution: (string-ascii 100),
    funding-requested: uint,
    duration-months: uint,
    milestones: (list 5 (string-ascii 200)),
    submission-time: uint,
    voting-deadline: uint,
    total-votes: uint,
    approval-votes: uint,
    status: (string-ascii 20),
    funded-amount: uint,
    milestones-completed: uint
  }
)

;; Community votes on proposals
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true = approve, false = reject
    voting-power: uint,
    vote-time: uint,
    rationale-hash: (optional (buff 32))
  }
)

;; Funding contributions from community
(define-map funding-contributions
  { contributor: principal }
  {
    total-contributed: uint,
    contribution-count: uint,
    voting-power: uint,
    first-contribution: uint,
    last-contribution: uint
  }
)

;; Individual contribution records
(define-map contribution-history
  { contributor: principal, timestamp: uint }
  {
    amount: uint,
    transaction-hash: (buff 32)
  }
)

;; Milestone tracking for funded projects
(define-map project-milestones
  { proposal-id: uint, milestone-index: uint }
  {
    description: (string-ascii 200),
    target-date: uint,
    completion-date: (optional uint),
    evidence-hash: (optional (buff 32)),
    funding-released: uint,
    status: (string-ascii 20),
    reviewed: bool
  }
)

;; Fund distribution records
(define-map fund-distributions
  { proposal-id: uint, distribution-id: uint }
  {
    amount: uint,
    recipient: principal,
    milestone-index: uint,
    distribution-time: uint,
    transaction-hash: (buff 32)
  }
)

;; Impact tracking for completed projects
(define-map project-impact
  { proposal-id: uint }
  {
    publications: uint,
    citations: uint,
    patents: uint,
    clinical-trials: uint,
    commercial-applications: uint,
    impact-score: uint,
    last-updated: uint
  }
)

;; System variables
(define-data-var total-pool-balance uint u0)
(define-data-var next-proposal-id uint u1)
(define-data-var total-proposals uint u0)
(define-data-var total-funded-proposals uint u0)
(define-data-var total-contributions uint u0)
(define-data-var next-distribution-id uint u1)

;; Private function to calculate voting power based on contributions
(define-private (calculate-voting-power (contribution-amount uint) (total-contributed uint))
  (let (
    (base-power u1)
    (contribution-bonus (/ contribution-amount u1000000)) ;; 1 power per STX contributed
    (loyalty-bonus (if (> total-contributed u10000000) u5 u0)) ;; Bonus for large contributors
  )
    (+ base-power contribution-bonus loyalty-bonus)
  )
)

;; Private function to validate proposal category
(define-private (validate-proposal-category (category (string-ascii 30)))
  (or (is-eq category CATEGORY-BASIC-RESEARCH)
      (or (is-eq category CATEGORY-CLINICAL-TRIAL)
          (or (is-eq category CATEGORY-INFRASTRUCTURE)
              (is-eq category CATEGORY-EDUCATION))))
)

;; Private function to check if voting is active
(define-private (is-voting-active (proposal-id uint))
  (match (map-get? research-proposals { proposal-id: proposal-id })
    proposal-data (let ((current-time (default-to u0 (get-block-info? time (- block-height u1)))))
                     (and (is-eq (get status proposal-data) "voting")
                          (< current-time (get voting-deadline proposal-data))))
    false
  )
)

;; Private function to calculate milestone funding amount
(define-private (calculate-milestone-funding (total-funding uint) (milestone-index uint) (total-milestones uint))
  (if (is-eq total-milestones u0)
    u0
    (/ total-funding total-milestones)
  )
)

;; Contribute funds to the research pool
(define-public (contribute-funding (amount uint))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (contributor-data (default-to 
      { total-contributed: u0, contribution-count: u0, voting-power: u0, first-contribution: current-time, last-contribution: current-time }
      (map-get? funding-contributions { contributor: tx-sender })
    ))
    (new-total (+ (get total-contributed contributor-data) amount))
    (new-voting-power (calculate-voting-power amount new-total))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer STX to contract (simplified - in real implementation would use stx-transfer?)
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    
    ;; Update contributor data
    (map-set funding-contributions
      { contributor: tx-sender }
      {
        total-contributed: new-total,
        contribution-count: (+ (get contribution-count contributor-data) u1),
        voting-power: new-voting-power,
        first-contribution: (get first-contribution contributor-data),
        last-contribution: current-time
      }
    )
    
    ;; Record contribution history
    (map-set contribution-history
      { contributor: tx-sender, timestamp: current-time }
      {
        amount: amount,
        transaction-hash: 0x00 ;; Simplified
      }
    )
    
    (var-set total-contributions (+ (var-get total-contributions) amount))
    (ok amount)
  )
)

;; Submit a research proposal
(define-public (submit-research-proposal
  (title (string-ascii 200))
  (description (string-ascii 1000))
  (category (string-ascii 30))
  (institution (string-ascii 100))
  (funding-requested uint)
  (duration-months uint)
  (milestones (list 5 (string-ascii 200))))
  (let (
    (proposal-id (var-get next-proposal-id))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (voting-deadline (+ current-time VOTING-PERIOD))
  )
    (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
    (asserts! (validate-proposal-category category) ERR-INVALID-PROPOSAL)
    (asserts! (and (>= funding-requested MIN-PROPOSAL-AMOUNT)
                   (<= funding-requested MAX-PROPOSAL-AMOUNT)) ERR-INVALID-PROPOSAL)
    (asserts! (> duration-months u0) ERR-INVALID-PROPOSAL)
    (asserts! (> (len milestones) u0) ERR-INVALID-PROPOSAL)
    
    (map-set research-proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        category: category,
        researcher: tx-sender,
        institution: institution,
        funding-requested: funding-requested,
        duration-months: duration-months,
        milestones: milestones,
        submission-time: current-time,
        voting-deadline: voting-deadline,
        total-votes: u0,
        approval-votes: u0,
        status: "voting",
        funded-amount: u0,
        milestones-completed: u0
      }
    )
    
    (var-set next-proposal-id (+ proposal-id u1))
    (var-set total-proposals (+ (var-get total-proposals) u1))
    (ok proposal-id)
  )
)

;; Vote on a research proposal
(define-public (vote-on-proposal
  (proposal-id uint)
  (approve bool)
  (rationale-hash (optional (buff 32))))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (contributor-data (unwrap! (map-get? funding-contributions { contributor: tx-sender }) ERR-UNAUTHORIZED))
    (proposal-data (unwrap! (map-get? research-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    (voting-power (get voting-power contributor-data))
  )
    (asserts! (is-voting-active proposal-id) ERR-VOTING-CLOSED)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    (asserts! (> voting-power u0) ERR-UNAUTHORIZED)
    
    ;; Record the vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      {
        vote: approve,
        voting-power: voting-power,
        vote-time: current-time,
        rationale-hash: rationale-hash
      }
    )
    
    ;; Update proposal vote counts
    (let (
      (new-total-votes (+ (get total-votes proposal-data) voting-power))
      (new-approval-votes (if approve 
                             (+ (get approval-votes proposal-data) voting-power)
                             (get approval-votes proposal-data)))
    )
      (map-set research-proposals
        { proposal-id: proposal-id }
        (merge proposal-data {
          total-votes: new-total-votes,
          approval-votes: new-approval-votes
        })
      )
    )
    
    (ok voting-power)
  )
)

;; Finalize proposal voting and determine funding
(define-public (finalize-proposal-voting (proposal-id uint))
  (let (
    (proposal-data (unwrap! (map-get? research-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (approval-rate (if (> (get total-votes proposal-data) u0)
                      (/ (* (get approval-votes proposal-data) u100) (get total-votes proposal-data))
                      u0))
  )
    (asserts! (>= current-time (get voting-deadline proposal-data)) ERR-VOTING-CLOSED)
    (asserts! (is-eq (get status proposal-data) "voting") ERR-VOTING-CLOSED)
    (asserts! (>= (get total-votes proposal-data) MIN-VOTES-REQUIRED) ERR-INSUFFICIENT-FUNDS)
    
    (let (
      (approved (>= approval-rate APPROVAL-THRESHOLD))
      (new-status (if approved "approved" "rejected"))
      (funding-amount (if approved (get funding-requested proposal-data) u0))
    )
      (asserts! (or (not approved) (<= funding-amount (var-get total-pool-balance))) ERR-INSUFFICIENT-FUNDS)
      
      (map-set research-proposals
        { proposal-id: proposal-id }
        (merge proposal-data {
          status: new-status,
          funded-amount: funding-amount
        })
      )
      
      (if approved
        (begin
          (var-set total-pool-balance (- (var-get total-pool-balance) funding-amount))
          (var-set total-funded-proposals (+ (var-get total-funded-proposals) u1))
          (ok { approved: true, funded-amount: funding-amount })
        )
        (ok { approved: false, funded-amount: u0 })
      )
    )
  )
)

;; Submit milestone completion evidence
(define-public (submit-milestone-evidence
  (proposal-id uint)
  (milestone-index uint)
  (evidence-hash (buff 32)))
  (let (
    (proposal-data (unwrap! (map-get? research-proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-eq (get status proposal-data) "approved") ERR-PROPOSAL-NOT-APPROVED)
    (asserts! (is-eq (get researcher proposal-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (< milestone-index (len (get milestones proposal-data))) ERR-INVALID-MILESTONE)
    
    (let (
      (milestone-funding (calculate-milestone-funding 
        (get funded-amount proposal-data)
        milestone-index
        (len (get milestones proposal-data))))
    )
      (map-set project-milestones
        { proposal-id: proposal-id, milestone-index: milestone-index }
        {
          description: (default-to u0 (element-at (get milestones proposal-data) milestone-index)),
          target-date: (+ (get submission-time proposal-data) (* (get duration-months proposal-data) u4320)), ;; Approximate blocks per month
          completion-date: (some current-time),
          evidence-hash: (some evidence-hash),
          funding-released: milestone-funding,
          status: "completed",
          reviewed: false
        }
      )
      
      (ok milestone-index)
    )
  )
)

;; Get proposal information
(define-read-only (get-research-proposal (proposal-id uint))
  (map-get? research-proposals { proposal-id: proposal-id })
)

;; Get vote information
(define-read-only (get-proposal-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Get contributor information
(define-read-only (get-contributor-info (contributor principal))
  (map-get? funding-contributions { contributor: contributor })
)

;; Get milestone information
(define-read-only (get-project-milestone (proposal-id uint) (milestone-index uint))
  (map-get? project-milestones { proposal-id: proposal-id, milestone-index: milestone-index })
)

;; Get system statistics
(define-read-only (get-funding-pool-stats)
  {
    total-pool-balance: (var-get total-pool-balance),
    total-proposals: (var-get total-proposals),
    total-funded-proposals: (var-get total-funded-proposals),
    total-contributions: (var-get total-contributions),
    next-proposal-id: (var-get next-proposal-id)
  }
)

