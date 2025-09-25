;; Healthy Aging Rewards
;; Token rewards for participating in longevity studies and maintaining healthy lifestyles
;; This contract manages activity tracking, lifestyle goals, research participation rewards,
;; community engagement incentives, and long-term health commitment recognition.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u400))
(define-constant ERR-NOT-FOUND (err u401))
(define-constant ERR-INVALID-ACTIVITY (err u402))
(define-constant ERR-ALREADY-CLAIMED (err u403))
(define-constant ERR-INSUFFICIENT-BALANCE (err u404))
(define-constant ERR-INVALID-PROOF (err u405))
(define-constant ERR-GOAL-NOT-ACHIEVED (err u406))
(define-constant ERR-INVALID-MULTIPLIER (err u407))
(define-constant ERR-COOLDOWN-ACTIVE (err u408))
(define-constant ERR-INVALID-CHALLENGE (err u409))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Token parameters
(define-constant TOKEN-NAME "HealthyAging")
(define-constant TOKEN-SYMBOL "HEALTH")
(define-constant TOKEN-DECIMALS u6)
(define-constant MAX-SUPPLY u100000000000000) ;; 100M tokens with 6 decimals

;; Activity types and base rewards
(define-constant ACTIVITY-BIOMARKER-SUBMISSION "biomarker-submission")
(define-constant ACTIVITY-STUDY-PARTICIPATION "study-participation")
(define-constant ACTIVITY-EXERCISE-LOG "exercise-log")
(define-constant ACTIVITY-NUTRITION-TRACKING "nutrition-tracking")
(define-constant ACTIVITY-SLEEP-DATA "sleep-data")
(define-constant ACTIVITY-MEDITATION "meditation")
(define-constant ACTIVITY-COMMUNITY-ENGAGEMENT "community-engagement")
(define-constant ACTIVITY-EDUCATION-COMPLETION "education-completion")

;; Base reward amounts (in micro-tokens)
(define-constant BASE-BIOMARKER-REWARD u1000000)     ;; 1 token
(define-constant BASE-STUDY-REWARD u5000000)         ;; 5 tokens
(define-constant BASE-EXERCISE-REWARD u500000)       ;; 0.5 tokens
(define-constant BASE-NUTRITION-REWARD u300000)      ;; 0.3 tokens
(define-constant BASE-SLEEP-REWARD u200000)          ;; 0.2 tokens
(define-constant BASE-MEDITATION-REWARD u400000)     ;; 0.4 tokens
(define-constant BASE-COMMUNITY-REWARD u800000)      ;; 0.8 tokens
(define-constant BASE-EDUCATION-REWARD u2000000)     ;; 2 tokens

;; Cooldown periods (in blocks)
(define-constant EXERCISE-COOLDOWN u144)       ;; ~1 day
(define-constant NUTRITION-COOLDOWN u144)      ;; ~1 day
(define-constant SLEEP-COOLDOWN u144)          ;; ~1 day
(define-constant MEDITATION-COOLDOWN u144)     ;; ~1 day
(define-constant BIOMARKER-COOLDOWN u4320)     ;; ~1 month
(define-constant STUDY-COOLDOWN u0)            ;; No cooldown
(define-constant COMMUNITY-COOLDOWN u72)       ;; ~12 hours
(define-constant EDUCATION-COOLDOWN u1008)     ;; ~1 week

;; Participant profiles and token balances
(define-map participant-balances
  { participant: principal }
  {
    balance: uint,
    total-earned: uint,
    total-spent: uint,
    streak-days: uint,
    multiplier: uint,
    last-activity: uint,
    tier: (string-ascii 20)
  }
)

;; Activity tracking
(define-map activity-records
  { participant: principal, activity-type: (string-ascii 30), timestamp: uint }
  {
    proof-hash: (buff 32),
    reward-amount: uint,
    verified: bool,
    multiplier-applied: uint,
    description: (string-ascii 200)
  }
)

;; Last activity timestamps for cooldown management
(define-map activity-cooldowns
  { participant: principal, activity-type: (string-ascii 30) }
  {
    last-claim: uint,
    claim-count: uint
  }
)

;; Lifestyle goals and achievements
(define-map lifestyle-goals
  { participant: principal, goal-id: uint }
  {
    goal-type: (string-ascii 50),
    target-value: uint,
    current-progress: uint,
    start-date: uint,
    target-date: uint,
    completed: bool,
    reward-claimed: bool,
    completion-reward: uint
  }
)

