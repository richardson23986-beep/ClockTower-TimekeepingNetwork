;; title: mechanical-maintenance-monitor
;; version: 1.0.0
;; summary: Mechanical maintenance tracking and monitoring system
;; description: Track clockwork functionality, weather protection, and coordinate mechanical repairs

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant ERR_NOT_AUTHORIZED u2001)
(define-constant ERR_TOWER_NOT_FOUND u2002)
(define-constant ERR_RECORD_NOT_FOUND u2003)
(define-constant ERR_INVALID_INPUT u2004)
(define-constant ERR_ALREADY_EXISTS u2005)
(define-constant ERR_OPERATION_FAILED u2006)
(define-constant ERR_INSUFFICIENT_FUNDS u2007)

(define-constant CONTRACT_OWNER tx-sender)

;; Maintenance types
(define-constant MAINTENANCE_ROUTINE u1)
(define-constant MAINTENANCE_REPAIR u2)
(define-constant MAINTENANCE_EMERGENCY u3)
(define-constant MAINTENANCE_OVERHAUL u4)

;; Component status
(define-constant STATUS_EXCELLENT u1)
(define-constant STATUS_GOOD u2)
(define-constant STATUS_FAIR u3)
(define-constant STATUS_POOR u4)
(define-constant STATUS_CRITICAL u5)

;; Priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_URGENT u4)

;; data vars
;;
(define-data-var maintenance-record-count uint u0)
(define-data-var component-count uint u0)
(define-data-var technician-count uint u0)
(define-data-var inspection-fee uint u500000) ;; 0.5 STX
(define-data-var emergency-threshold uint u30) ;; days

;; data maps
;;
(define-map maintenance-records
  uint ;; record-id
  {
    tower-id: uint,
    technician: principal,
    maintenance-type: uint,
    date-scheduled: uint,
    date-completed: uint,
    duration-hours: uint,
    components-serviced: (list 10 uint),
    description: (string-ascii 500),
    cost-stx: uint,
    weather-conditions: (string-ascii 100),
    priority: uint,
    status: (string-ascii 20),
    certification-required: bool,
    warranty-period-days: uint,
    next-service-due: uint,
    photos-hash: (string-ascii 64),
    completion-notes: (string-ascii 500)
  }
)

(define-map tower-components
  { tower-id: uint, component-id: uint }
  {
    name: (string-ascii 100),
    type: (string-ascii 50),
    manufacturer: (string-ascii 100),
    installation-date: uint,
    last-service: uint,
    condition-status: uint,
    replacement-due: uint,
    maintenance-interval-days: uint,
    serial-number: (string-ascii 50),
    warranty-expiry: uint,
    critical-component: bool,
    service-history: (list 20 uint), ;; maintenance record IDs
    estimated-lifespan-years: uint,
    current-age-years: uint
  }
)

(define-map certified-technicians
  principal ;; technician address
  {
    name: (string-ascii 100),
    certification-level: uint,
    certifications: (list 5 (string-ascii 50)),
    experience-years: uint,
    specializations: (list 5 (string-ascii 50)),
    contact-info: (string-ascii 200),
    active: bool,
    rating: uint, ;; 1-100 scale
    completed-jobs: uint,
    certification-expiry: uint,
    insurance-verified: bool,
    emergency-available: bool
  }
)

(define-map tower-maintenance-schedule
  uint ;; tower-id
  {
    last-routine-maintenance: uint,
    next-routine-due: uint,
    last-emergency-check: uint,
    overhaul-due: uint,
    seasonal-prep-spring: uint,
    seasonal-prep-winter: uint,
    inspection-frequency-days: uint,
    maintenance-contract-active: bool,
    assigned-technician: (optional principal),
    emergency-contact: principal,
    maintenance-budget-stx: uint,
    maintenance-history: (list 50 uint) ;; record IDs
  }
)

