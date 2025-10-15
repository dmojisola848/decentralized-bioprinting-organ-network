;; Organ Bioprinting Coordinator Smart Contract
;; Coordinates 3D bioprinting of custom organs and tissues, manages stem cell cultivation,
;; tracks printing success rates, optimizes bioprinting protocols, and ensures transplant-ready organ quality

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-status (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-parameters (err u105))
(define-constant err-insufficient-quality (err u106))

;; Data Variables
(define-data-var next-bioprint-id uint u1)
(define-data-var next-protocol-id uint u1)
(define-data-var total-successful-prints uint u0)
(define-data-var total-failed-prints uint u0)

;; Data Maps
(define-map bioprinting-processes
    uint
    {
        patient-id: (string-ascii 50),
        organ-type: (string-ascii 30),
        stem-cell-source: (string-ascii 100),
        bioprinter-id: (string-ascii 20),
        protocol-id: uint,
        status: (string-ascii 20),
        quality-score: uint,
        completion-time: (optional uint),
        created-at: uint,
        updated-at: uint,
        authorized-personnel: (list 5 principal)
    }
)

(define-map stem-cell-cultures
    (string-ascii 50) ;; culture-id
    {
        patient-id: (string-ascii 50),
        cell-type: (string-ascii 30),
        cultivation-start: uint,
        maturation-time: uint,
        viability-score: uint,
        contamination-status: bool,
        harvest-ready: bool,
        quality-metrics: (string-ascii 200)
    }
)

(define-map bioprinting-protocols
    uint
    {
        protocol-name: (string-ascii 50),
        organ-type: (string-ascii 30),
        print-duration: uint,
        layer-thickness: uint,
        temperature-range: (string-ascii 20),
        success-rate: uint,
        quality-threshold: uint,
        created-by: principal,
        validated: bool
    }
)

(define-map organ-quality-metrics
    uint ;; bioprint-id
    {
        structural-integrity: uint,
        cellular-viability: uint,
        vascular-formation: uint,
        biocompatibility: uint,
        functional-capacity: uint,
        sterility-status: bool,
        transplant-ready: bool,
        verification-timestamp: uint
    }
)

(define-map authorized-facilities
    principal
    {
        facility-name: (string-ascii 100),
        certification-level: uint,
        equipment-status: (string-ascii 20),
        active: bool,
        last-audit: uint
    }
)

(define-map bioprinter-equipment
    (string-ascii 20) ;; bioprinter-id
    {
        facility: principal,
        model: (string-ascii 30),
        calibration-date: uint,
        maintenance-status: (string-ascii 20),
        operational: bool,
        print-capacity: uint,
        supported-organs: (list 10 (string-ascii 30))
    }
)

;; Public Functions

;; Initialize bioprinting process
(define-public (initiate-bioprinting
    (patient-id (string-ascii 50))
    (organ-type (string-ascii 30))
    (stem-cell-source (string-ascii 100))
    (bioprinter-id (string-ascii 20))
    (protocol-id uint)
    (authorized-personnel (list 5 principal))
    )
    (let 
        (
            (bioprint-id (var-get next-bioprint-id))
        )
        (asserts! (is-some (map-get? bioprinting-protocols protocol-id)) err-not-found)
        (asserts! (is-some (map-get? bioprinter-equipment bioprinter-id)) err-not-found)
        
        (map-set bioprinting-processes bioprint-id
            {
                patient-id: patient-id,
                organ-type: organ-type,
                stem-cell-source: stem-cell-source,
                bioprinter-id: bioprinter-id,
                protocol-id: protocol-id,
                status: "initialized",
                quality-score: u0,
                completion-time: none,
                created-at: block-height,
                updated-at: block-height,
                authorized-personnel: authorized-personnel
            }
        )
        
        (var-set next-bioprint-id (+ bioprint-id u1))
        (ok bioprint-id)
    )
)

;; Update bioprinting status
(define-public (update-printing-status
    (bioprint-id uint)
    (new-status (string-ascii 20))
    (quality-score uint)
    )
    (let
        (
            (process-data (unwrap! (map-get? bioprinting-processes bioprint-id) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner) 
                      (is-some (index-of? (get authorized-personnel process-data) tx-sender))) 
                  err-unauthorized)
        
        (map-set bioprinting-processes bioprint-id
            (merge process-data {
                status: new-status,
                quality-score: quality-score,
                completion-time: (if (is-eq new-status "completed") (some block-height) none),
                updated-at: block-height
            })
        )
        
        ;; Update success/failure counters
        (if (is-eq new-status "completed")
            (var-set total-successful-prints (+ (var-get total-successful-prints) u1))
            (if (is-eq new-status "failed")
                (var-set total-failed-prints (+ (var-get total-failed-prints) u1))
                true
            )
        )
        
        (ok true)
    )
)

;; Register stem cell culture
(define-public (register-stem-cell-culture
    (culture-id (string-ascii 50))
    (patient-id (string-ascii 50))
    (cell-type (string-ascii 30))
    (maturation-time uint)
    )
    (begin
        (asserts! (is-none (map-get? stem-cell-cultures culture-id)) err-already-exists)
        
        (map-set stem-cell-cultures culture-id
            {
                patient-id: patient-id,
                cell-type: cell-type,
                cultivation-start: block-height,
                maturation-time: maturation-time,
                viability-score: u0,
                contamination-status: false,
                harvest-ready: false,
                quality-metrics: ""
            }
        )
        
        (ok culture-id)
    )
)

