;; title: recharge-scheduler
;; version: 1.0.0
;; summary: Blocks recovery time automatically
;; description: Schedules recovery periods based on energy levels and prevents over-scheduling

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-duration (err u202))
(define-constant err-invalid-energy (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-already-exists (err u205))
(define-constant err-overlap (err u206))
(define-constant err-past-time (err u207))
(define-constant err-not-active (err u208))

(define-constant max-energy u10000)
(define-constant min-energy u0)
(define-constant min-recovery-duration u1)
(define-constant max-recovery-duration u1000)
(define-constant energy-restore-rate u10)
(define-constant auto-schedule-threshold u3000)

;; Data Variables
(define-data-var total-schedules uint u0)
(define-data-var total-users-registered uint u0)
(define-data-var total-recovery-time uint u0)

;; Data Maps

;; User energy state
(define-map user-energy-state
  principal
  {
    current-energy: uint,
    max-capacity: uint,
    last-updated: uint,
    auto-schedule-enabled: bool,
    total-recoveries: uint,
    total-recovery-duration: uint
  }
)

;; Recovery schedule entries
(define-map recovery-schedules
  { user: principal, schedule-id: uint }
  {
    start-time: uint,
    end-time: uint,
    duration: uint,
    recovery-type: (string-ascii 30),
    energy-to-restore: uint,
    is-active: bool,
    is-completed: bool,
    created-at: uint
  }
)

;; User schedule counter
(define-map user-schedule-count
  principal
  uint
)

;; Time block reservations
(define-map time-blocks
  { user: principal, block-time: uint }
  {
    is-blocked: bool,
    schedule-id: uint,
    block-type: (string-ascii 20)
  }
)

;; Recovery preferences
(define-map user-preferences
  principal
  {
    preferred-recovery-duration: uint,
    min-energy-trigger: uint,
    notification-enabled: bool,
    auto-extend-recovery: bool
  }
)

;; Public Functions

;; Initialize user in recharge scheduler
(define-public (initialize-user (initial-energy uint) (max-capacity uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? user-energy-state caller)) err-already-exists)
    (asserts! (and (>= initial-energy min-energy) (<= initial-energy max-energy)) err-invalid-energy)
    (asserts! (and (>= max-capacity initial-energy) (<= max-capacity max-energy)) err-invalid-energy)
    
    (map-set user-energy-state
      caller
      {
        current-energy: initial-energy,
        max-capacity: max-capacity,
        last-updated: stacks-block-height,
        auto-schedule-enabled: true,
        total-recoveries: u0,
        total-recovery-duration: u0
      }
    )
    (map-set user-schedule-count caller u0)
    (map-set user-preferences
      caller
      {
        preferred-recovery-duration: u50,
        min-energy-trigger: auto-schedule-threshold,
        notification-enabled: true,
        auto-extend-recovery: false
      }
    )
    (var-set total-users-registered (+ (var-get total-users-registered) u1))
    (ok true)
  )
)

;; Schedule a recovery period
(define-public (schedule-recovery (start-time uint) (duration uint) (recovery-type (string-ascii 30)))
  (let
    (
      (caller tx-sender)
      (state (unwrap! (map-get? user-energy-state caller) err-not-found))
      (schedule-count (default-to u0 (map-get? user-schedule-count caller)))
      (end-time (+ start-time duration))
      (energy-to-restore (* duration energy-restore-rate))
    )
    (asserts! (>= start-time stacks-block-height) err-past-time)
    (asserts! (and (>= duration min-recovery-duration) (<= duration max-recovery-duration)) err-invalid-duration)
    (asserts! (is-none (map-get? time-blocks { user: caller, block-time: start-time })) err-overlap)
    
    ;; Create schedule entry
    (map-set recovery-schedules
      { user: caller, schedule-id: schedule-count }
      {
        start-time: start-time,
        end-time: end-time,
        duration: duration,
        recovery-type: recovery-type,
        energy-to-restore: energy-to-restore,
        is-active: true,
        is-completed: false,
        created-at: stacks-block-height
      }
    )
    
    ;; Block time
    (map-set time-blocks
      { user: caller, block-time: start-time }
      {
        is-blocked: true,
        schedule-id: schedule-count,
        block-type: "RECOVERY"
      }
    )
    
    (map-set user-schedule-count caller (+ schedule-count u1))
    (var-set total-schedules (+ (var-get total-schedules) u1))
    (var-set total-recovery-time (+ (var-get total-recovery-time) duration))
    
    (ok schedule-count)
  )
)