;; Community challenges
(define-map community-challenges
  { challenge-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 300),
    activity-type: (string-ascii 30),
    target-participants: uint,
    current-participants: uint,
    reward-pool: uint,
    start-time: uint,
    end-time: uint,
    active: bool
  }
)

;; Challenge participation
(define-map challenge-participation
  { challenge-id: uint, participant: principal }
  {
    joined-time: uint,
    progress: uint,
    completed: bool,
    reward-claimed: bool
  }
)

;; Leaderboards
(define-map monthly-leaderboard
  { participant: principal, month: uint, year: uint }
  {
    total-activities: uint,
    total-rewards: uint,
    rank: uint
  }
)

;; Achievement system
(define-map achievements
  { participant: principal, achievement-id: (string-ascii 50) }
  {
    unlocked-time: uint,
    reward-amount: uint,
    tier: (string-ascii 20)
  }
)

;; System variables
(define-data-var total-supply uint u0)
(define-data-var next-goal-id uint u1)
(define-data-var next-challenge-id uint u1)
(define-data-var total-participants uint u0)
(define-data-var system-multiplier uint u100) ;; Base 100 = 1.0x

;; Private function to get activity base reward
(define-private (get-base-reward (activity-type (string-ascii 30)))
  (if (is-eq activity-type ACTIVITY-BIOMARKER-SUBMISSION)
    BASE-BIOMARKER-REWARD
    (if (is-eq activity-type ACTIVITY-STUDY-PARTICIPATION)
      BASE-STUDY-REWARD
      (if (is-eq activity-type ACTIVITY-EXERCISE-LOG)
        BASE-EXERCISE-REWARD
        (if (is-eq activity-type ACTIVITY-NUTRITION-TRACKING)
          BASE-NUTRITION-REWARD
          (if (is-eq activity-type ACTIVITY-SLEEP-DATA)
            BASE-SLEEP-REWARD
            (if (is-eq activity-type ACTIVITY-MEDITATION)
              BASE-MEDITATION-REWARD
              (if (is-eq activity-type ACTIVITY-COMMUNITY-ENGAGEMENT)
                BASE-COMMUNITY-REWARD
                (if (is-eq activity-type ACTIVITY-EDUCATION-COMPLETION)
                  BASE-EDUCATION-REWARD
                  u0
                )
              )
            )
          )
        )
      )
    )
  )
)

;; Private function to get cooldown period
(define-private (get-cooldown-period (activity-type (string-ascii 30)))
  (if (is-eq activity-type ACTIVITY-EXERCISE-LOG)
    EXERCISE-COOLDOWN
    (if (is-eq activity-type ACTIVITY-NUTRITION-TRACKING)
      NUTRITION-COOLDOWN
      (if (is-eq activity-type ACTIVITY-SLEEP-DATA)
        SLEEP-COOLDOWN
        (if (is-eq activity-type ACTIVITY-MEDITATION)
          MEDITATION-COOLDOWN
          (if (is-eq activity-type ACTIVITY-BIOMARKER-SUBMISSION)
            BIOMARKER-COOLDOWN
            (if (is-eq activity-type ACTIVITY-STUDY-PARTICIPATION)
              STUDY-COOLDOWN
              (if (is-eq activity-type ACTIVITY-COMMUNITY-ENGAGEMENT)
                COMMUNITY-COOLDOWN
                (if (is-eq activity-type ACTIVITY-EDUCATION-COMPLETION)
                  EDUCATION-COOLDOWN
                  u0
                )
              )
            )
          )
        )
      )
    )
  )
)

;; Private function to check cooldown status
(define-private (is-cooldown-active (participant principal) (activity-type (string-ascii 30)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (cooldown-data (map-get? activity-cooldowns { participant: participant, activity-type: activity-type }))
    (cooldown-period (get-cooldown-period activity-type))
  )
    (match cooldown-data
      data (< current-time (+ (get last-claim data) cooldown-period))
      false
    )
  )
)

