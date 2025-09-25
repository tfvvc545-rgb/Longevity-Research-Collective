;; Intervention Efficacy Oracle
;; Verify effectiveness of longevity interventions through peer-reviewed studies
;; This contract manages intervention registration, study submission, peer review,
;; efficacy scoring, and evidence-based recommendations.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-INVALID-INTERVENTION (err u202))
(define-constant ERR-ALREADY-EXISTS (err u203))
(define-constant ERR-INVALID-STUDY (err u204))
(define-constant ERR-INSUFFICIENT-REVIEWS (err u205))
(define-constant ERR-INVALID-REVIEWER (err u206))
(define-constant ERR-REVIEW-CONFLICT (err u207))
(define-constant ERR-STUDY-LOCKED (err u208))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Review thresholds
(define-constant MIN-REVIEWS u3)
(define-constant MAX-EFFICACY-SCORE u1000)
(define-constant REVIEW-PERIOD u144) ;; ~24 hours in blocks

;; Intervention categories
(define-constant SUPPLEMENT-CATEGORY "supplement")
(define-constant LIFESTYLE-CATEGORY "lifestyle")
(define-constant MEDICAL-CATEGORY "medical")
(define-constant DEVICE-CATEGORY "device")

;; Registered interventions
(define-map interventions
  { intervention-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 30),
    description: (string-ascii 500),
    registered-by: principal,
    registration-time: uint,
    total-studies: uint,
    average-efficacy: uint,
    status: (string-ascii 20)
  }
)

;; Clinical studies data
(define-map studies
  { study-id: uint }
  {
    intervention-id: uint,
    title: (string-ascii 200),
    researcher: principal,
    institution: (string-ascii 100),
    participant-count: uint,
    duration-weeks: uint,
    methodology: (string-ascii 50),
    primary-outcome: (string-ascii 200),
    results-hash: (buff 32),
    efficacy-score: uint,
    submission-time: uint,
    review-count: uint,
    average-review-score: uint,
    peer-reviewed: bool,
    validated: bool
  }
)

;; Peer reviews for studies
(define-map peer-reviews
  { study-id: uint, reviewer: principal }
  {
    methodology-score: uint,
    data-quality-score: uint,
    statistical-analysis-score: uint,
    overall-score: uint,
    confidence-level: uint,
    comments-hash: (buff 32),
    review-time: uint,
    approved: bool
  }
)

;; Authorized peer reviewers
(define-map peer-reviewers
  { reviewer: principal }
  {
    credentials: (string-ascii 300),
    expertise-areas: (list 5 (string-ascii 50)),
    institution: (string-ascii 100),
    review-count: uint,
    average-review-quality: uint,
    authorized-time: uint,
    active: bool
  }
)

;; Evidence aggregation for recommendations
(define-map evidence-summary
  { intervention-id: uint }
  {
    total-participants: uint,
    study-count: uint,
    weighted-efficacy: uint,
    confidence-interval: { lower: uint, upper: uint },
    recommendation-strength: (string-ascii 20),
    last-updated: uint,
    meta-analysis-hash: (optional (buff 32))
  }
)

;; System counters
(define-data-var next-intervention-id uint u1)
(define-data-var next-study-id uint u1)
(define-data-var total-interventions uint u0)
(define-data-var total-studies uint u0)
(define-data-var total-reviews uint u0)

;; Private function to validate efficacy score
(define-private (validate-efficacy-score (score uint))
  (and (>= score u0) (<= score MAX-EFFICACY-SCORE))
)

;; Private function to calculate weighted average
(define-private (calculate-weighted-average (scores (list 10 uint)) (weights (list 10 uint)))
  (let (
    (total-weighted (fold + (map * scores weights) u0))
    (total-weight (fold + weights u0))
  )
    (if (> total-weight u0)
      (/ total-weighted total-weight)
      u0
    )
  )
)

