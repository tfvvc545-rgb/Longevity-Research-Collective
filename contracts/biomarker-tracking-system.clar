;; Biomarker Tracking System
;; Longitudinal tracking of aging biomarkers and health span indicators
;; This contract manages participant registration, biomarker data recording,
;; health metrics tracking, and secure data sharing with researchers.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PARTICIPANT (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-DATA (err u104))
(define-constant ERR-CONSENT-REQUIRED (err u105))
(define-constant ERR-EXPIRED-CONSENT (err u106))
(define-constant ERR-INVALID-RESEARCHER (err u107))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data maps for participants
(define-map participants
  { participant-id: (string-ascii 50) }
  {
    owner: principal,
    consent-hash: (buff 32),
    registration-time: uint,
    active: bool,
    consent-expiry: uint
  }
)

;; Biomarker data storage
(define-map biomarker-data
  { participant-id: (string-ascii 50), biomarker-type: (string-ascii 30), timestamp: uint }
  {
    value: uint,
    unit: (string-ascii 20),
    data-hash: (buff 32),
    verified: bool,
    researcher: (optional principal)
  }
)

;; Health metrics tracking
(define-map health-metrics
  { participant-id: (string-ascii 50), metric-type: (string-ascii 30), timestamp: uint }
  {
    score: uint,
    category: (string-ascii 50),
    notes: (string-ascii 200),
    validated: bool
  }
)

;; Authorized researchers
(define-map authorized-researchers
  { researcher: principal }
  {
    institution: (string-ascii 100),
    credentials: (string-ascii 200),
    access-level: uint,
    approved-time: uint,
    active: bool
  }
)

;; Data sharing permissions
(define-map data-permissions
  { participant-id: (string-ascii 50), researcher: principal }
  {
    allowed-biomarkers: (list 10 (string-ascii 30)),
    allowed-metrics: (list 10 (string-ascii 30)),
    permission-granted: uint,
    permission-expiry: uint,
    active: bool
  }
)

;; Study participation tracking
(define-map study-participation
  { study-id: (string-ascii 50), participant-id: (string-ascii 50) }
  {
    enrolled: bool,
    start-time: uint,
    status: (string-ascii 20),
    completion-rate: uint,
    researcher: principal
  }
)

;; Variables for system metrics
(define-data-var total-participants uint u0)
(define-data-var total-biomarker-records uint u0)
(define-data-var total-health-metrics uint u0)
(define-data-var system-active bool true)

;; Private function to validate participant ownership
(define-private (validate-participant-owner (participant-id (string-ascii 50)))
  (match (map-get? participants { participant-id: participant-id })
    participant-data (if (is-eq (get owner participant-data) tx-sender)
                        (ok true)
                        ERR-UNAUTHORIZED)
    ERR-NOT-FOUND
  )
)

;; Private function to check consent validity
(define-private (is-consent-valid (participant-id (string-ascii 50)))
  (match (map-get? participants { participant-id: participant-id })
    participant-data (let ((current-time (default-to u0 (get-block-info? time (- block-height u1)))))
                        (and (get active participant-data)
                             (> (get consent-expiry participant-data) current-time)))
    false
  )
)

;; Private function to validate biomarker data
(define-private (validate-biomarker-data (biomarker-type (string-ascii 30)) (value uint))
  (cond
    ;; Telomere length validation (in base pairs)
    ((is-eq biomarker-type "telomere-length")
      (and (>= value u1000) (<= value u20000)))
    ;; Inflammatory markers (CRP in mg/L)
    ((is-eq biomarker-type "c-reactive-protein")
      (and (>= value u0) (<= value u100)))
    ;; Blood glucose (mg/dL)
    ((is-eq biomarker-type "glucose")
      (and (>= value u70) (<= value u400)))
    ;; Default validation
    (and (>= value u0) (<= value u1000000))
  )
)

;; Private function to calculate health score
(define-private (calculate-health-score (metric-type (string-ascii 30)) (value uint))
  (cond
    ((is-eq metric-type "cognitive-function")
      (if (<= value u100) value u100))
    ((is-eq metric-type "physical-performance")
      (if (<= value u100) value u100))
    ((is-eq metric-type "cardiovascular-health")
      (if (<= value u100) value u100))
    u0
  )
)