;; Private function to calculate multiplier based on streak and tier
(define-private (calculate-multiplier (streak-days uint) (tier (string-ascii 20)))
  (let (
    (streak-bonus (if (>= streak-days u365)
      u150
      (if (>= streak-days u180)
        u130
        (if (>= streak-days u90)
          u120
          (if (>= streak-days u30)
            u110
            (if (>= streak-days u7)
              u105
              u100
            )
          )
        )
      )
    ))
    (tier-bonus (if (is-eq tier "platinum")
      u150
      (if (is-eq tier "gold")
        u130
        (if (is-eq tier "silver")
          u120
          (if (is-eq tier "bronze")
            u110
            u100
          )
        )
      )
    ))
  )
    (/ (* streak-bonus tier-bonus) u100)
  )
)

;; Private function to determine participant tier
(define-private (determine-tier (total-earned uint))
  (if (>= total-earned u100000000000)
    "platinum"
    (if (>= total-earned u50000000000)
      "gold"
      (if (>= total-earned u20000000000)
        "silver"
        (if (>= total-earned u5000000000)
          "bronze"
          "starter"
        )
      )
    )
  )
)

;; Initialize participant if not exists
(define-private (initialize-participant (participant principal))
  (if (is-none (map-get? participant-balances { participant: participant }))
    (begin
      (map-set participant-balances
        { participant: participant }
        {
          balance: u0,
          total-earned: u0,
          total-spent: u0,
          streak-days: u0,
          multiplier: u100,
          last-activity: u0,
          tier: "starter"
        }
      )
      (var-set total-participants (+ (var-get total-participants) u1))
    )
    false
  )
  (ok true)
)

;; Claim activity rewards
(define-public (claim-activity-reward
  (activity-type (string-ascii 30))
  (proof-hash (buff 32))
  (description (string-ascii 200)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (base-reward (get-base-reward activity-type))
    (participant-data (default-to
      { balance: u0, total-earned: u0, total-spent: u0, streak-days: u0, multiplier: u100, last-activity: u0, tier: "starter" }
      (map-get? participant-balances { participant: tx-sender })
    ))
  )
    (asserts! (> base-reward u0) ERR-INVALID-ACTIVITY)
    (asserts! (not (is-cooldown-active tx-sender activity-type)) ERR-COOLDOWN-ACTIVE)
    
    (try! (initialize-participant tx-sender))
    
    (let (
      (streak-days (get streak-days participant-data))
      (tier (get tier participant-data))
      (multiplier (calculate-multiplier streak-days tier))
      (final-reward (/ (* base-reward multiplier) u100))
    )
      ;; Record the activity
      (map-set activity-records
        { participant: tx-sender, activity-type: activity-type, timestamp: current-time }
        {
          proof-hash: proof-hash,
          reward-amount: final-reward,
          verified: false, ;; Would be verified by oracle in real implementation
          multiplier-applied: multiplier,
          description: description
        }
      )
      
      ;; Update cooldown
      (map-set activity-cooldowns
        { participant: tx-sender, activity-type: activity-type }
        {
          last-claim: current-time,
          claim-count: (+ (default-to u0 (get claim-count (default-to { last-claim: u0, claim-count: u0 } 
                            (map-get? activity-cooldowns { participant: tx-sender, activity-type: activity-type })))) u1)
        }
      )
      
      ;; Update participant balance and stats
      (let (
        (new-balance (+ (get balance participant-data) final-reward))
        (new-total-earned (+ (get total-earned participant-data) final-reward))
        (new-tier (determine-tier new-total-earned))
        (is-consecutive (< (- current-time (get last-activity participant-data)) u288)) ;; Within 2 days
        (new-streak (if is-consecutive (+ streak-days u1) u1))
      )
        (map-set participant-balances
          { participant: tx-sender }
          {
            balance: new-balance,
            total-earned: new-total-earned,
            total-spent: (get total-spent participant-data),
            streak-days: new-streak,
            multiplier: multiplier,
            last-activity: current-time,
            tier: new-tier
          }
        )
        
        (var-set total-supply (+ (var-get total-supply) final-reward))
        (ok final-reward)
      )
    )
  )
)

