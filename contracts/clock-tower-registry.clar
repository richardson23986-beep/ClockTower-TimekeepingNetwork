;; title: clock-tower-registry
;; version: 1.0.0
;; summary: Clock tower registration and management system
;; description: Catalog clock towers with mechanical status, chiming schedules, and historical significance

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant ERR_NOT_AUTHORIZED u1001)
(define-constant ERR_TOWER_NOT_FOUND u1002)
(define-constant ERR_TOWER_ALREADY_EXISTS u1003)
(define-constant ERR_INVALID_INPUT u1004)
(define-constant ERR_INSUFFICIENT_FUNDS u1005)
(define-constant ERR_OPERATION_FAILED u1006)

(define-constant CONTRACT_OWNER tx-sender)

;; Tower status constants
(define-constant STATUS_OPERATIONAL u1)
(define-constant STATUS_MAINTENANCE u2)
(define-constant STATUS_INACTIVE u3)
(define-constant STATUS_HISTORIC u4)

;; data vars
;;
(define-data-var tower-count uint u0)
(define-data-var registry-fee uint u1000000) ;; 1 STX in microSTX
(define-data-var contract-balance uint u0)

;; data maps
;;
(define-map towers
  uint ;; tower-id
  {
    name: (string-ascii 100),
    location: (string-ascii 200),
    latitude: int,
    longitude: int,
    height-meters: uint,
    construction-year: uint,
    architect: (string-ascii 100),
    owner: principal,
    status: uint,
    clock-mechanism: (string-ascii 50),
    chiming-schedule: (string-ascii 200),
    bells-count: uint,
    last-maintenance: uint,
    historical-significance: (string-ascii 500),
    preservation-status: (string-ascii 50),
    public-access: bool,
    visitor-hours: (string-ascii 100),
    registration-block: uint,
    verified: bool
  }
)

(define-map tower-owners
  principal ;; owner
  (list 20 uint) ;; tower-ids owned
)

(define-map location-index
  (string-ascii 200) ;; location
  (list 10 uint) ;; tower-ids at location
)

(define-map verification-queue
  uint ;; tower-id
  {
    submitted-by: principal,
    submitted-at: uint,
    verification-fee-paid: uint,
    status: (string-ascii 20)
  }
)

;; public functions
;;

;; Register a new clock tower
(define-public (register-tower 
  (name (string-ascii 100))
  (location (string-ascii 200))
  (latitude int)
  (longitude int)
  (height-meters uint)
  (construction-year uint)
  (architect (string-ascii 100))
  (clock-mechanism (string-ascii 50))
  (chiming-schedule (string-ascii 200))
  (bells-count uint)
  (historical-significance (string-ascii 500))
  (preservation-status (string-ascii 50))
  (public-access bool)
  (visitor-hours (string-ascii 100))
)
  (let 
    (
      (tower-id (+ (var-get tower-count) u1))
      (current-balance (var-get contract-balance))
    )
    ;; Check if tower name already exists at location
    (asserts! (is-none (get-tower-by-location-and-name location name)) (err ERR_TOWER_ALREADY_EXISTS))
    
    ;; Validate input parameters
    (asserts! (> (len name) u0) (err ERR_INVALID_INPUT))
    (asserts! (> (len location) u0) (err ERR_INVALID_INPUT))
    (asserts! (> height-meters u0) (err ERR_INVALID_INPUT))
    (asserts! (> construction-year u1000) (err ERR_INVALID_INPUT))
    
    ;; Transfer registration fee
    (try! (stx-transfer? (var-get registry-fee) tx-sender (as-contract tx-sender)))
    
    ;; Create tower record
    (map-set towers tower-id {
      name: name,
      location: location,
      latitude: latitude,
      longitude: longitude,
      height-meters: height-meters,
      construction-year: construction-year,
      architect: architect,
      owner: tx-sender,
      status: STATUS_OPERATIONAL,
      clock-mechanism: clock-mechanism,
      chiming-schedule: chiming-schedule,
      bells-count: bells-count,
      last-maintenance: stacks-block-height,
      historical-significance: historical-significance,
      preservation-status: preservation-status,
      public-access: public-access,
      visitor-hours: visitor-hours,
      registration-block: stacks-block-height,
      verified: false
    })
    
    ;; Update tower count
    (var-set tower-count tower-id)
    
    ;; Add to verification queue
    (map-set verification-queue tower-id {
      submitted-by: tx-sender,
      submitted-at: stacks-block-height,
      verification-fee-paid: (var-get registry-fee),
      status: "pending"
    })
    
    ;; Update contract balance
    (var-set contract-balance (+ current-balance (var-get registry-fee)))
    
    ;; Update owner's tower list
    (try! (add-tower-to-owner tx-sender tower-id))
    
    ;; Update location index
    (try! (add-tower-to-location location tower-id))
    
    (ok tower-id)
  )
)

;; Update tower information (only by owner)
(define-public (update-tower-info
  (tower-id uint)
  (name (string-ascii 100))
  (chiming-schedule (string-ascii 200))
  (public-access bool)
  (visitor-hours (string-ascii 100))
  (historical-significance (string-ascii 500))
)
  (let 
    (
      (tower-data (unwrap! (map-get? towers tower-id) (err ERR_TOWER_NOT_FOUND)))
    )
    ;; Check if caller is the tower owner
    (asserts! (is-eq tx-sender (get owner tower-data)) (err ERR_NOT_AUTHORIZED))
    
    ;; Update tower information
    (map-set towers tower-id (merge tower-data {
      name: name,
      chiming-schedule: chiming-schedule,
      public-access: public-access,
      visitor-hours: visitor-hours,
      historical-significance: historical-significance
    }))
    
    (ok true)
  )
)