;; Cancel a recovery schedule
(define-public (cancel-recovery (schedule-id uint))
  (let
    (
      (caller tx-sender)
      (schedule (unwrap! (map-get? recovery-schedules { user: caller, schedule-id: schedule-id }) err-not-found))
    )
    (asserts! (get is-active schedule) err-not-active)
    (asserts! (not (get is-completed schedule)) err-not-active)
    
    (map-set recovery-schedules
      { user: caller, schedule-id: schedule-id }
      (merge schedule { is-active: false })
    )
    
    ;; Unblock time
    (map-delete time-blocks { user: caller, block-time: (get start-time schedule) })
    
    (ok true)
  )
)

;; Complete a recovery session
(define-public (complete-recovery (schedule-id uint))
  (let
    (
      (caller tx-sender)
      (schedule (unwrap! (map-get? recovery-schedules { user: caller, schedule-id: schedule-id }) err-not-found))
      (state (unwrap! (map-get? user-energy-state caller) err-not-found))
      (current-energy (get current-energy state))
      (max-capacity (get max-capacity state))
      (energy-gain (get energy-to-restore schedule))
      (new-energy (if (<= (+ current-energy energy-gain) max-capacity) (+ current-energy energy-gain) max-capacity))
    )
    (asserts! (get is-active schedule) err-not-active)
    (asserts! (not (get is-completed schedule)) err-not-active)
    (asserts! (>= stacks-block-height (get end-time schedule)) err-past-time)
    
    ;; Update schedule
    (map-set recovery-schedules
      { user: caller, schedule-id: schedule-id }
      (merge schedule { is-completed: true, is-active: false })
    )
    
    ;; Update energy state
    (map-set user-energy-state
      caller
      (merge state {
        current-energy: new-energy,
        last-updated: stacks-block-height,
        total-recoveries: (+ (get total-recoveries state) u1),
        total-recovery-duration: (+ (get total-recovery-duration state) (get duration schedule))
      })
    )
    
    (ok new-energy)
  )
)

;; Update energy level manually
(define-public (update-energy-level (new-energy uint))
  (let
    (
      (caller tx-sender)
      (state (unwrap! (map-get? user-energy-state caller) err-not-found))
    )
    (asserts! (<= new-energy (get max-capacity state)) err-invalid-energy)
    (map-set user-energy-state
      caller
      (merge state { current-energy: new-energy, last-updated: stacks-block-height })
    )
    
    ;; Check if auto-schedule needed
    (if (and (get auto-schedule-enabled state) (<= new-energy auto-schedule-threshold))
      (try! (auto-schedule-recovery))
      true
    )
    
    (ok new-energy)
  )
)

;; Automatically schedule recovery
(define-public (auto-schedule-recovery)
  (let
    (
      (caller tx-sender)
      (state (unwrap! (map-get? user-energy-state caller) err-not-found))
      (prefs (unwrap! (map-get? user-preferences caller) err-not-found))
      (schedule-count (default-to u0 (map-get? user-schedule-count caller)))
      (start-time (+ stacks-block-height u10))
      (duration (get preferred-recovery-duration prefs))
    )
    (asserts! (get auto-schedule-enabled state) err-unauthorized)
    
    (try! (schedule-recovery start-time duration "AUTO_SCHEDULED"))
    (ok true)
  )
)