;; Set lifestyle goal
(define-public (set-lifestyle-goal
  (goal-type (string-ascii 50))
  (target-value uint)
  (duration-days uint))
  (let (
    (goal-id (var-get next-goal-id))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (target-date (+ current-time (* duration-days u144))) ;; Approximate blocks per day
  )
    (asserts! (> target-value u0) ERR-INVALID-ACTIVITY)
    (asserts! (> duration-days u0) ERR-INVALID-ACTIVITY)
    
    (try! (initialize-participant tx-sender))
    
    (map-set lifestyle-goals
      { participant: tx-sender, goal-id: goal-id }
      {
        goal-type: goal-type,
        target-value: target-value,
        current-progress: u0,
        start-date: current-time,
        target-date: target-date,
        completed: false,
        reward-claimed: false,
        completion-reward: (* target-value u1000) ;; Dynamic reward based on difficulty
      }
    )
    
    (var-set next-goal-id (+ goal-id u1))
    (ok goal-id)
  )
)

;; Update goal progress
(define-public (update-goal-progress
  (goal-id uint)
  (progress-increment uint)
  (proof-hash (buff 32)))
  (let (
    (goal-data (unwrap! (map-get? lifestyle-goals { participant: tx-sender, goal-id: goal-id }) ERR-NOT-FOUND))
    (new-progress (+ (get current-progress goal-data) progress-increment))
    (completed (>= new-progress (get target-value goal-data)))
  )
    (asserts! (not (get completed goal-data)) ERR-ALREADY-CLAIMED)
    (asserts! (> progress-increment u0) ERR-INVALID-ACTIVITY)
    
    (map-set lifestyle-goals
      { participant: tx-sender, goal-id: goal-id }
      (merge goal-data {
        current-progress: new-progress,
        completed: completed
      })
    )
    
    (if completed
      (ok { completed: true, reward-available: (get completion-reward goal-data) })
      (ok { completed: false, progress: new-progress })
    )
  )
)

;; Claim goal completion reward
(define-public (claim-goal-reward (goal-id uint))
  (let (
    (goal-data (unwrap! (map-get? lifestyle-goals { participant: tx-sender, goal-id: goal-id }) ERR-NOT-FOUND))
    (participant-data (unwrap! (map-get? participant-balances { participant: tx-sender }) ERR-NOT-FOUND))
    (reward-amount (get completion-reward goal-data))
  )
    (asserts! (get completed goal-data) ERR-GOAL-NOT-ACHIEVED)
    (asserts! (not (get reward-claimed goal-data)) ERR-ALREADY-CLAIMED)
    
    ;; Update goal status
    (map-set lifestyle-goals
      { participant: tx-sender, goal-id: goal-id }
      (merge goal-data { reward-claimed: true })
    )
    
    ;; Update participant balance
    (map-set participant-balances
      { participant: tx-sender }
      (merge participant-data {
        balance: (+ (get balance participant-data) reward-amount),
        total-earned: (+ (get total-earned participant-data) reward-amount)
      })
    )
    
    (var-set total-supply (+ (var-get total-supply) reward-amount))
    (ok reward-amount)
  )
)

;; Get participant balance and stats
(define-read-only (get-participant-balance (participant principal))
  (map-get? participant-balances { participant: participant })
)

;; Get activity record
(define-read-only (get-activity-record
  (participant principal)
  (activity-type (string-ascii 30))
  (timestamp uint))
  (map-get? activity-records { participant: participant, activity-type: activity-type, timestamp: timestamp })
)

;; Get lifestyle goal
(define-read-only (get-lifestyle-goal (participant principal) (goal-id uint))
  (map-get? lifestyle-goals { participant: participant, goal-id: goal-id })
)

;; Get cooldown status
(define-read-only (get-cooldown-status (participant principal) (activity-type (string-ascii 30)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (cooldown-data (map-get? activity-cooldowns { participant: participant, activity-type: activity-type }))
    (cooldown-period (get-cooldown-period activity-type))
  )
    (match cooldown-data
      data {
        active: (< current-time (+ (get last-claim data) cooldown-period)),
        remaining-blocks: (if (< current-time (+ (get last-claim data) cooldown-period))
                             (- (+ (get last-claim data) cooldown-period) current-time)
                             u0),
        last-claim: (get last-claim data)
      }
      { active: false, remaining-blocks: u0, last-claim: u0 }
    )
  )
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-supply: (var-get total-supply),
    total-participants: (var-get total-participants),
    next-goal-id: (var-get next-goal-id),
    next-challenge-id: (var-get next-challenge-id),
    system-multiplier: (var-get system-multiplier)
  }
)

