;; Transplant Matching System Smart Contract
;; Matches bioprinted organs with patients requiring transplants, coordinates surgical scheduling,
;; tracks transplant outcomes, prevents organ rejection, and optimizes patient-organ compatibility

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-status (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-invalid-parameters (err u205))
(define-constant err-compatibility-too-low (err u206))
(define-constant err-organ-not-ready (err u207))
(define-constant err-patient-not-eligible (err u208))

;; Data Variables
(define-data-var next-patient-id uint u1)
(define-data-var next-match-id uint u1)
(define-data-var next-surgery-id uint u1)
(define-data-var total-successful-transplants uint u0)
(define-data-var total-rejected-transplants uint u0)

;; Data Maps
(define-map patients
    uint
    {
        patient-identifier: (string-ascii 50),
        organ-needed: (string-ascii 30),
        blood-type: (string-ascii 5),
        hla-typing: (string-ascii 100),
        medical-urgency: uint,
        registration-date: uint,
        eligibility-status: (string-ascii 20),
        medical-history: (string-ascii 300),
        authorized-doctors: (list 3 principal),
        active: bool
    }
)

(define-map organ-matches
    uint
    {
        patient-id: uint,
        organ-bioprint-id: uint,
        compatibility-score: uint,
        rejection-risk: uint,
        match-timestamp: uint,
        surgical-priority: uint,
        surgeon-assigned: (optional principal),
        facility-assigned: (optional principal),
        status: (string-ascii 20),
        verification-completed: bool
    }
)

(define-map surgical-schedules
    uint
    {
        match-id: uint,
        surgery-date: uint,
        estimated-duration: uint,
        surgical-team: (list 5 principal),
        facility: principal,
        pre-op-status: (string-ascii 20),
        post-op-monitoring: bool,
        emergency-priority: bool,
        created-at: uint
    }
)

(define-map transplant-outcomes
    uint ;; surgery-id
    {
        patient-id: uint,
        organ-bioprint-id: uint,
        surgery-success: bool,
        rejection-incidents: uint,
        recovery-timeline: uint,
        complications: (string-ascii 200),
        immunosuppression-protocol: (string-ascii 100),
        followup-appointments: uint,
        outcome-recorded: uint,
        final-status: (string-ascii 30)
    }
)

(define-map compatibility-assessments
    { patient-id: uint, organ-bioprint-id: uint }
    {
        blood-type-match: bool,
        hla-compatibility: uint,
        tissue-compatibility: uint,
        size-compatibility: uint,
        age-factor: uint,
        overall-score: uint,
        rejection-probability: uint,
        assessment-date: uint,
        assessed-by: principal
    }
)

(define-map authorized-surgeons
    principal
    {
        surgeon-name: (string-ascii 100),
        specialization: (string-ascii 50),
        certification-level: uint,
        transplant-experience: uint,
        success-rate: uint,
        active: bool,
        last-surgery: (optional uint)
    }
)

(define-map medical-facilities
    principal
    {
        facility-name: (string-ascii 100),
        transplant-capacity: uint,
        equipment-rating: uint,
        certification-status: (string-ascii 20),
        available-slots: uint,
        success-rate: uint,
        location: (string-ascii 50)
    }
)

;; Public Functions

;; Register patient for transplant
(define-public (register-patient
    (patient-identifier (string-ascii 50))
    (organ-needed (string-ascii 30))
    (blood-type (string-ascii 5))
    (hla-typing (string-ascii 100))
    (medical-urgency uint)
    (medical-history (string-ascii 300))
    (authorized-doctors (list 3 principal))
    )
    (let
        (
            (patient-id (var-get next-patient-id))
        )
        (asserts! (and (>= medical-urgency u1) (<= medical-urgency u10)) err-invalid-parameters)
        
        (map-set patients patient-id
            {
                patient-identifier: patient-identifier,
                organ-needed: organ-needed,
                blood-type: blood-type,
                hla-typing: hla-typing,
                medical-urgency: medical-urgency,
                registration-date: block-height,
                eligibility-status: "pending-review",
                medical-history: medical-history,
                authorized-doctors: authorized-doctors,
                active: true
            }
        )
        
        (var-set next-patient-id (+ patient-id u1))
        (ok patient-id)
    )
)

;; Update patient eligibility status
(define-public (update-patient-eligibility
    (patient-id uint)
    (eligibility-status (string-ascii 20))
    )
    (let
        (
            (patient-data (unwrap! (map-get? patients patient-id) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner)
                      (is-some (index-of? (get authorized-doctors patient-data) tx-sender)))
                  err-unauthorized)
        
        (map-set patients patient-id
            (merge patient-data { eligibility-status: eligibility-status })
        )
        
        (ok true)
    )
)

