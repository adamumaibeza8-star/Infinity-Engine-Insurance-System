;; infinity-containment-oracle
;; Monitor mathematical infinity containment fields and infinite energy flow regulation
;; Provides real-time containment field status and energy threshold management

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_CONTAINMENT_FIELD (err u101))
(define-constant ERR_FIELD_ALREADY_EXISTS (err u102))
(define-constant ERR_FIELD_NOT_FOUND (err u103))
(define-constant ERR_INVALID_THRESHOLD (err u104))
(define-constant ERR_CONTAINMENT_BREACH (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))

;; Critical thresholds for infinity containment
(define-constant MIN_CONTAINMENT_THRESHOLD u1)
(define-constant MAX_CONTAINMENT_THRESHOLD u100)
(define-constant CRITICAL_ENERGY_LEVEL u90)
(define-constant BREACH_WARNING_LEVEL u75)

;; Data maps and variables
(define-map containment-fields
  { field-id: uint }
  {
    owner: principal,
    field-strength: uint,
    energy-flow-rate: uint,
    containment-threshold: uint,
    last-measurement: uint,
    status: (string-ascii 20),
    breach-count: uint,
    premium-multiplier: uint
  }
)

(define-map field-monitoring
  { field-id: uint }
  {
    monitoring-active: bool,
    last-breach: uint,
    total-breaches: uint,
    stability-score: uint,
    risk-assessment: (string-ascii 10)
  }
)

(define-map insurance-policies
  { policy-id: uint }
  {
    field-id: uint,
    coverage-amount: uint,
    premium-paid: uint,
    policy-duration: uint,
    creation-block: uint,
    active: bool
  }
)

(define-data-var next-field-id uint u1)
(define-data-var next-policy-id uint u1)
(define-data-var total-premium-pool uint u0)
(define-data-var containment-breach-count uint u0)

;; Private functions
(define-private (calculate-risk-multiplier (field-strength uint) (breach-count uint))
  (let (
    (base-multiplier u100)
    (strength-factor (if (< field-strength u50) u150 u100))
    (breach-penalty (* breach-count u25))
  )
    (+ base-multiplier strength-factor breach-penalty)
  )
)

(define-private (assess-containment-status (field-strength uint) (energy-flow uint))
  (let (
    (stability-ratio (/ (* field-strength u100) (+ energy-flow u1)))
  )
    (if (>= stability-ratio CRITICAL_ENERGY_LEVEL)
      "STABLE"
      (if (>= stability-ratio BREACH_WARNING_LEVEL)
        "WARNING"
        "CRITICAL"
      )
    )
  )
)

(define-private (update-field-metrics (field-id uint) (new-strength uint) (new-flow uint))
  (let (
    (current-field (unwrap! (map-get? containment-fields { field-id: field-id }) (err u404)))
    (new-status (assess-containment-status new-strength new-flow))
    (breach-increment (if (is-eq new-status "CRITICAL") u1 u0))
  )
    (map-set containment-fields
      { field-id: field-id }
      (merge current-field {
        field-strength: new-strength,
        energy-flow-rate: new-flow,
        last-measurement: burn-block-height,
        status: new-status,
        breach-count: (+ (get breach-count current-field) breach-increment)
      })
    )
    (ok true)
  )
)

;; Public functions
(define-public (register-containment-field (field-strength uint) (energy-flow-rate uint) (threshold uint))
  (let (
    (field-id (var-get next-field-id))
    (status (assess-containment-status field-strength energy-flow-rate))
  )
    (asserts! (and (>= threshold MIN_CONTAINMENT_THRESHOLD) (<= threshold MAX_CONTAINMENT_THRESHOLD)) ERR_INVALID_THRESHOLD)
    (asserts! (> field-strength u0) ERR_INVALID_CONTAINMENT_FIELD)
    
    (map-set containment-fields
      { field-id: field-id }
      {
        owner: tx-sender,
        field-strength: field-strength,
        energy-flow-rate: energy-flow-rate,
        containment-threshold: threshold,
        last-measurement: burn-block-height,
        status: status,
        breach-count: u0,
        premium-multiplier: (calculate-risk-multiplier field-strength u0)
      }
    )
    
    (map-set field-monitoring
      { field-id: field-id }
      {
        monitoring-active: true,
        last-breach: u0,
        total-breaches: u0,
        stability-score: field-strength,
        risk-assessment: (if (> field-strength u70) "LOW" (if (> field-strength u40) "MEDIUM" "HIGH"))
      }
    )
    
    (var-set next-field-id (+ field-id u1))
    (ok field-id)
  )
)