;; Update stem cell culture status
(define-public (update-culture-status
    (culture-id (string-ascii 50))
    (viability-score uint)
    (contamination-status bool)
    (quality-metrics (string-ascii 200))
    )
    (let
        (
            (culture-data (unwrap! (map-get? stem-cell-cultures culture-id) err-not-found))
        )
        (asserts! (or (is-eq tx-sender contract-owner)
                      (> block-height (+ (get cultivation-start culture-data) (get maturation-time culture-data))))
                  err-unauthorized)
        
        (map-set stem-cell-cultures culture-id
            (merge culture-data {
                viability-score: viability-score,
                contamination-status: contamination-status,
                harvest-ready: (and (>= viability-score u80) (not contamination-status)),
                quality-metrics: quality-metrics
            })
        )
        
        (ok true)
    )
)

;; Create bioprinting protocol
(define-public (create-bioprinting-protocol
    (protocol-name (string-ascii 50))
    (organ-type (string-ascii 30))
    (print-duration uint)
    (layer-thickness uint)
    (temperature-range (string-ascii 20))
    (quality-threshold uint)
    )
    (let
        (
            (protocol-id (var-get next-protocol-id))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set bioprinting-protocols protocol-id
            {
                protocol-name: protocol-name,
                organ-type: organ-type,
                print-duration: print-duration,
                layer-thickness: layer-thickness,
                temperature-range: temperature-range,
                success-rate: u0,
                quality-threshold: quality-threshold,
                created-by: tx-sender,
                validated: false
            }
        )
        
        (var-set next-protocol-id (+ protocol-id u1))
        (ok protocol-id)
    )
)

;; Verify organ quality
(define-public (verify-organ-quality
    (bioprint-id uint)
    (structural-integrity uint)
    (cellular-viability uint)
    (vascular-formation uint)
    (biocompatibility uint)
    (functional-capacity uint)
    (sterility-status bool)
    )
    (let
        (
            (process-data (unwrap! (map-get? bioprinting-processes bioprint-id) err-not-found))
            (overall-score (/ (+ structural-integrity cellular-viability vascular-formation biocompatibility functional-capacity) u5))
        )
        (asserts! (or (is-eq tx-sender contract-owner)
                      (is-some (index-of? (get authorized-personnel process-data) tx-sender)))
                  err-unauthorized)
        
        (map-set organ-quality-metrics bioprint-id
            {
                structural-integrity: structural-integrity,
                cellular-viability: cellular-viability,
                vascular-formation: vascular-formation,
                biocompatibility: biocompatibility,
                functional-capacity: functional-capacity,
                sterility-status: sterility-status,
                transplant-ready: (and (>= overall-score u75) sterility-status),
                verification-timestamp: block-height
            }
        )
        
        ;; Update process quality score
        (map-set bioprinting-processes bioprint-id
            (merge process-data { quality-score: overall-score, updated-at: block-height })
        )
        
        (ok overall-score)
    )
)

;; Register authorized facility
(define-public (register-facility
    (facility principal)
    (facility-name (string-ascii 100))
    (certification-level uint)
    (equipment-status (string-ascii 20))
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set authorized-facilities facility
            {
                facility-name: facility-name,
                certification-level: certification-level,
                equipment-status: equipment-status,
                active: true,
                last-audit: block-height
            }
        )
        
        (ok true)
    )
)

;; Register bioprinter equipment
(define-public (register-bioprinter
    (bioprinter-id (string-ascii 20))
    (facility principal)
    (model (string-ascii 30))
    (print-capacity uint)
    (supported-organs (list 10 (string-ascii 30)))
    )
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? authorized-facilities facility)) err-not-found)
        
        (map-set bioprinter-equipment bioprinter-id
            {
                facility: facility,
                model: model,
                calibration-date: block-height,
                maintenance-status: "operational",
                operational: true,
                print-capacity: print-capacity,
                supported-organs: supported-organs
            }
        )
        
        (ok true)
    )
)

;; Read-only functions

(define-read-only (get-bioprinting-process (bioprint-id uint))
    (map-get? bioprinting-processes bioprint-id)
)

(define-read-only (get-stem-cell-culture (culture-id (string-ascii 50)))
    (map-get? stem-cell-cultures culture-id)
)

(define-read-only (get-bioprinting-protocol (protocol-id uint))
    (map-get? bioprinting-protocols protocol-id)
)

(define-read-only (get-organ-quality-metrics (bioprint-id uint))
    (map-get? organ-quality-metrics bioprint-id)
)

(define-read-only (get-facility-info (facility principal))
    (map-get? authorized-facilities facility)
)

(define-read-only (get-bioprinter-info (bioprinter-id (string-ascii 20)))
    (map-get? bioprinter-equipment bioprinter-id)
)

(define-read-only (get-success-statistics)
    {
        total-successful: (var-get total-successful-prints),
        total-failed: (var-get total-failed-prints),
        success-rate: (if (> (+ (var-get total-successful-prints) (var-get total-failed-prints)) u0)
                         (/ (* (var-get total-successful-prints) u100) 
                            (+ (var-get total-successful-prints) (var-get total-failed-prints)))
                         u0),
        next-id: (var-get next-bioprint-id)
    }
)

(define-read-only (is-organ-transplant-ready (bioprint-id uint))
    (match (map-get? organ-quality-metrics bioprint-id)
        quality-data (get transplant-ready quality-data)
        false
    )
)

(define-read-only (get-culture-harvest-status (culture-id (string-ascii 50)))
    (match (map-get? stem-cell-cultures culture-id)
        culture-data (get harvest-ready culture-data)
        false
    )
)


;; title: organ-bioprinting-coordinator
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