(define-map weather-protection-status
  uint ;; tower-id
  {
    weatherproofing-last-updated: uint,
    lightning-protection-status: uint,
    moisture-protection-status: uint,
    temperature-monitoring: bool,
    weather-station-connected: bool,
    automatic-shutdown-enabled: bool,
    last-weather-damage: uint,
    protective-coating-due: uint,
    drainage-system-status: uint,
    wind-resistance-rating: uint
  }
)

;; public functions
;;

;; Register a certified technician
(define-public (register-technician 
  (name (string-ascii 100))
  (certification-level uint)
  (certifications (list 5 (string-ascii 50)))
  (experience-years uint)
  (specializations (list 5 (string-ascii 50)))
  (contact-info (string-ascii 200))
  (certification-expiry uint)
  (insurance-verified bool)
  (emergency-available bool)
)
  (begin
    ;; Validate input
    (asserts! (> (len name) u0) (err ERR_INVALID_INPUT))
    (asserts! (and (>= certification-level u1) (<= certification-level u5)) (err ERR_INVALID_INPUT))
    (asserts! (> experience-years u0) (err ERR_INVALID_INPUT))
    
    ;; Check if already registered
    (asserts! (is-none (map-get? certified-technicians tx-sender)) (err ERR_ALREADY_EXISTS))
    
    ;; Register technician
    (map-set certified-technicians tx-sender {
      name: name,
      certification-level: certification-level,
      certifications: certifications,
      experience-years: experience-years,
      specializations: specializations,
      contact-info: contact-info,
      active: true,
      rating: u75, ;; Default rating
      completed-jobs: u0,
      certification-expiry: certification-expiry,
      insurance-verified: insurance-verified,
      emergency-available: emergency-available
    })
    
    (var-set technician-count (+ (var-get technician-count) u1))
    (ok true)
  )
)

;; Schedule maintenance for a tower
(define-public (schedule-maintenance
  (tower-id uint)
  (technician principal)
  (maintenance-type uint)
  (date-scheduled uint)
  (duration-hours uint)
  (components-to-service (list 10 uint))
  (description (string-ascii 500))
  (estimated-cost-stx uint)
  (priority uint)
  (certification-required bool)
)
  (let 
    (
      (record-id (+ (var-get maintenance-record-count) u1))
      (technician-data (unwrap! (map-get? certified-technicians technician) (err ERR_NOT_AUTHORIZED)))
    )
    ;; Validate inputs
    (asserts! (> tower-id u0) (err ERR_INVALID_INPUT))
    (asserts! (and (>= maintenance-type MAINTENANCE_ROUTINE) (<= maintenance-type MAINTENANCE_OVERHAUL)) (err ERR_INVALID_INPUT))
    (asserts! (and (>= priority PRIORITY_LOW) (<= priority PRIORITY_URGENT)) (err ERR_INVALID_INPUT))
    (asserts! (> duration-hours u0) (err ERR_INVALID_INPUT))
    
    ;; Check technician is active
    (asserts! (get active technician-data) (err ERR_NOT_AUTHORIZED))
    
    ;; Check certification requirements
    (asserts! (or (not certification-required) 
                  (>= (get certification-level technician-data) u3)) (err ERR_NOT_AUTHORIZED))
    
    ;; Create maintenance record
    (map-set maintenance-records record-id {
      tower-id: tower-id,
      technician: technician,
      maintenance-type: maintenance-type,
      date-scheduled: date-scheduled,
      date-completed: u0,
      duration-hours: duration-hours,
      components-serviced: components-to-service,
      description: description,
      cost-stx: estimated-cost-stx,
      weather-conditions: "",
      priority: priority,
      status: "scheduled",
      certification-required: certification-required,
      warranty-period-days: u365,
      next-service-due: u0,
      photos-hash: "",
      completion-notes: ""
    })
    
    ;; Update record count
    (var-set maintenance-record-count record-id)
    
    ;; Update tower maintenance schedule
    (try! (update-tower-schedule tower-id record-id))
    
    (ok record-id)
  )
)