;; Update tower status
(define-public (update-tower-status (tower-id uint) (new-status uint))
  (let 
    (
      (tower-data (unwrap! (map-get? towers tower-id) (err ERR_TOWER_NOT_FOUND)))
    )
    ;; Check if caller is the tower owner
    (asserts! (is-eq tx-sender (get owner tower-data)) (err ERR_NOT_AUTHORIZED))
    
    ;; Validate status
    (asserts! (<= new-status STATUS_HISTORIC) (err ERR_INVALID_INPUT))
    (asserts! (>= new-status STATUS_OPERATIONAL) (err ERR_INVALID_INPUT))
    
    ;; Update status
    (map-set towers tower-id (merge tower-data {
      status: new-status
    }))
    
    (ok true)
  )
)

;; Verify tower (admin only)
(define-public (verify-tower (tower-id uint))
  (let 
    (
      (tower-data (unwrap! (map-get? towers tower-id) (err ERR_TOWER_NOT_FOUND)))
      (queue-data (unwrap! (map-get? verification-queue tower-id) (err ERR_TOWER_NOT_FOUND)))
    )
    ;; Check if caller is authorized (contract owner)
    (asserts! (is-eq tx-sender CONTRACT_OWNER) (err ERR_NOT_AUTHORIZED))
    
    ;; Update tower as verified
    (map-set towers tower-id (merge tower-data {
      verified: true
    }))
    
    ;; Update verification queue
    (map-set verification-queue tower-id (merge queue-data {
      status: "verified"
    }))
    
    (ok true)
  )
)

;; Transfer tower ownership
(define-public (transfer-ownership (tower-id uint) (new-owner principal))
  (let 
    (
      (tower-data (unwrap! (map-get? towers tower-id) (err ERR_TOWER_NOT_FOUND)))
    )
    ;; Check if caller is the current owner
    (asserts! (is-eq tx-sender (get owner tower-data)) (err ERR_NOT_AUTHORIZED))
    
    ;; Update tower owner
    (map-set towers tower-id (merge tower-data {
      owner: new-owner
    }))
    
    ;; Update ownership maps
    (unwrap-panic (remove-tower-from-owner tx-sender tower-id))
    (unwrap-panic (add-tower-to-owner new-owner tower-id))
    
    (ok true)
  )
)

;; read only functions
;;

;; Get tower information
(define-read-only (get-tower-info (tower-id uint))
  (map-get? towers tower-id)
)

;; Get tower count
(define-read-only (get-tower-count)
  (var-get tower-count)
)

;; Get towers by owner
(define-read-only (get-towers-by-owner (owner principal))
  (default-to (list) (map-get? tower-owners owner))
)

;; Get towers by location
(define-read-only (get-towers-by-location (location (string-ascii 200)))
  (default-to (list) (map-get? location-index location))
)

;; Get tower verification status
(define-read-only (get-verification-status (tower-id uint))
  (map-get? verification-queue tower-id)
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

;; Get registry fee
(define-read-only (get-registry-fee)
  (var-get registry-fee)
)

;; Check if tower is verified
(define-read-only (is-tower-verified (tower-id uint))
  (match (map-get? towers tower-id)
    tower-data (get verified tower-data)
    false
  )
)

;; private functions
;;

;; Add tower to owner's list
(define-private (add-tower-to-owner (owner principal) (tower-id uint))
  (let 
    (
      (current-list (default-to (list) (map-get? tower-owners owner)))
    )
    (map-set tower-owners owner (unwrap! (as-max-len? (append current-list tower-id) u20) (err ERR_OPERATION_FAILED)))
    (ok true)
  )
)

;; Remove tower from owner's list
(define-private (remove-tower-from-owner (owner principal) (tower-id uint))
  (begin
    (var-set current-tower-to-remove tower-id)
    (let 
      (
        (current-list (default-to (list) (map-get? tower-owners owner)))
        (filtered-list (filter is-not-target-tower current-list))
      )
      (map-set tower-owners owner filtered-list)
      (ok true)
    )
  )
)

;; Helper function for filtering
(define-private (is-not-target-tower (id uint))
  (not (is-eq id (var-get current-tower-to-remove)))
)

;; Temporary variable for filtering
(define-data-var current-tower-to-remove uint u0)

;; Add tower to location index
(define-private (add-tower-to-location (location (string-ascii 200)) (tower-id uint))
  (let 
    (
      (current-list (default-to (list) (map-get? location-index location)))
    )
    (map-set location-index location (unwrap! (as-max-len? (append current-list tower-id) u10) (err ERR_OPERATION_FAILED)))
    (ok true)
  )
)

;; Get tower by location and name (helper function)
(define-private (get-tower-by-location-and-name (location (string-ascii 200)) (name (string-ascii 100)))
  (let 
    (
      (towers-at-location (default-to (list) (map-get? location-index location)))
    )
    (fold check-tower-name-match towers-at-location none)
  )
)

;; Helper function to check tower name match
(define-private (check-tower-name-match (tower-id uint) (prev-result (optional uint)))
  (match prev-result
    found-id (some found-id)
    (match (map-get? towers tower-id)
      tower-data (if (is-eq (get name tower-data) (get name tower-data)) (some tower-id) none)
      none
    )
  )
)