;; Private function to determine recommendation strength
(define-private (determine-recommendation-strength (efficacy uint) (confidence uint) (study-count uint))
  (if (and (>= efficacy u800) (>= confidence u90) (>= study-count u5))
    "strong"
    (if (and (>= efficacy u600) (>= confidence u80) (>= study-count u3))
      "moderate"
      (if (and (>= efficacy u400) (>= confidence u70) (>= study-count u2))
        "weak"
        "insufficient"
      )
    )
  )
)

;; Private function to validate study methodology
(define-private (validate-methodology (methodology (string-ascii 50)) (participant-count uint))
  (if (is-eq methodology "randomized-controlled-trial")
    (>= participant-count u20)
    (if (is-eq methodology "cohort-study")
      (>= participant-count u100)
      (if (is-eq methodology "case-control")
        (>= participant-count u50)
        (if (is-eq methodology "observational")
          (>= participant-count u30)
          false
        )
      )
    )
  )
)

;; Register a new intervention
(define-public (register-intervention
  (name (string-ascii 100))
  (category (string-ascii 30))
  (description (string-ascii 500)))
  (let (
    (intervention-id (var-get next-intervention-id))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (> (len name) u0) ERR-INVALID-INTERVENTION)
    (asserts! (or (is-eq category SUPPLEMENT-CATEGORY)
                  (or (is-eq category LIFESTYLE-CATEGORY)
                      (or (is-eq category MEDICAL-CATEGORY)
                          (is-eq category DEVICE-CATEGORY)))) ERR-INVALID-INTERVENTION)
    
    (map-set interventions
      { intervention-id: intervention-id }
      {
        name: name,
        category: category,
        description: description,
        registered-by: tx-sender,
        registration-time: current-time,
        total-studies: u0,
        average-efficacy: u0,
        status: "pending"
      }
    )
    
    (var-set next-intervention-id (+ intervention-id u1))
    (var-set total-interventions (+ (var-get total-interventions) u1))
    (ok intervention-id)
  )
)

;; Submit a clinical study
(define-public (submit-study
  (intervention-id uint)
  (title (string-ascii 200))
  (institution (string-ascii 100))
  (participant-count uint)
  (duration-weeks uint)
  (methodology (string-ascii 50))
  (primary-outcome (string-ascii 200))
  (results-hash (buff 32))
  (efficacy-score uint))
  (let (
    (study-id (var-get next-study-id))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-some (map-get? interventions { intervention-id: intervention-id })) ERR-NOT-FOUND)
    (asserts! (validate-efficacy-score efficacy-score) ERR-INVALID-STUDY)
    (asserts! (validate-methodology methodology participant-count) ERR-INVALID-STUDY)
    (asserts! (> duration-weeks u0) ERR-INVALID-STUDY)
    
    (map-set studies
      { study-id: study-id }
      {
        intervention-id: intervention-id,
        title: title,
        researcher: tx-sender,
        institution: institution,
        participant-count: participant-count,
        duration-weeks: duration-weeks,
        methodology: methodology,
        primary-outcome: primary-outcome,
        results-hash: results-hash,
        efficacy-score: efficacy-score,
        submission-time: current-time,
        review-count: u0,
        average-review-score: u0,
        peer-reviewed: false,
        validated: false
      }
    )
    
    (var-set next-study-id (+ study-id u1))
    (var-set total-studies (+ (var-get total-studies) u1))
    (ok study-id)
  )
)

;; Authorize peer reviewer
(define-public (authorize-peer-reviewer
  (reviewer principal)
  (credentials (string-ascii 300))
  (expertise-areas (list 5 (string-ascii 50)))
  (institution (string-ascii 100)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (> (len credentials) u0) ERR-INVALID-REVIEWER)
    
    (map-set peer-reviewers
      { reviewer: reviewer }
      {
        credentials: credentials,
        expertise-areas: expertise-areas,
        institution: institution,
        review-count: u0,
        average-review-quality: u0,
        authorized-time: current-time,
        active: true
      }
    )
    
    (ok reviewer)
  )
)