;; Complete maintenance work
(define-public (complete-maintenance
  (record-id uint)
  (date-completed uint)
  (actual-duration-hours uint)
  (actual-cost-stx uint)
  (weather-conditions (string-ascii 100))
  (completion-notes (string-ascii 500))
  (photos-hash (string-ascii 64))
  (next-service-due uint)
)
  (let 
    (
      (record-data (unwrap! (map-get? maintenance-records record-id) (err ERR_RECORD_NOT_FOUND)))
    )
    ;; Check if caller is the assigned technician
    (asserts! (is-eq tx-sender (get technician record-data)) (err ERR_NOT_AUTHORIZED))
    
    ;; Check if maintenance is not already completed
    (asserts! (is-eq (get status record-data) "scheduled") (err ERR_OPERATION_FAILED))
    
    ;; Update maintenance record
    (map-set maintenance-records record-id (merge record-data {
      date-completed: date-completed,
      duration-hours: actual-duration-hours,
      cost-stx: actual-cost-stx,
      weather-conditions: weather-conditions,
      status: "completed",
      next-service-due: next-service-due,
      photos-hash: photos-hash,
      completion-notes: completion-notes
    }))
    
    ;; Update technician stats
    (try! (update-technician-stats (get technician record-data)))
    
    ;; Update component service history
    (try! (update-components-service-history (get components-serviced record-data) record-id))
    
    (ok true)
  )
)

;; Add tower component
(define-public (add-tower-component
  (tower-id uint)
  (name (string-ascii 100))
  (component-type (string-ascii 50))
  (manufacturer (string-ascii 100))
  (installation-date uint)
  (maintenance-interval-days uint)
  (serial-number (string-ascii 50))
  (warranty-expiry uint)
  (critical-component bool)
  (estimated-lifespan-years uint)
)
  (let 
    (
      (component-id (+ (var-get component-count) u1))
      (current-age (/ (- stacks-block-height installation-date) u144)) ;; Approximate days
    )
    ;; Validate inputs
    (asserts! (> tower-id u0) (err ERR_INVALID_INPUT))
    (asserts! (> (len name) u0) (err ERR_INVALID_INPUT))
    (asserts! (> maintenance-interval-days u0) (err ERR_INVALID_INPUT))
    
    ;; Create component record
    (map-set tower-components { tower-id: tower-id, component-id: component-id } {
      name: name,
      type: component-type,
      manufacturer: manufacturer,
      installation-date: installation-date,
      last-service: u0,
      condition-status: STATUS_EXCELLENT,
      replacement-due: (+ stacks-block-height (* maintenance-interval-days estimated-lifespan-years u144)),
      maintenance-interval-days: maintenance-interval-days,
      serial-number: serial-number,
      warranty-expiry: warranty-expiry,
      critical-component: critical-component,
      service-history: (list),
      estimated-lifespan-years: estimated-lifespan-years,
      current-age-years: (/ current-age u365)
    })
    
    (var-set component-count component-id)
    (ok component-id)
  )
)

;; Update component condition
(define-public (update-component-condition (tower-id uint) (component-id uint) (new-status uint))
  (let 
    (
      (component-key { tower-id: tower-id, component-id: component-id })
      (component-data (unwrap! (map-get? tower-components component-key) (err ERR_RECORD_NOT_FOUND)))
    )
    ;; Validate status
    (asserts! (and (>= new-status STATUS_EXCELLENT) (<= new-status STATUS_CRITICAL)) (err ERR_INVALID_INPUT))
    
    ;; Update component
    (map-set tower-components component-key (merge component-data {
      condition-status: new-status
    }))
    
    (ok true)
  )
)

