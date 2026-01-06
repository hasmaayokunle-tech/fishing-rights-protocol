;; Fishing Rights Management Protocol
;; Manages fishing zones, permits, quotas, and cooperative governance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-zone-full (err u105))
(define-constant err-quota-exceeded (err u106))
(define-constant err-permit-expired (err u107))
(define-constant err-permit-inactive (err u108))
(define-constant err-zone-inactive (err u109))
(define-constant err-not-member (err u110))
(define-constant err-insufficient-balance (err u111))

;; Data Variables
(define-data-var zone-nonce uint u0)
(define-data-var permit-nonce uint u0)
(define-data-var catch-record-nonce uint u0)
(define-data-var cooperative-nonce uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Fishing Zone Registry
(define-map zones
  { zone-id: uint }
  {
    name: (string-ascii 50),
    coordinates: (string-ascii 100),
    max-capacity: uint,
    current-permits: uint,
    species-allowed: (string-ascii 200),
    season-start: uint,
    season-end: uint,
    is-active: bool,
    created-at: uint,
    admin: principal
  }
)

;; Permit Ledger
(define-map permits
  { permit-id: uint }
  {
    owner: principal,
    zone-id: uint,
    quota-kg: uint,
    quota-used: uint,
    valid-from: uint,
    valid-until: uint,
    is-active: bool,
    cooperative-id: (optional uint),
    issued-at: uint,
    transferred-count: uint
  }
)

;; Catch Records
(define-map catch-records
  { record-id: uint }
  {
    permit-id: uint,
    fisher: principal,
    amount-kg: uint,
    species: (string-ascii 50),
    zone-id: uint,
    timestamp: uint,
    verified: bool
  }
)

;; Cooperatives
(define-map cooperatives
  { cooperative-id: uint }
  {
    name: (string-ascii 100),
    registration-number: (string-ascii 50),
    admin: principal,
    total-quota-allocated: uint,
    member-count: uint,
    is-active: bool,
    created-at: uint
  }
)

;; Cooperative Membership
(define-map cooperative-members
  { cooperative-id: uint, member: principal }
  {
    joined-at: uint,
    role: (string-ascii 20),
    is-active: bool
  }
)

;; Fisher Profiles
(define-map fisher-profiles
  { fisher: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    total-catch: uint,
    active-permits: uint,
    registered-at: uint,
    is-verified: bool
  }
)

;; Permit Ownership Index
(define-map fisher-permits
  { fisher: principal, permit-id: uint }
  { owned: bool }
)

;; Zone Administrators
(define-map zone-admins
  { admin: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-zone (zone-id uint))
  (map-get? zones { zone-id: zone-id })
)

(define-read-only (get-permit (permit-id uint))
  (map-get? permits { permit-id: permit-id })
)

(define-read-only (get-catch-record (record-id uint))
  (map-get? catch-records { record-id: record-id })
)

(define-read-only (get-cooperative (cooperative-id uint))
  (map-get? cooperatives { cooperative-id: cooperative-id })
)

(define-read-only (get-fisher-profile (fisher principal))
  (map-get? fisher-profiles { fisher: fisher })
)

(define-read-only (is-cooperative-member (cooperative-id uint) (member principal))
  (match (map-get? cooperative-members { cooperative-id: cooperative-id, member: member })
    membership (get is-active membership)
    false
  )
)

(define-read-only (owns-permit (fisher principal) (permit-id uint))
  (default-to false (get owned (map-get? fisher-permits { fisher: fisher, permit-id: permit-id })))
)

(define-read-only (get-zone-availability (zone-id uint))
  (match (map-get? zones { zone-id: zone-id })
    zone (ok {
      available-slots: (- (get max-capacity zone) (get current-permits zone)),
      is-full: (>= (get current-permits zone) (get max-capacity zone)),
      current-permits: (get current-permits zone),
      max-capacity: (get max-capacity zone)
    })
    err-not-found
  )
)

(define-read-only (get-permit-quota-status (permit-id uint))
  (match (map-get? permits { permit-id: permit-id })
    permit (ok {
      quota-total: (get quota-kg permit),
      quota-used: (get quota-used permit),
      quota-remaining: (- (get quota-kg permit) (get quota-used permit)),
      percentage-used: (/ (* (get quota-used permit) u100) (get quota-kg permit))
    })
    err-not-found
  )
)

(define-read-only (is-zone-admin (admin principal))
  (or
    (is-eq admin contract-owner)
    (default-to false (get authorized (map-get? zone-admins { admin: admin })))
  )
)

(define-read-only (get-contract-stats)
  (ok {
    total-zones: (var-get zone-nonce),
    total-permits: (var-get permit-nonce),
    total-catch-records: (var-get catch-record-nonce),
    total-cooperatives: (var-get cooperative-nonce),
    is-paused: (var-get contract-paused)
  })
)

;; Public functions

;; Zone Management

(define-public (create-zone (name (string-ascii 50)) (coordinates (string-ascii 100)) 
                           (max-capacity uint) (species-allowed (string-ascii 200))
                           (season-start uint) (season-end uint))
  (let
    (
      (zone-id (+ (var-get zone-nonce) u1))
    )
    (asserts! (not (var-get contract-paused)) (err u112))
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    (asserts! (> max-capacity u0) err-invalid-params)
    (asserts! (< season-start season-end) err-invalid-params)
    
    (map-set zones
      { zone-id: zone-id }
      {
        name: name,
        coordinates: coordinates,
        max-capacity: max-capacity,
        current-permits: u0,
        species-allowed: species-allowed,
        season-start: season-start,
        season-end: season-end,
        is-active: true,
        created-at: stacks-block-height,
        admin: tx-sender
      }
    )
    
    (var-set zone-nonce zone-id)
    (ok zone-id)
  )
)

(define-public (update-zone-capacity (zone-id uint) (new-capacity uint))
  (let
    (
      (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
    )
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    (asserts! (>= new-capacity (get current-permits zone)) err-invalid-params)
    
    (map-set zones
      { zone-id: zone-id }
      (merge zone { max-capacity: new-capacity })
    )
    (ok true)
  )
)

(define-public (toggle-zone-status (zone-id uint))
  (let
    (
      (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
    )
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    
    (map-set zones
      { zone-id: zone-id }
      (merge zone { is-active: (not (get is-active zone)) })
    )
    (ok (not (get is-active zone)))
  )
)

;; Cooperative Management

(define-public (register-cooperative (name (string-ascii 100)) (registration-number (string-ascii 50)))
  (let
    (
      (cooperative-id (+ (var-get cooperative-nonce) u1))
    )
    (asserts! (not (var-get contract-paused)) (err u112))
    
    (map-set cooperatives
      { cooperative-id: cooperative-id }
      {
        name: name,
        registration-number: registration-number,
        admin: tx-sender,
        total-quota-allocated: u0,
        member-count: u0,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    
    (var-set cooperative-nonce cooperative-id)
    (ok cooperative-id)
  )
)

(define-public (add-cooperative-member (cooperative-id uint) (member principal) (role (string-ascii 20)))
  (let
    (
      (cooperative (unwrap! (map-get? cooperatives { cooperative-id: cooperative-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get admin cooperative)) err-unauthorized)
    (asserts! (get is-active cooperative) err-zone-inactive)
    
    (map-set cooperative-members
      { cooperative-id: cooperative-id, member: member }
      {
        joined-at: stacks-block-height,
        role: role,
        is-active: true
      }
    )
    
    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative { member-count: (+ (get member-count cooperative) u1) })
    )
    
    (ok true)
  )
)

(define-public (remove-cooperative-member (cooperative-id uint) (member principal))
  (let
    (
      (cooperative (unwrap! (map-get? cooperatives { cooperative-id: cooperative-id }) err-not-found))
      (membership (unwrap! (map-get? cooperative-members { cooperative-id: cooperative-id, member: member }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get admin cooperative)) err-unauthorized)
    
    (map-set cooperative-members
      { cooperative-id: cooperative-id, member: member }
      (merge membership { is-active: false })
    )
    
    (map-set cooperatives
      { cooperative-id: cooperative-id }
      (merge cooperative { member-count: (- (get member-count cooperative) u1) })
    )
    
    (ok true)
  )
)

;; Fisher Management

(define-public (register-fisher (name (string-ascii 100)) (license-number (string-ascii 50)))
  (begin
    (asserts! (not (var-get contract-paused)) (err u112))
    (asserts! (is-none (map-get? fisher-profiles { fisher: tx-sender })) err-already-exists)
    
    (map-set fisher-profiles
      { fisher: tx-sender }
      {
        name: name,
        license-number: license-number,
        total-catch: u0,
        active-permits: u0,
        registered-at: stacks-block-height,
        is-verified: false
      }
    )
    (ok true)
  )
)

(define-public (verify-fisher (fisher principal))
  (let
    (
      (profile (unwrap! (map-get? fisher-profiles { fisher: fisher }) err-not-found))
    )
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    
    (map-set fisher-profiles
      { fisher: fisher }
      (merge profile { is-verified: true })
    )
    (ok true)
  )
)

;; Permit Management

(define-public (issue-permit (fisher principal) (zone-id uint) (quota-kg uint) 
                            (valid-from uint) (valid-until uint) (cooperative-id (optional uint)))
  (let
    (
      (zone (unwrap! (map-get? zones { zone-id: zone-id }) err-not-found))
      (fisher-profile (unwrap! (map-get? fisher-profiles { fisher: fisher }) err-not-found))
      (permit-id (+ (var-get permit-nonce) u1))
    )
    (asserts! (not (var-get contract-paused)) (err u112))
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    (asserts! (get is-active zone) err-zone-inactive)
    (asserts! (get is-verified fisher-profile) err-unauthorized)
    (asserts! (< (get current-permits zone) (get max-capacity zone)) err-zone-full)
    (asserts! (> quota-kg u0) err-invalid-params)
    (asserts! (< valid-from valid-until) err-invalid-params)
    
    ;; Verify cooperative membership if cooperative-id provided
    (if (is-some cooperative-id)
      (asserts! (is-cooperative-member (unwrap-panic cooperative-id) fisher) err-not-member)
      true
    )
    
    (map-set permits
      { permit-id: permit-id }
      {
        owner: fisher,
        zone-id: zone-id,
        quota-kg: quota-kg,
        quota-used: u0,
        valid-from: valid-from,
        valid-until: valid-until,
        is-active: true,
        cooperative-id: cooperative-id,
        issued-at: stacks-block-height,
        transferred-count: u0
      }
    )
    
    (map-set fisher-permits
      { fisher: fisher, permit-id: permit-id }
      { owned: true }
    )
    
    (map-set zones
      { zone-id: zone-id }
      (merge zone { current-permits: (+ (get current-permits zone) u1) })
    )
    
    (map-set fisher-profiles
      { fisher: fisher }
      (merge fisher-profile { active-permits: (+ (get active-permits fisher-profile) u1) })
    )
    
    (var-set permit-nonce permit-id)
    (ok permit-id)
  )
)

(define-public (transfer-permit (permit-id uint) (new-owner principal))
  (let
    (
      (permit (unwrap! (map-get? permits { permit-id: permit-id }) err-not-found))
      (old-profile (unwrap! (map-get? fisher-profiles { fisher: tx-sender }) err-not-found))
      (new-profile (unwrap! (map-get? fisher-profiles { fisher: new-owner }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner permit)) err-unauthorized)
    (asserts! (get is-active permit) err-permit-inactive)
    (asserts! (get is-verified new-profile) err-unauthorized)
    
    ;; Check cooperative membership if applicable
    (if (is-some (get cooperative-id permit))
      (asserts! (is-cooperative-member (unwrap-panic (get cooperative-id permit)) new-owner) err-not-member)
      true
    )
    
    (map-set fisher-permits
      { fisher: tx-sender, permit-id: permit-id }
      { owned: false }
    )
    
    (map-set fisher-permits
      { fisher: new-owner, permit-id: permit-id }
      { owned: true }
    )
    
    (map-set permits
      { permit-id: permit-id }
      (merge permit { 
        owner: new-owner,
        transferred-count: (+ (get transferred-count permit) u1)
      })
    )
    
    (map-set fisher-profiles
      { fisher: tx-sender }
      (merge old-profile { active-permits: (- (get active-permits old-profile) u1) })
    )
    
    (map-set fisher-profiles
      { fisher: new-owner }
      (merge new-profile { active-permits: (+ (get active-permits new-profile) u1) })
    )
    
    (ok true)
  )
)

(define-public (revoke-permit (permit-id uint))
  (let
    (
      (permit (unwrap! (map-get? permits { permit-id: permit-id }) err-not-found))
      (zone (unwrap! (map-get? zones { zone-id: (get zone-id permit) }) err-not-found))
      (fisher-profile (unwrap! (map-get? fisher-profiles { fisher: (get owner permit) }) err-not-found))
    )
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    (asserts! (get is-active permit) err-permit-inactive)
    
    (map-set permits
      { permit-id: permit-id }
      (merge permit { is-active: false })
    )
    
    (map-set zones
      { zone-id: (get zone-id permit) }
      (merge zone { current-permits: (- (get current-permits zone) u1) })
    )
    
    (map-set fisher-profiles
      { fisher: (get owner permit) }
      (merge fisher-profile { active-permits: (- (get active-permits fisher-profile) u1) })
    )
    
    (ok true)
  )
)

;; Catch Recording

(define-public (record-catch (permit-id uint) (amount-kg uint) (species (string-ascii 50)))
  (let
    (
      (permit (unwrap! (map-get? permits { permit-id: permit-id }) err-not-found))
      (zone (unwrap! (map-get? zones { zone-id: (get zone-id permit) }) err-not-found))
      (fisher-profile (unwrap! (map-get? fisher-profiles { fisher: tx-sender }) err-not-found))
      (record-id (+ (var-get catch-record-nonce) u1))
      (new-quota-used (+ (get quota-used permit) amount-kg))
    )
    (asserts! (not (var-get contract-paused)) (err u112))
    (asserts! (is-eq tx-sender (get owner permit)) err-unauthorized)
    (asserts! (get is-active permit) err-permit-inactive)
    (asserts! (get is-active zone) err-zone-inactive)
    (asserts! (<= stacks-block-height (get valid-until permit)) err-permit-expired)
    (asserts! (>= stacks-block-height (get valid-from permit)) err-permit-inactive)
    (asserts! (<= new-quota-used (get quota-kg permit)) err-quota-exceeded)
    (asserts! (> amount-kg u0) err-invalid-params)
    
    (map-set catch-records
      { record-id: record-id }
      {
        permit-id: permit-id,
        fisher: tx-sender,
        amount-kg: amount-kg,
        species: species,
        zone-id: (get zone-id permit),
        timestamp: stacks-block-height,
        verified: false
      }
    )
    
    (map-set permits
      { permit-id: permit-id }
      (merge permit { quota-used: new-quota-used })
    )
    
    (map-set fisher-profiles
      { fisher: tx-sender }
      (merge fisher-profile { total-catch: (+ (get total-catch fisher-profile) amount-kg) })
    )
    
    (var-set catch-record-nonce record-id)
    (ok record-id)
  )
)

(define-public (verify-catch-record (record-id uint))
  (let
    (
      (record (unwrap! (map-get? catch-records { record-id: record-id }) err-not-found))
    )
    (asserts! (is-zone-admin tx-sender) err-unauthorized)
    
    (map-set catch-records
      { record-id: record-id }
      (merge record { verified: true })
    )
    (ok true)
  )
)

;; Administrative Functions

(define-public (authorize-zone-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set zone-admins { admin: admin } { authorized: true })
    (ok true)
  )
)

(define-public (revoke-zone-admin (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set zone-admins { admin: admin } { authorized: false })
    (ok true)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; title: fishing-rights-manager
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