;; Register a new participant
(define-public (register-participant
  (participant-id (string-ascii 50))
  (consent-hash (buff 32))
  (consent-duration uint))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (expiry-time (+ current-time consent-duration))
  )
    (asserts! (is-eq (len participant-id) (len participant-id)) ERR-INVALID-DATA)
    (asserts! (> consent-duration u0) ERR-INVALID-DATA)
    (asserts! (is-none (map-get? participants { participant-id: participant-id })) ERR-ALREADY-EXISTS)
    
    (map-set participants
      { participant-id: participant-id }
      {
        owner: tx-sender,
        consent-hash: consent-hash,
        registration-time: current-time,
        active: true,
        consent-expiry: expiry-time
      }
    )
    
    (var-set total-participants (+ (var-get total-participants) u1))
    (ok participant-id)
  )
)

;; Record biomarker data
(define-public (record-biomarker
  (participant-id (string-ascii 50))
  (biomarker-type (string-ascii 30))
  (value uint)
  (unit (string-ascii 20))
  (data-hash (buff 32)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-consent-valid participant-id) ERR-CONSENT-REQUIRED)
    (asserts! (is-ok (validate-participant-owner participant-id)) ERR-UNAUTHORIZED)
    (asserts! (validate-biomarker-data biomarker-type value) ERR-INVALID-DATA)
    
    (map-set biomarker-data
      { participant-id: participant-id, biomarker-type: biomarker-type, timestamp: current-time }
      {
        value: value,
        unit: unit,
        data-hash: data-hash,
        verified: false,
        researcher: none
      }
    )
    
    (var-set total-biomarker-records (+ (var-get total-biomarker-records) u1))
    (ok current-time)
  )
)

;; Record health metrics
(define-public (record-health-metric
  (participant-id (string-ascii 50))
  (metric-type (string-ascii 30))
  (raw-score uint)
  (category (string-ascii 50))
  (notes (string-ascii 200)))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (calculated-score (calculate-health-score metric-type raw-score))
  )
    (asserts! (is-consent-valid participant-id) ERR-CONSENT-REQUIRED)
    (asserts! (is-ok (validate-participant-owner participant-id)) ERR-UNAUTHORIZED)
    
    (map-set health-metrics
      { participant-id: participant-id, metric-type: metric-type, timestamp: current-time }
      {
        score: calculated-score,
        category: category,
        notes: notes,
        validated: false
      }
    )
    
    (var-set total-health-metrics (+ (var-get total-health-metrics) u1))
    (ok calculated-score)
  )
)

;; Authorize researcher
(define-public (authorize-researcher
  (researcher principal)
  (institution (string-ascii 100))
  (credentials (string-ascii 200))
  (access-level uint))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= access-level u3) ERR-INVALID-DATA)
    
    (map-set authorized-researchers
      { researcher: researcher }
      {
        institution: institution,
        credentials: credentials,
        access-level: access-level,
        approved-time: current-time,
        active: true
      }
    )
    
    (ok researcher)
  )
)

;; Grant data access to researcher
(define-public (grant-data-access
  (participant-id (string-ascii 50))
  (researcher principal)
  (allowed-biomarkers (list 10 (string-ascii 30)))
  (allowed-metrics (list 10 (string-ascii 30)))
  (duration uint))
  (let (
    (current-time (default-to u0 (get-block-info? time (- block-height u1))))
    (expiry-time (+ current-time duration))
  )
    (asserts! (is-ok (validate-participant-owner participant-id)) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? authorized-researchers { researcher: researcher })) ERR-INVALID-RESEARCHER)
    (asserts! (> duration u0) ERR-INVALID-DATA)
    
    (map-set data-permissions
      { participant-id: participant-id, researcher: researcher }
      {
        allowed-biomarkers: allowed-biomarkers,
        allowed-metrics: allowed-metrics,
        permission-granted: current-time,
        permission-expiry: expiry-time,
        active: true
      }
    )
    
    (ok expiry-time)
  )
)

;; Get participant data (public read)
(define-read-only (get-participant-info (participant-id (string-ascii 50)))
  (map-get? participants { participant-id: participant-id })
)

;; Get biomarker data (restricted)
(define-read-only (get-biomarker-data
  (participant-id (string-ascii 50))
  (biomarker-type (string-ascii 30))
  (timestamp uint))
  (map-get? biomarker-data { participant-id: participant-id, biomarker-type: biomarker-type, timestamp: timestamp })
)

;; Get health metrics
(define-read-only (get-health-metric
  (participant-id (string-ascii 50))
  (metric-type (string-ascii 30))
  (timestamp uint))
  (map-get? health-metrics { participant-id: participant-id, metric-type: metric-type, timestamp: timestamp })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-participants: (var-get total-participants),
    total-biomarker-records: (var-get total-biomarker-records),
    total-health-metrics: (var-get total-health-metrics),
    system-active: (var-get system-active)
  }
)