;; Initialize tower maintenance schedule
(define-public (initialize-tower-schedule
  (tower-id uint)
  (inspection-frequency-days uint)
  (emergency-contact principal)
  (maintenance-budget-stx uint)
)
  (begin
    ;; Check if schedule already exists
    (asserts! (is-none (map-get? tower-maintenance-schedule tower-id)) (err ERR_ALREADY_EXISTS))
    
    ;; Create schedule
    (map-set tower-maintenance-schedule tower-id {
      last-routine-maintenance: u0,
      next-routine-due: (+ stacks-block-height (* inspection-frequency-days u144)),
      last-emergency-check: u0,
      overhaul-due: (+ stacks-block-height (* u365 u5 u144)), ;; 5 years
      seasonal-prep-spring: u0,
      seasonal-prep-winter: u0,
      inspection-frequency-days: inspection-frequency-days,
      maintenance-contract-active: true,
      assigned-technician: none,
      emergency-contact: emergency-contact,
      maintenance-budget-stx: maintenance-budget-stx,
      maintenance-history: (list)
    })
    
    ;; Initialize weather protection status
    (map-set weather-protection-status tower-id {
      weatherproofing-last-updated: u0,
      lightning-protection-status: STATUS_GOOD,
      moisture-protection-status: STATUS_GOOD,
      temperature-monitoring: false,
      weather-station-connected: false,
      automatic-shutdown-enabled: false,
      last-weather-damage: u0,
      protective-coating-due: (+ stacks-block-height (* u365 u2 u144)), ;; 2 years
      drainage-system-status: STATUS_GOOD,
      wind-resistance-rating: u8
    })
    
    (ok true)
  )
)

;; read only functions
;;

;; Get maintenance record
(define-read-only (get-maintenance-record (record-id uint))
  (map-get? maintenance-records record-id)
)

;; Get tower component info
(define-read-only (get-component-info (tower-id uint) (component-id uint))
  (map-get? tower-components { tower-id: tower-id, component-id: component-id })
)

;; Get technician info
(define-read-only (get-technician-info (technician principal))
  (map-get? certified-technicians technician)
)

;; Get tower maintenance schedule
(define-read-only (get-tower-schedule (tower-id uint))
  (map-get? tower-maintenance-schedule tower-id)
)

;; Get weather protection status
(define-read-only (get-weather-protection-status (tower-id uint))
  (map-get? weather-protection-status tower-id)
)

;; Get maintenance record count
(define-read-only (get-maintenance-record-count)
  (var-get maintenance-record-count)
)

;; Get technician count
(define-read-only (get-technician-count)
  (var-get technician-count)
)

;; Get component count
(define-read-only (get-component-count)
  (var-get component-count)
)

;; Check if maintenance is overdue
(define-read-only (is-maintenance-overdue (tower-id uint))
  (match (map-get? tower-maintenance-schedule tower-id)
    schedule-data (< (get next-routine-due schedule-data) stacks-block-height)
    false
  )
)

;; private functions
;;

;; Update technician statistics
(define-private (update-technician-stats (technician principal))
  (match (map-get? certified-technicians technician)
    tech-data (begin
      (map-set certified-technicians technician (merge tech-data {
        completed-jobs: (+ (get completed-jobs tech-data) u1)
      }))
      (ok true)
    )
    (err ERR_RECORD_NOT_FOUND)
  )
)

;; Update tower maintenance schedule
(define-private (update-tower-schedule (tower-id uint) (record-id uint))
  (match (map-get? tower-maintenance-schedule tower-id)
    schedule-data (begin
      (let 
        (
          (updated-history (unwrap! (as-max-len? (append (get maintenance-history schedule-data) record-id) u50) (err ERR_OPERATION_FAILED)))
        )
        (map-set tower-maintenance-schedule tower-id (merge schedule-data {
          maintenance-history: updated-history
        }))
        (ok true)
      )
    )
    (err ERR_RECORD_NOT_FOUND)
  )
)

;; Update components service history
(define-private (update-components-service-history (components (list 10 uint)) (record-id uint))
  (fold update-single-component-history components (ok true))
)

;; Update single component service history
(define-private (update-single-component-history (component-id uint) (prev-result (response bool uint)))
  (match prev-result
    success-val (ok true) ;; For now, just return success
    error-val (err error-val)
  )
)
