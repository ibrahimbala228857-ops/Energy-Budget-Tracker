;; title: depletion-predictor
;; version: 1.0.0
;; summary: Warns when overcommitted based on historical drain
;; description: Tracks energy expenditure, analyzes patterns, and predicts depletion

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-energy (err u102))
(define-constant err-invalid-threshold (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-task-type (err u106))

(define-constant max-energy u10000)
(define-constant min-energy u0)
(define-constant default-warning-threshold u2000)
(define-constant critical-threshold u500)

;; Data Variables
(define-data-var total-users uint u0)
(define-data-var total-tasks-tracked uint u0)
(define-data-var global-average-drain uint u0)

;; Data Maps

;; User energy profile
(define-map user-profiles
  principal
  {
    current-energy: uint,
    max-capacity: uint,
    warning-threshold: uint,
    is-active: bool,
    total-tasks: uint,
    total-drain: uint,
    joined-at: uint
  }
)

;; Task type definitions with average energy cost
(define-map task-types
  { user: principal, task-name: (string-ascii 50) }
  {
    average-cost: uint,
    total-executions: uint,
    last-updated: uint
  }
)

;; Historical energy records
(define-map energy-history
  { user: principal, record-id: uint }
  {
    energy-before: uint,
    energy-after: uint,
    task-type: (string-ascii 50),
    drain-amount: uint,
    timestamp: uint
  }
)

;; User record counter
(define-map user-record-count
  principal
  uint
)

;; Depletion warnings
(define-map active-warnings
  principal
  {
    warning-level: (string-ascii 20),
    predicted-depletion-time: uint,
    current-commitment-load: uint,
    recommendation: (string-ascii 100),
    issued-at: uint
  }
)

;; Public Functions

;; Initialize user profile
(define-public (register-user (initial-capacity uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? user-profiles caller)) err-already-exists)
    (asserts! (and (>= initial-capacity min-energy) (<= initial-capacity max-energy)) err-invalid-energy)
    (map-set user-profiles
      caller
      {
        current-energy: initial-capacity,
        max-capacity: initial-capacity,
        warning-threshold: default-warning-threshold,
        is-active: true,
        total-tasks: u0,
        total-drain: u0,
        joined-at: stacks-block-height
      }
    )
    (map-set user-record-count caller u0)
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

;; Track energy expenditure for a task
(define-public (track-energy (task-name (string-ascii 50)) (energy-cost uint))
  (let
    (
      (caller tx-sender)
      (profile (unwrap! (map-get? user-profiles caller) err-not-found))
      (current-energy (get current-energy profile))
      (record-count (default-to u0 (map-get? user-record-count caller)))
      (new-energy (if (>= current-energy energy-cost) (- current-energy energy-cost) u0))
    )
    (asserts! (get is-active profile) err-unauthorized)
    (asserts! (<= energy-cost max-energy) err-invalid-energy)
    
    ;; Update user profile
    (map-set user-profiles
      caller
      (merge profile {
        current-energy: new-energy,
        total-tasks: (+ (get total-tasks profile) u1),
        total-drain: (+ (get total-drain profile) energy-cost)
      })
    )
    
    ;; Record history
    (map-set energy-history
      { user: caller, record-id: record-count }
      {
        energy-before: current-energy,
        energy-after: new-energy,
        task-type: task-name,
        drain-amount: energy-cost,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update task type statistics
    (match (map-get? task-types { user: caller, task-name: task-name })
      task-data
        (map-set task-types
          { user: caller, task-name: task-name }
          {
            average-cost: (/ (+ (* (get average-cost task-data) (get total-executions task-data)) energy-cost) (+ (get total-executions task-data) u1)),
            total-executions: (+ (get total-executions task-data) u1),
            last-updated: stacks-block-height
          }
        )
      (map-set task-types
        { user: caller, task-name: task-name }
        {
          average-cost: energy-cost,
          total-executions: u1,
          last-updated: stacks-block-height
        }
      )
    )
    
    (map-set user-record-count caller (+ record-count u1))
    (var-set total-tasks-tracked (+ (var-get total-tasks-tracked) u1))
    
    ;; Check if warning needed
    (if (<= new-energy (get warning-threshold profile))
      (try! (issue-warning caller new-energy))
      true
    )
    
    (ok new-energy)
  )
)

;; Restore energy
(define-public (restore-energy (amount uint))
  (let
    (
      (caller tx-sender)
      (profile (unwrap! (map-get? user-profiles caller) err-not-found))
      (current-energy (get current-energy profile))
      (max-capacity (get max-capacity profile))
      (new-energy (if (<= (+ current-energy amount) max-capacity) (+ current-energy amount) max-capacity))
    )
    (asserts! (get is-active profile) err-unauthorized)
    (map-set user-profiles
      caller
      (merge profile { current-energy: new-energy })
    )
    (ok new-energy)
  )
)

;; Set custom warning threshold
(define-public (set-warning-threshold (threshold uint))
  (let
    (
      (caller tx-sender)
      (profile (unwrap! (map-get? user-profiles caller) err-not-found))
    )
    (asserts! (<= threshold (get max-capacity profile)) err-invalid-threshold)
    (map-set user-profiles
      caller
      (merge profile { warning-threshold: threshold })
    )
    (ok true)
  )
)

;; Issue depletion warning
(define-private (issue-warning (user principal) (current-energy uint))
  (let
    (
      (profile (unwrap! (map-get? user-profiles user) err-not-found))
      (warning-level (if (<= current-energy critical-threshold) "CRITICAL" "WARNING"))
      (avg-drain (if (> (get total-tasks profile) u0) (/ (get total-drain profile) (get total-tasks profile)) u0))
      (predicted-time (if (> avg-drain u0) (/ current-energy avg-drain) u0))
    )
    (map-set active-warnings
      user
      {
        warning-level: warning-level,
        predicted-depletion-time: predicted-time,
        current-commitment-load: (get total-tasks profile),
        recommendation: "Schedule recovery time immediately",
        issued-at: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Clear warning
(define-public (clear-warning)
  (begin
    (map-delete active-warnings tx-sender)
    (ok true)
  )
)

;; Deactivate user profile
(define-public (deactivate-profile)
  (let
    (
      (caller tx-sender)
      (profile (unwrap! (map-get? user-profiles caller) err-not-found))
    )
    (map-set user-profiles
      caller
      (merge profile { is-active: false })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-profiles user))
)

;; Get energy status
(define-read-only (get-energy-status (user principal))
  (match (map-get? user-profiles user)
    profile
      (ok {
        current-energy: (get current-energy profile),
        max-capacity: (get max-capacity profile),
        percentage: (/ (* (get current-energy profile) u100) (get max-capacity profile)),
        is-low: (<= (get current-energy profile) (get warning-threshold profile))
      })
    err-not-found
  )
)

;; Get task statistics
(define-read-only (get-task-stats (user principal) (task-name (string-ascii 50)))
  (ok (map-get? task-types { user: user, task-name: task-name }))
)

;; Get historical record
(define-read-only (get-history-record (user principal) (record-id uint))
  (ok (map-get? energy-history { user: user, record-id: record-id }))
)

;; Get active warning
(define-read-only (get-active-warning (user principal))
  (ok (map-get? active-warnings user))
)

;; Get user record count
(define-read-only (get-record-count (user principal))
  (ok (default-to u0 (map-get? user-record-count user)))
)

;; Predict depletion
(define-read-only (predict-depletion (user principal) (planned-tasks uint))
  (match (map-get? user-profiles user)
    profile
      (let
        (
          (current-energy (get current-energy profile))
          (avg-drain (if (> (get total-tasks profile) u0) (/ (get total-drain profile) (get total-tasks profile)) u0))
          (predicted-drain (* avg-drain planned-tasks))
          (remaining-energy (if (>= current-energy predicted-drain) (- current-energy predicted-drain) u0))
        )
        (ok {
          will-deplete: (< remaining-energy critical-threshold),
          remaining-energy: remaining-energy,
          predicted-drain: predicted-drain,
          tasks-until-critical: (if (> avg-drain u0) (/ (- current-energy critical-threshold) avg-drain) u0)
        })
      )
    err-not-found
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-users: (var-get total-users),
    total-tasks: (var-get total-tasks-tracked),
    average-drain: (var-get global-average-drain)
  })
)