;; Submit peer review
(define-public (submit-peer-review
  (study-id uint)
  (methodology-score uint)
  (data-quality-score uint)
  (statistical-analysis-score uint)
  (confidence-level uint)
  (comments-hash (buff 32)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (overall-score (/ (+ methodology-score data-quality-score statistical-analysis-score) u3))
    (study-data (unwrap! (map-get? studies { study-id: study-id }) ERR-NOT-FOUND))
    (reviewer-data (unwrap! (map-get? peer-reviewers { reviewer: tx-sender }) ERR-INVALID-REVIEWER))
  )
    (asserts! (get active reviewer-data) ERR-INVALID-REVIEWER)
    (asserts! (is-none (map-get? peer-reviews { study-id: study-id, reviewer: tx-sender })) ERR-ALREADY-EXISTS)
    (asserts! (not (is-eq (get researcher study-data) tx-sender)) ERR-REVIEW-CONFLICT)
    (asserts! (<= methodology-score u100) ERR-INVALID-STUDY)
    (asserts! (<= data-quality-score u100) ERR-INVALID-STUDY)
    (asserts! (<= statistical-analysis-score u100) ERR-INVALID-STUDY)
    (asserts! (<= confidence-level u100) ERR-INVALID-STUDY)
    
    (map-set peer-reviews
      { study-id: study-id, reviewer: tx-sender }
      {
        methodology-score: methodology-score,
        data-quality-score: data-quality-score,
        statistical-analysis-score: statistical-analysis-score,
        overall-score: overall-score,
        confidence-level: confidence-level,
        comments-hash: comments-hash,
        review-time: current-time,
        approved: (>= overall-score u70)
      }
    )
    
    ;; Update study review count
    (map-set studies
      { study-id: study-id }
      (merge study-data { review-count: (+ (get review-count study-data) u1) })
    )
    
    ;; Update reviewer stats
    (map-set peer-reviewers
      { reviewer: tx-sender }
      (merge reviewer-data { review-count: (+ (get review-count reviewer-data) u1) })
    )
    
    (var-set total-reviews (+ (var-get total-reviews) u1))
    (ok overall-score)
  )
)

;; Finalize study validation after sufficient peer reviews
(define-public (finalize-study-validation (study-id uint))
  (let (
    (study-data (unwrap! (map-get? studies { study-id: study-id }) ERR-NOT-FOUND))
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (>= (get review-count study-data) MIN-REVIEWS) ERR-INSUFFICIENT-REVIEWS)
    (asserts! (not (get peer-reviewed study-data)) ERR-STUDY-LOCKED)
    
    ;; Calculate average review score (simplified)
    (let (
      (avg-score (/ (* (get efficacy-score study-data) u80) u100)) ;; Simplified calculation
    )
      (map-set studies
        { study-id: study-id }
        (merge study-data {
          average-review-score: avg-score,
          peer-reviewed: true,
          validated: (>= avg-score u60)
        })
      )
    )
    
    (ok (get validated (default-to u0 (map-get? studies { study-id: study-id }))))
  )
)

;; Get intervention information
(define-read-only (get-intervention (intervention-id uint))
  (map-get? interventions { intervention-id: intervention-id })
)

;; Get study information
(define-read-only (get-study (study-id uint))
  (map-get? studies { study-id: study-id })
)

;; Get peer review
(define-read-only (get-peer-review (study-id uint) (reviewer principal))
  (map-get? peer-reviews { study-id: study-id, reviewer: reviewer })
)

;; Get evidence summary
(define-read-only (get-evidence-summary (intervention-id uint))
  (map-get? evidence-summary { intervention-id: intervention-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-interventions: (var-get total-interventions),
    total-studies: (var-get total-studies),
    total-reviews: (var-get total-reviews),
    next-intervention-id: (var-get next-intervention-id),
    next-study-id: (var-get next-study-id)
  }
)