;; Toggle auto-schedule
(define-public (toggle-auto-schedule (enabled bool))
  (let
    (
      (caller tx-sender)
      (state (unwrap! (map-get? user-energy-state caller) err-not-found))
    )
    (map-set user-energy-state
      caller
      (merge state { auto-schedule-enabled: enabled })
    )
    (ok true)
  )
)

;; Update user preferences
(define-public (update-preferences (duration uint) (energy-trigger uint) (notifications bool) (auto-extend bool))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (and (>= duration min-recovery-duration) (<= duration max-recovery-duration)) err-invalid-duration)
    (asserts! (<= energy-trigger max-energy) err-invalid-energy)
    
    (map-set user-preferences
      caller
      {
        preferred-recovery-duration: duration,
        min-energy-trigger: energy-trigger,
        notification-enabled: notifications,
        auto-extend-recovery: auto-extend
      }
    )
    (ok true)
  )
)

;; Extend recovery duration
(define-public (extend-recovery (schedule-id uint) (additional-duration uint))
  (let
    (
      (caller tx-sender)
      (schedule (unwrap! (map-get? recovery-schedules { user: caller, schedule-id: schedule-id }) err-not-found))
      (new-duration (+ (get duration schedule) additional-duration))
      (new-end-time (+ (get start-time schedule) new-duration))
      (new-energy-restore (* new-duration energy-restore-rate))
    )
    (asserts! (get is-active schedule) err-not-active)
    (asserts! (not (get is-completed schedule)) err-not-active)
    (asserts! (<= new-duration max-recovery-duration) err-invalid-duration)
    
    (map-set recovery-schedules
      { user: caller, schedule-id: schedule-id }
      (merge schedule {
        duration: new-duration,
        end-time: new-end-time,
        energy-to-restore: new-energy-restore
      })
    )
    
    (ok new-duration)
  )
)

;; Read-Only Functions

;; Get user energy state
(define-read-only (get-energy-state (user principal))
  (ok (map-get? user-energy-state user))
)

;; Get recovery schedule
(define-read-only (get-schedule (user principal) (schedule-id uint))
  (ok (map-get? recovery-schedules { user: user, schedule-id: schedule-id }))
)

;; Get all user schedules count
(define-read-only (get-user-schedule-count (user principal))
  (ok (default-to u0 (map-get? user-schedule-count user)))
)

;; Check if time is blocked
(define-read-only (is-time-blocked (user principal) (time uint))
  (ok (is-some (map-get? time-blocks { user: user, block-time: time })))
)

;; Get user preferences
(define-read-only (get-user-preferences (user principal))
  (ok (map-get? user-preferences user))
)

;; Get active schedules
(define-read-only (get-active-schedules-count (user principal))
  (let
    (
      (user-schedules (default-to u0 (map-get? user-schedule-count user)))
    )
    (ok user-schedules)
  )
)

;; Calculate recommended recovery duration
(define-read-only (calculate-recommended-recovery (user principal))
  (match (map-get? user-energy-state user)
    state
      (let
        (
          (current-energy (get current-energy state))
          (max-capacity (get max-capacity state))
          (energy-deficit (- max-capacity current-energy))
          (recommended-duration (/ energy-deficit energy-restore-rate))
        )
        (ok {
          recommended-duration: recommended-duration,
          energy-deficit: energy-deficit,
          estimated-full-recovery: (+ stacks-block-height recommended-duration)
        })
      )
    err-not-found
  )
)

;; Get global statistics
(define-read-only (get-global-statistics)
  (ok {
    total-schedules: (var-get total-schedules),
    total-users: (var-get total-users-registered),
    total-recovery-time: (var-get total-recovery-time)
  })
)

;; Check recovery eligibility
(define-read-only (check-recovery-eligibility (user principal))
  (match (map-get? user-energy-state user)
    state
      (ok {
        is-eligible: (< (get current-energy state) auto-schedule-threshold),
        current-energy: (get current-energy state),
        auto-enabled: (get auto-schedule-enabled state)
      })
    err-not-found
  )
)