(define-public (update-field-measurement (field-id uint) (new-field-strength uint) (new-energy-flow uint))
  (let (
    (field-data (unwrap! (map-get? containment-fields { field-id: field-id }) ERR_FIELD_NOT_FOUND))
  )
    (asserts! (is-eq (get owner field-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> new-field-strength u0) ERR_INVALID_CONTAINMENT_FIELD)
    
    (try! (update-field-metrics field-id new-field-strength new-energy-flow))
    
    ;; Check for containment breach
    (if (< new-field-strength (get containment-threshold field-data))
      (begin
        (var-set containment-breach-count (+ (var-get containment-breach-count) u1))
        (map-set field-monitoring
          { field-id: field-id }
          (merge (unwrap! (map-get? field-monitoring { field-id: field-id }) ERR_FIELD_NOT_FOUND) {
            last-breach: burn-block-height,
            total-breaches: (+ (get total-breaches (unwrap! (map-get? field-monitoring { field-id: field-id }) ERR_FIELD_NOT_FOUND)) u1)
          })
        )
        (ok "BREACH_DETECTED")
      )
      (ok "FIELD_UPDATED")
    )
  )
)

(define-public (create-insurance-policy (field-id uint) (coverage-amount uint) (duration uint))
  (let (
    (policy-id (var-get next-policy-id))
    (field-data (unwrap! (map-get? containment-fields { field-id: field-id }) ERR_FIELD_NOT_FOUND))
    (premium-cost (/ (* coverage-amount (get premium-multiplier field-data)) u10000))
  )
    (asserts! (>= (stx-get-balance tx-sender) premium-cost) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> coverage-amount u0) ERR_INVALID_THRESHOLD)
    (asserts! (> duration u0) ERR_INVALID_THRESHOLD)
    
    ;; Transfer premium to contract
    (try! (stx-transfer? premium-cost tx-sender (as-contract tx-sender)))
    
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        field-id: field-id,
        coverage-amount: coverage-amount,
        premium-paid: premium-cost,
        policy-duration: duration,
        creation-block: burn-block-height,
        active: true
      }
    )
    
    (var-set next-policy-id (+ policy-id u1))
    (var-set total-premium-pool (+ (var-get total-premium-pool) premium-cost))
    
    (ok policy-id)
  )
)

(define-public (trigger-containment-emergency (field-id uint))
  (let (
    (field-data (unwrap! (map-get? containment-fields { field-id: field-id }) ERR_FIELD_NOT_FOUND))
  )
    (asserts! (is-eq (get owner field-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status field-data) "CRITICAL") ERR_CONTAINMENT_BREACH)
    
    (map-set containment-fields
      { field-id: field-id }
      (merge field-data {
        status: "EMERGENCY",
        breach-count: (+ (get breach-count field-data) u1)
      })
    )
    
    (var-set containment-breach-count (+ (var-get containment-breach-count) u1))
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-containment-field (field-id uint))
  (map-get? containment-fields { field-id: field-id })
)

(define-read-only (get-field-monitoring (field-id uint))
  (map-get? field-monitoring { field-id: field-id })
)

(define-read-only (get-insurance-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

(define-read-only (get-total-breach-count)
  (var-get containment-breach-count)
)

(define-read-only (get-premium-pool-balance)
  (var-get total-premium-pool)
)

(define-read-only (calculate-premium-cost (field-id uint) (coverage-amount uint))
  (match (map-get? containment-fields { field-id: field-id })
    field-data (ok (/ (* coverage-amount (get premium-multiplier field-data)) u10000))
    ERR_FIELD_NOT_FOUND
  )
)

(define-read-only (get-field-risk-assessment (field-id uint))
  (match (map-get? field-monitoring { field-id: field-id })
    monitoring-data (ok (get risk-assessment monitoring-data))
    ERR_FIELD_NOT_FOUND
  )
)
