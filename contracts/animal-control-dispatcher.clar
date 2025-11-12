;; Animal Control Dispatcher Contract
;; Dispatch field officers, track animal impounds, investigate bite cases, coordinate quarantine, and facilitate adoptions

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-INCIDENT (err u101))
(define-constant ERR-OFFICER-NOT-FOUND (err u102))
(define-constant ERR-ANIMAL-NOT-FOUND (err u103))
(define-constant ERR-CASE-NOT-FOUND (err u104))
(define-constant ERR-INVALID-STATUS (err u105))
(define-constant ERR-ALREADY-ASSIGNED (err u106))
(define-constant ERR-NOT-AVAILABLE (err u107))
(define-constant ERR-ADOPTION-NOT-ALLOWED (err u108))

;; Priority levels
(define-constant PRIORITY-EMERGENCY u1)
(define-constant PRIORITY-HIGH u2)
(define-constant PRIORITY-ROUTINE u3)

;; Incident status
(define-constant STATUS-PENDING u1)
(define-constant STATUS-DISPATCHED u2)
(define-constant STATUS-IN-PROGRESS u3)
(define-constant STATUS-RESOLVED u4)
(define-constant STATUS-CLOSED u5)

;; Animal status
(define-constant ANIMAL-IMPOUNDED u1)
(define-constant ANIMAL-QUARANTINE u2)
(define-constant ANIMAL-AVAILABLE u3)
(define-constant ANIMAL-ADOPTED u4)
(define-constant ANIMAL-RELEASED u5)
(define-constant ANIMAL-EUTHANIZED u6)

;; Investigation status
(define-constant INVESTIGATION-OPEN u1)
(define-constant INVESTIGATION-ACTIVE u2)
(define-constant INVESTIGATION-CLOSED u3)

;; Data Variables
(define-data-var incident-counter uint u0)
(define-data-var animal-counter uint u0)
(define-data-var case-counter uint u0)
(define-data-var adoption-counter uint u0)
(define-data-var quarantine-duration uint u10) ;; 10 days standard

;; Data Maps

;; Field officers
(define-map officers
  { officer-id: principal }
  {
    name: (string-ascii 50),
    badge-number: (string-ascii 20),
    active: bool,
    available: bool,
    current-location: (string-ascii 100),
    registered-at: uint
  }
)