;; Assess organ-patient compatibility
(define-public (assess-compatibility
    (patient-id uint)
    (organ-bioprint-id uint)
    (blood-type-match bool)
    (hla-compatibility uint)
    (tissue-compatibility uint)
    (size-compatibility uint)
    (age-factor uint)
    )
    (let
        (
            (patient-data (unwrap! (map-get? patients patient-id) err-not-found))
            (overall-score (/ (+ hla-compatibility tissue-compatibility size-compatibility age-factor) u4))
            (rejection-risk (if blood-type-match (- u100 overall-score) u90))
        )
        (asserts! (or (is-eq tx-sender contract-owner)
                      (is-some (index-of? (get authorized-doctors patient-data) tx-sender)))
                  err-unauthorized)
        
        (map-set compatibility-assessments { patient-id: patient-id, organ-bioprint-id: organ-bioprint-id }
            {
                blood-type-match: blood-type-match,
                hla-compatibility: hla-compatibility,
                tissue-compatibility: tissue-compatibility,
                size-compatibility: size-compatibility,
                age-factor: age-factor,
                overall-score: overall-score,
                rejection-probability: rejection-risk,
                assessment-date: block-height,
                assessed-by: tx-sender
            }
        )
        
        (ok overall-score)
    )
)

;; Match organ with patient
(define-public (match-organ-patient
    (patient-id uint)
    (organ-bioprint-id uint)
    (compatibility-score uint)
    (rejection-risk uint)
    (surgical-priority uint)
    )
    (let
        (
            (patient-data (unwrap! (map-get? patients patient-id) err-not-found))
            (match-id (var-get next-match-id))
        )
        (asserts! (>= compatibility-score u70) err-compatibility-too-low)
        (asserts! (is-eq (get eligibility-status patient-data) "eligible") err-patient-not-eligible)
        (asserts! (or (is-eq tx-sender contract-owner)
                      (is-some (index-of? (get authorized-doctors patient-data) tx-sender)))
                  err-unauthorized)
        
        (map-set organ-matches match-id
            {
                patient-id: patient-id,
                organ-bioprint-id: organ-bioprint-id,
                compatibility-score: compatibility-score,
                rejection-risk: rejection-risk,
                match-timestamp: block-height,
                surgical-priority: surgical-priority,
                surgeon-assigned: none,
                facility-assigned: none,
                status: "matched",
                verification-completed: false
            }
        )
        
        (var-set next-match-id (+ match-id u1))
        (ok match-id)
    )
)

;; Assign surgical team and facility
(define-public (assign-surgical-resources
    (match-id uint)
    (surgeon principal)
    (facility principal)
    )
    (let
        (
            (match-data (unwrap! (map-get? organ-matches match-id) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? authorized-surgeons surgeon)) err-not-found)
        (asserts! (is-some (map-get? medical-facilities facility)) err-not-found)
        
        (map-set organ-matches match-id
            (merge match-data {
                surgeon-assigned: (some surgeon),
                facility-assigned: (some facility),
                status: "resources-assigned"
            })
        )
        
        (ok true)
    )
)