;; Incident dispatch
(define-map incidents
  { incident-id: uint }
  {
    incident-type: (string-ascii 50),
    location: (string-ascii 100),
    description: (string-ascii 500),
    priority: uint,
    assigned-officer: (optional principal),
    dispatch-time: (optional uint),
    arrival-time: (optional uint),
    completion-time: (optional uint),
    status: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Animal impound records
(define-map animals
  { animal-id: uint }
  {
    species: (string-ascii 30),
    breed: (string-ascii 50),
    color: (string-ascii 30),
    size: (string-ascii 20),
    age-estimate: (string-ascii 20),
    gender: (string-ascii 10),
    microchip: (optional (string-ascii 30)),
    intake-officer: principal,
    intake-date: uint,
    health-status: (string-ascii 100),
    behavior-notes: (string-ascii 200),
    status: uint,
    incident-id: (optional uint)
  }
)

;; Bite investigation cases
(define-map bite-cases
  { case-id: uint }
  {
    animal-id: uint,
    incident-date: uint,
    victim-hash: (buff 32),
    animal-owner: (optional principal),
    bite-location: (string-ascii 100),
    severity: (string-ascii 20),
    investigation-status: uint,
    rabies-vaccination-current: bool,
    quarantine-required: bool,
    investigating-officer: principal,
    case-notes: (string-ascii 500),
    opened-at: uint,
    closed-at: (optional uint)
  }
)

;; Quarantine records
(define-map quarantines
  { animal-id: uint }
  {
    start-date: uint,
    end-date: uint,
    location: (string-ascii 100),
    daily-observations: (string-ascii 500),
    veterinarian: (optional principal),
    release-approved: bool,
    disposition: (optional (string-ascii 50)),
    case-id: uint
  }
)

;; Adoption records
(define-map adoptions
  { adoption-id: uint }
  {
    animal-id: uint,
    adopter: principal,
    adopter-info-hash: (buff 32),
    screening-passed: bool,
    adoption-fee: uint,
    adoption-date: uint,
    follow-up-date: (optional uint),
    agreement-hash: (buff 32),
    approved-by: principal
  }
)

;; Response metrics
(define-map response-times
  { incident-id: uint }
  {
    dispatch-to-arrival: (optional uint),
    arrival-to-completion: (optional uint),
    total-response-time: (optional uint)
  }
)

;; Read-only functions

(define-read-only (get-officer (officer-id principal))
  (map-get? officers { officer-id: officer-id })
)

(define-read-only (get-incident (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

(define-read-only (get-animal (animal-id uint))
  (map-get? animals { animal-id: animal-id })
)

(define-read-only (get-bite-case (case-id uint))
  (map-get? bite-cases { case-id: case-id })
)

(define-read-only (get-quarantine (animal-id uint))
  (map-get? quarantines { animal-id: animal-id })
)

(define-read-only (get-adoption (adoption-id uint))
  (map-get? adoptions { adoption-id: adoption-id })
)

(define-read-only (get-response-time (incident-id uint))
  (map-get? response-times { incident-id: incident-id })
)

(define-read-only (is-officer (officer principal))
  (is-some (map-get? officers { officer-id: officer }))
)

(define-read-only (is-officer-available (officer principal))
  (default-to false (get available (map-get? officers { officer-id: officer })))
)

(define-read-only (get-incident-counter)
  (ok (var-get incident-counter))
)

(define-read-only (get-animal-counter)
  (ok (var-get animal-counter))
)

;; Public functions

;; Register field officer
(define-public (register-officer 
  (officer principal)
  (name (string-ascii 50))
  (badge-number (string-ascii 20))
  (initial-location (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set officers
      { officer-id: officer }
      {
        name: name,
        badge-number: badge-number,
        active: true,
        available: true,
        current-location: initial-location,
        registered-at: burn-block-height
      }
    ))
  )
)

;; Create incident
(define-public (create-incident
  (incident-type (string-ascii 50))
  (location (string-ascii 100))
  (description (string-ascii 500))
  (priority uint))
  (let
    (
      (new-incident-id (+ (var-get incident-counter) u1))
    )
    (asserts! (or (is-eq priority PRIORITY-EMERGENCY) (is-eq priority PRIORITY-HIGH) (is-eq priority PRIORITY-ROUTINE)) ERR-INVALID-STATUS)
    
    (map-set incidents
      { incident-id: new-incident-id }
      {
        incident-type: incident-type,
        location: location,
        description: description,
        priority: priority,
        assigned-officer: none,
        dispatch-time: none,
        arrival-time: none,
        completion-time: none,
        status: STATUS-PENDING,
        created-by: tx-sender,
        created-at: burn-block-height
      }
    )
    
    (var-set incident-counter new-incident-id)
    (ok new-incident-id)
  )
)

;; Dispatch officer to incident
(define-public (dispatch-officer (incident-id uint) (officer principal))
  (let
    (
      (incident-data (unwrap! (get-incident incident-id) ERR-INVALID-INCIDENT))
      (officer-data (unwrap! (get-officer officer) ERR-OFFICER-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (get assigned-officer incident-data)) ERR-ALREADY-ASSIGNED)
    (asserts! (get available officer-data) ERR-NOT-AVAILABLE)
    (asserts! (get active officer-data) ERR-NOT-AVAILABLE)
    
    ;; Update incident
    (map-set incidents
      { incident-id: incident-id }
      (merge incident-data {
        assigned-officer: (some officer),
        dispatch-time: (some burn-block-height),
        status: STATUS-DISPATCHED
      })
    )
    
    ;; Update officer availability
    (map-set officers
      { officer-id: officer }
      (merge officer-data { available: false })
    )
    
    ;; Initialize response metrics
    (map-set response-times
      { incident-id: incident-id }
      {
        dispatch-to-arrival: none,
        arrival-to-completion: none,
        total-response-time: none
      }
    )
    
    (ok true)
  )
)

;; Officer arrives at scene
(define-public (officer-arrival (incident-id uint))
  (let
    (
      (incident-data (unwrap! (get-incident incident-id) ERR-INVALID-INCIDENT))
      (dispatch-time (unwrap! (get dispatch-time incident-data) ERR-INVALID-STATUS))
      (metrics (unwrap! (get-response-time incident-id) ERR-INVALID-INCIDENT))
    )
    (asserts! (is-eq (some tx-sender) (get assigned-officer incident-data)) ERR-NOT-AUTHORIZED)
    
    (map-set incidents
      { incident-id: incident-id }
      (merge incident-data {
        arrival-time: (some burn-block-height),
        status: STATUS-IN-PROGRESS
      })
    )
    
    (map-set response-times
      { incident-id: incident-id }
      (merge metrics {
        dispatch-to-arrival: (some (- burn-block-height dispatch-time))
      })
    )
    
    (ok true)
  )
)

;; Complete incident
(define-public (complete-incident (incident-id uint))
  (let
    (
      (incident-data (unwrap! (get-incident incident-id) ERR-INVALID-INCIDENT))
      (arrival-time (unwrap! (get arrival-time incident-data) ERR-INVALID-STATUS))
      (metrics (unwrap! (get-response-time incident-id) ERR-INVALID-INCIDENT))
      (officer (unwrap! (get assigned-officer incident-data) ERR-OFFICER-NOT-FOUND))
      (officer-data (unwrap! (get-officer officer) ERR-OFFICER-NOT-FOUND))
    )
    (asserts! (is-eq (some tx-sender) (get assigned-officer incident-data)) ERR-NOT-AUTHORIZED)
    
    (map-set incidents
      { incident-id: incident-id }
      (merge incident-data {
        completion-time: (some burn-block-height),
        status: STATUS-RESOLVED
      })
    )
    
    (map-set response-times
      { incident-id: incident-id }
      (merge metrics {
        arrival-to-completion: (some (- burn-block-height arrival-time)),
        total-response-time: (some (- burn-block-height (unwrap! (get dispatch-time incident-data) ERR-INVALID-STATUS)))
      })
    )
    
    ;; Make officer available again
    (map-set officers
      { officer-id: officer }
      (merge officer-data { available: true })
    )
    
    (ok true)
  )
)

;; Impound animal
(define-public (impound-animal
  (species (string-ascii 30))
  (breed (string-ascii 50))
  (color (string-ascii 30))
  (size (string-ascii 20))
  (age-estimate (string-ascii 20))
  (gender (string-ascii 10))
  (microchip (optional (string-ascii 30)))
  (health-status (string-ascii 100))
  (behavior-notes (string-ascii 200))
  (incident-id (optional uint)))
  (let
    (
      (new-animal-id (+ (var-get animal-counter) u1))
    )
    (asserts! (is-officer tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set animals
      { animal-id: new-animal-id }
      {
        species: species,
        breed: breed,
        color: color,
        size: size,
        age-estimate: age-estimate,
        gender: gender,
        microchip: microchip,
        intake-officer: tx-sender,
        intake-date: burn-block-height,
        health-status: health-status,
        behavior-notes: behavior-notes,
        status: ANIMAL-IMPOUNDED,
        incident-id: incident-id
      }
    )
    
    (var-set animal-counter new-animal-id)
    (ok new-animal-id)
  )
)

;; Create bite investigation case
(define-public (create-bite-case
  (animal-id uint)
  (victim-hash (buff 32))
  (animal-owner (optional principal))
  (bite-location (string-ascii 100))
  (severity (string-ascii 20))
  (rabies-vaccination-current bool)
  (case-notes (string-ascii 500)))
  (let
    (
      (new-case-id (+ (var-get case-counter) u1))
      (animal-data (unwrap! (get-animal animal-id) ERR-ANIMAL-NOT-FOUND))
    )
    (asserts! (is-officer tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set bite-cases
      { case-id: new-case-id }
      {
        animal-id: animal-id,
        incident-date: burn-block-height,
        victim-hash: victim-hash,
        animal-owner: animal-owner,
        bite-location: bite-location,
        severity: severity,
        investigation-status: INVESTIGATION-OPEN,
        rabies-vaccination-current: rabies-vaccination-current,
        quarantine-required: (not rabies-vaccination-current),
        investigating-officer: tx-sender,
        case-notes: case-notes,
        opened-at: burn-block-height,
        closed-at: none
      }
    )
    
    (var-set case-counter new-case-id)
    
    ;; If quarantine required, initiate quarantine
    (if (not rabies-vaccination-current)
      (try! (initiate-quarantine animal-id new-case-id))
      true
    )
    
    (ok new-case-id)
  )
)

;; Initiate quarantine
(define-public (initiate-quarantine (animal-id uint) (case-id uint))
  (let
    (
      (animal-data (unwrap! (get-animal animal-id) ERR-ANIMAL-NOT-FOUND))
      (quarantine-end (+ burn-block-height (var-get quarantine-duration)))
    )
    (asserts! (is-officer tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set quarantines
      { animal-id: animal-id }
      {
        start-date: burn-block-height,
        end-date: quarantine-end,
        location: "Animal Control Facility",
        daily-observations: "",
        veterinarian: none,
        release-approved: false,
        disposition: none,
        case-id: case-id
      }
    )
    
    ;; Update animal status
    (map-set animals
      { animal-id: animal-id }
      (merge animal-data { status: ANIMAL-QUARANTINE })
    )
    
    (ok true)
  )
)

;; Update quarantine observations
(define-public (update-quarantine-observation (animal-id uint) (observations (string-ascii 500)))
  (let
    (
      (quarantine-data (unwrap! (get-quarantine animal-id) ERR-ANIMAL-NOT-FOUND))
    )
    (asserts! (is-officer tx-sender) ERR-NOT-AUTHORIZED)
    
    (ok (map-set quarantines
      { animal-id: animal-id }
      (merge quarantine-data { daily-observations: observations })
    ))
  )
)

;; Release from quarantine
(define-public (release-from-quarantine (animal-id uint) (disposition (string-ascii 50)))
  (let
    (
      (quarantine-data (unwrap! (get-quarantine animal-id) ERR-ANIMAL-NOT-FOUND))
      (animal-data (unwrap! (get-animal animal-id) ERR-ANIMAL-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (>= burn-block-height (get end-date quarantine-data)) ERR-INVALID-STATUS)
    
    (map-set quarantines
      { animal-id: animal-id }
      (merge quarantine-data {
        release-approved: true,
        disposition: (some disposition)
      })
    )
    
    (map-set animals
      { animal-id: animal-id }
      (merge animal-data { status: ANIMAL-RELEASED })
    )
    
    (ok true)
  )
)

;; Make animal available for adoption
(define-public (make-available-for-adoption (animal-id uint))
  (let
    (
      (animal-data (unwrap! (get-animal animal-id) ERR-ANIMAL-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status animal-data) ANIMAL-IMPOUNDED) ERR-ADOPTION-NOT-ALLOWED)
    
    (ok (map-set animals
      { animal-id: animal-id }
      (merge animal-data { status: ANIMAL-AVAILABLE })
    ))
  )
)

;; Process adoption
(define-public (process-adoption
  (animal-id uint)
  (adopter principal)
  (adopter-info-hash (buff 32))
  (screening-passed bool)
  (adoption-fee uint)
  (agreement-hash (buff 32)))
  (let
    (
      (new-adoption-id (+ (var-get adoption-counter) u1))
      (animal-data (unwrap! (get-animal animal-id) ERR-ANIMAL-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status animal-data) ANIMAL-AVAILABLE) ERR-ADOPTION-NOT-ALLOWED)
    (asserts! screening-passed ERR-ADOPTION-NOT-ALLOWED)
    
    (map-set adoptions
      { adoption-id: new-adoption-id }
      {
        animal-id: animal-id,
        adopter: adopter,
        adopter-info-hash: adopter-info-hash,
        screening-passed: screening-passed,
        adoption-fee: adoption-fee,
        adoption-date: burn-block-height,
        follow-up-date: none,
        agreement-hash: agreement-hash,
        approved-by: tx-sender
      }
    )
    
    (map-set animals
      { animal-id: animal-id }
      (merge animal-data { status: ANIMAL-ADOPTED })
    )
    
    (var-set adoption-counter new-adoption-id)
    (ok new-adoption-id)
  )
)

;; Update officer location
(define-public (update-officer-location (new-location (string-ascii 100)))
  (let
    (
      (officer-data (unwrap! (get-officer tx-sender) ERR-OFFICER-NOT-FOUND))
    )
    (ok (map-set officers
      { officer-id: tx-sender }
      (merge officer-data { current-location: new-location })
    ))
  )
)

;; Close bite case
(define-public (close-bite-case (case-id uint))
  (let
    (
      (case-data (unwrap! (get-bite-case case-id) ERR-CASE-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get investigating-officer case-data)) ERR-NOT-AUTHORIZED)
    
    (ok (map-set bite-cases
      { case-id: case-id }
      (merge case-data {
        investigation-status: INVESTIGATION-CLOSED,
        closed-at: (some burn-block-height)
      })
    ))
  )
)

;; title: animal-control-dispatcher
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