;; Schedule surgery
(define-public (schedule-surgery
    (match-id uint)
    (surgery-date uint)
    (estimated-duration uint)
    (surgical-team (list 5 principal))
    (emergency-priority bool)
    )
    (let
        (
            (match-data (unwrap! (map-get? organ-matches match-id) err-not-found))
            (surgery-id (var-get next-surgery-id))
            (facility (unwrap! (get facility-assigned match-data) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= surgery-date block-height) err-invalid-parameters)
        
        (map-set surgical-schedules surgery-id
            {
                match-id: match-id,
                surgery-date: surgery-date,
                estimated-duration: estimated-duration,
                surgical-team: surgical-team,
                facility: facility,
                pre-op-status: "scheduled",
                post-op-monitoring: false,
                emergency-priority: emergency-priority,
                created-at: block-height
            }
        )
        
        ;; Update match status
        (map-set organ-matches match-id
            (merge match-data { status: "surgery-scheduled" })
        )
        
        (var-set next-surgery-id (+ surgery-id u1))
        (ok surgery-id)
    )
)

;; Record transplant outcome
(define-public (record-transplant-outcome
    (surgery-id uint)
    (surgery-success bool)
    (rejection-incidents uint)
    (recovery-timeline uint)
    (complications (string-ascii 200))
    (immunosuppression-protocol (string-ascii 100))
    (followup-appointments uint)
    (final-status (string-ascii 30))
    )
    (let
        (
            (surgery-data (unwrap! (map-get? surgical-schedules surgery-id) err-not-found))
            (match-data (unwrap! (map-get? organ-matches (get match-id surgery-data)) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set transplant-outcomes surgery-id
            {
                patient-id: (get patient-id match-data),
                organ-bioprint-id: (get organ-bioprint-id match-data),
                surgery-success: surgery-success,
                rejection-incidents: rejection-incidents,
                recovery-timeline: recovery-timeline,
                complications: complications,
                immunosuppression-protocol: immunosuppression-protocol,
                followup-appointments: followup-appointments,
                outcome-recorded: block-height,
                final-status: final-status
            }
        )
        
        ;; Update statistics
        (if surgery-success
            (var-set total-successful-transplants (+ (var-get total-successful-transplants) u1))
            (var-set total-rejected-transplants (+ (var-get total-rejected-transplants) u1))
        )
        
        ;; Update surgery status
        (map-set surgical-schedules surgery-id
            (merge surgery-data { post-op-monitoring: true })
        )
        
        (ok true)
    )
)

;; Register authorized surgeon
(define-public (register-surgeon
    (surgeon principal)
    (surgeon-name (string-ascii 100))
    (specialization (string-ascii 50))
    (certification-level uint)
    (transplant-experience uint)
    (success-rate uint)
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set authorized-surgeons surgeon
            {
                surgeon-name: surgeon-name,
                specialization: specialization,
                certification-level: certification-level,
                transplant-experience: transplant-experience,
                success-rate: success-rate,
                active: true,
                last-surgery: none
            }
        )
        
        (ok true)
    )
)

;; Register medical facility
(define-public (register-medical-facility
    (facility principal)
    (facility-name (string-ascii 100))
    (transplant-capacity uint)
    (equipment-rating uint)
    (location (string-ascii 50))
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set medical-facilities facility
            {
                facility-name: facility-name,
                transplant-capacity: transplant-capacity,
                equipment-rating: equipment-rating,
                certification-status: "certified",
                available-slots: transplant-capacity,
                success-rate: u0,
                location: location
            }
        )
        
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-patient-info (patient-id uint))
    (map-get? patients patient-id)
)

(define-read-only (get-organ-match (match-id uint))
    (map-get? organ-matches match-id)
)

(define-read-only (get-surgical-schedule (surgery-id uint))
    (map-get? surgical-schedules surgery-id)
)

(define-read-only (get-transplant-outcome (surgery-id uint))
    (map-get? transplant-outcomes surgery-id)
)

(define-read-only (get-compatibility-assessment (patient-id uint) (organ-bioprint-id uint))
    (map-get? compatibility-assessments { patient-id: patient-id, organ-bioprint-id: organ-bioprint-id })
)

(define-read-only (get-surgeon-info (surgeon principal))
    (map-get? authorized-surgeons surgeon)
)

(define-read-only (get-facility-info (facility principal))
    (map-get? medical-facilities facility)
)

(define-read-only (get-transplant-statistics)
    {
        total-successful: (var-get total-successful-transplants),
        total-rejected: (var-get total-rejected-transplants),
        success-rate: (if (> (+ (var-get total-successful-transplants) (var-get total-rejected-transplants)) u0)
                         (/ (* (var-get total-successful-transplants) u100)
                            (+ (var-get total-successful-transplants) (var-get total-rejected-transplants)))
                         u0),
        total-patients: (- (var-get next-patient-id) u1),
        total-matches: (- (var-get next-match-id) u1)
    }
)

(define-read-only (is-patient-eligible (patient-id uint))
    (match (map-get? patients patient-id)
        patient-data (is-eq (get eligibility-status patient-data) "eligible")
        false
    )
)

(define-read-only (get-rejection-risk (patient-id uint) (organ-bioprint-id uint))
    (match (map-get? compatibility-assessments { patient-id: patient-id, organ-bioprint-id: organ-bioprint-id })
        assessment-data (get rejection-probability assessment-data)
        u100
    )
)

(define-read-only (is-surgery-scheduled (match-id uint))
    (match (map-get? organ-matches match-id)
        match-data (is-eq (get status match-data) "surgery-scheduled")
        false
    )
)


;; title: transplant-matching-system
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

