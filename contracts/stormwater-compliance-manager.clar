;; Stormwater Compliance Manager Contract
;; Environmental management platform for MS4 permit compliance tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-status (err u105))

;; Status codes
(define-constant status-active u1)
(define-constant status-pending u2)
(define-constant status-completed u3)
(define-constant status-needs-attention u4)
(define-constant status-compliant u5)
(define-constant status-non-compliant u6)

;; Data Variables
(define-data-var infrastructure-nonce uint u0)
(define-data-var inspection-nonce uint u0)
(define-data-var maintenance-nonce uint u0)
(define-data-var discharge-nonce uint u0)
(define-data-var pollution-nonce uint u0)
(define-data-var report-nonce uint u0)

;; Data Maps
(define-map infrastructure-registry
    uint
    {
        component-id: (string-ascii 50),
        component-type: (string-ascii 50),
        location: (string-ascii 200),
        installation-date: uint,
        size-specs: (string-ascii 100),
        material: (string-ascii 50),
        condition-rating: uint,
        status: uint,
        registered-at: uint,
        last-inspected: (optional uint)
    }
)

(define-map inspections
    uint
    {
        infrastructure-id: uint,
        inspector: principal,
        inspection-date: uint,
        weather-conditions: (string-ascii 100),
        condition-rating: uint,
        deficiencies: (string-ascii 500),
        recommendations: (string-ascii 500),
        next-inspection-date: uint,
        status: uint
    }
)

(define-map maintenance-logs
    uint
    {
        infrastructure-id: uint,
        work-order: (string-ascii 50),
        priority: uint,
        crew-assigned: (string-ascii 100),
        work-description: (string-ascii 500),
        materials-used: (string-ascii 300),
        labor-hours: uint,
        cost: uint,
        scheduled-date: uint,
        completed-date: (optional uint),
        status: uint
    }
)

(define-map pollution-events
    uint
    {
        location: (string-ascii 200),
        discovery-date: uint,
        pollution-type: (string-ascii 100),
        severity: uint,
        source: (string-ascii 300),
        response-actions: (string-ascii 500),
        remediation-status: uint,
        resolved-date: (optional uint),
        enforcement-action: (string-ascii 300)
    }
)

(define-map discharge-monitoring
    uint
    {
        outfall-location: (string-ascii 200),
        sample-date: uint,
        parameters-tested: (string-ascii 300),
        lab-results: (string-ascii 500),
        flow-measurement: uint,
        compliance-status: uint,
        corrective-actions: (string-ascii 500),
        sampled-by: principal
    }
)

(define-map compliance-reports
    uint
    {
        report-type: (string-ascii 50),
        reporting-period-start: uint,
        reporting-period-end: uint,
        submitted-by: principal,
        submission-date: uint,
        total-inspections: uint,
        total-maintenance: uint,
        pollution-incidents: uint,
        compliance-status: uint,
        report-hash: (string-ascii 64)
    }
)

(define-map authorized-staff
    principal
    bool
)

;; Authorization functions
(define-public (add-authorized-staff (staff principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-staff staff true))
    )
)

(define-public (remove-authorized-staff (staff principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-delete authorized-staff staff))
    )
)

(define-read-only (is-authorized (staff principal))
    (default-to false (map-get? authorized-staff staff))
)

;; Infrastructure management functions
(define-public (register-infrastructure
    (component-id (string-ascii 50))
    (component-type (string-ascii 50))
    (location (string-ascii 200))
    (installation-date uint)
    (size-specs (string-ascii 100))
    (material (string-ascii 50))
    (condition-rating uint))
    (let
        (
            (infra-id (+ (var-get infrastructure-nonce) u1))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= condition-rating u5) err-invalid-input)
        (map-set infrastructure-registry infra-id {
            component-id: component-id,
            component-type: component-type,
            location: location,
            installation-date: installation-date,
            size-specs: size-specs,
            material: material,
            condition-rating: condition-rating,
            status: status-active,
            registered-at: block-height,
            last-inspected: none
        })
        (var-set infrastructure-nonce infra-id)
        (ok infra-id)
    )
)

(define-public (record-inspection
    (infrastructure-id uint)
    (inspection-date uint)
    (weather-conditions (string-ascii 100))
    (condition-rating uint)
    (deficiencies (string-ascii 500))
    (recommendations (string-ascii 500))
    (next-inspection-date uint))
    (let
        (
            (inspection-id (+ (var-get inspection-nonce) u1))
            (infra (unwrap! (map-get? infrastructure-registry infrastructure-id) err-not-found))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= condition-rating u5) err-invalid-input)
        (map-set inspections inspection-id {
            infrastructure-id: infrastructure-id,
            inspector: tx-sender,
            inspection-date: inspection-date,
            weather-conditions: weather-conditions,
            condition-rating: condition-rating,
            deficiencies: deficiencies,
            recommendations: recommendations,
            next-inspection-date: next-inspection-date,
            status: status-completed
        })
        (map-set infrastructure-registry infrastructure-id
            (merge infra {
                condition-rating: condition-rating,
                last-inspected: (some block-height),
                status: (if (> condition-rating u3) status-needs-attention status-active)
            })
        )
        (var-set inspection-nonce inspection-id)
        (ok inspection-id)
    )
)

;; Maintenance operations
(define-public (log-maintenance
    (infrastructure-id uint)
    (work-order (string-ascii 50))
    (priority uint)
    (crew-assigned (string-ascii 100))
    (work-description (string-ascii 500))
    (materials-used (string-ascii 300))
    (labor-hours uint)
    (cost uint)
    (scheduled-date uint))
    (let
        (
            (maint-id (+ (var-get maintenance-nonce) u1))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (is-some (map-get? infrastructure-registry infrastructure-id)) err-not-found)
        (asserts! (<= priority u5) err-invalid-input)
        (map-set maintenance-logs maint-id {
            infrastructure-id: infrastructure-id,
            work-order: work-order,
            priority: priority,
            crew-assigned: crew-assigned,
            work-description: work-description,
            materials-used: materials-used,
            labor-hours: labor-hours,
            cost: cost,
            scheduled-date: scheduled-date,
            completed-date: none,
            status: status-pending
        })
        (var-set maintenance-nonce maint-id)
        (ok maint-id)
    )
)

(define-public (update-maintenance-status (maint-id uint) (new-status uint))
    (let
        (
            (maint (unwrap! (map-get? maintenance-logs maint-id) err-not-found))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= new-status u6) err-invalid-status)
        (ok (map-set maintenance-logs maint-id
            (merge maint {
                status: new-status,
                completed-date: (if (is-eq new-status status-completed) (some block-height) none)
            })
        ))
    )
)

;; Pollution control functions
(define-public (report-illicit-discharge
    (location (string-ascii 200))
    (discovery-date uint)
    (pollution-type (string-ascii 100))
    (severity uint)
    (source (string-ascii 300))
    (response-actions (string-ascii 500))
    (enforcement-action (string-ascii 300)))
    (let
        (
            (pollution-id (+ (var-get pollution-nonce) u1))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= severity u5) err-invalid-input)
        (map-set pollution-events pollution-id {
            location: location,
            discovery-date: discovery-date,
            pollution-type: pollution-type,
            severity: severity,
            source: source,
            response-actions: response-actions,
            remediation-status: status-pending,
            resolved-date: none,
            enforcement-action: enforcement-action
        })
        (var-set pollution-nonce pollution-id)
        (ok pollution-id)
    )
)

(define-public (track-remediation (pollution-id uint) (new-status uint))
    (let
        (
            (pollution (unwrap! (map-get? pollution-events pollution-id) err-not-found))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= new-status u6) err-invalid-status)
        (ok (map-set pollution-events pollution-id
            (merge pollution {
                remediation-status: new-status,
                resolved-date: (if (is-eq new-status status-completed) (some block-height) none)
            })
        ))
    )
)

;; Monitoring and reporting functions
(define-public (record-discharge-sample
    (outfall-location (string-ascii 200))
    (sample-date uint)
    (parameters-tested (string-ascii 300))
    (lab-results (string-ascii 500))
    (flow-measurement uint)
    (compliance-status uint)
    (corrective-actions (string-ascii 500)))
    (let
        (
            (discharge-id (+ (var-get discharge-nonce) u1))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= compliance-status u6) err-invalid-status)
        (map-set discharge-monitoring discharge-id {
            outfall-location: outfall-location,
            sample-date: sample-date,
            parameters-tested: parameters-tested,
            lab-results: lab-results,
            flow-measurement: flow-measurement,
            compliance-status: compliance-status,
            corrective-actions: corrective-actions,
            sampled-by: tx-sender
        })
        (var-set discharge-nonce discharge-id)
        (ok discharge-id)
    )
)

(define-public (submit-compliance-report
    (report-type (string-ascii 50))
    (period-start uint)
    (period-end uint)
    (total-inspections uint)
    (total-maintenance uint)
    (pollution-incidents uint)
    (compliance-status uint)
    (report-hash (string-ascii 64)))
    (let
        (
            (report-id (+ (var-get report-nonce) u1))
        )
        (asserts! (or (is-authorized tx-sender) (is-eq tx-sender contract-owner)) err-unauthorized)
        (asserts! (<= compliance-status u6) err-invalid-status)
        (map-set compliance-reports report-id {
            report-type: report-type,
            reporting-period-start: period-start,
            reporting-period-end: period-end,
            submitted-by: tx-sender,
            submission-date: block-height,
            total-inspections: total-inspections,
            total-maintenance: total-maintenance,
            pollution-incidents: pollution-incidents,
            compliance-status: compliance-status,
            report-hash: report-hash
        })
        (var-set report-nonce report-id)
        (ok report-id)
    )
)

;; Read-only functions
(define-read-only (get-infrastructure (infra-id uint))
    (map-get? infrastructure-registry infra-id)
)

(define-read-only (get-inspection (inspection-id uint))
    (map-get? inspections inspection-id)
)

(define-read-only (get-maintenance (maint-id uint))
    (map-get? maintenance-logs maint-id)
)

(define-read-only (get-pollution-event (pollution-id uint))
    (map-get? pollution-events pollution-id)
)

(define-read-only (get-discharge-sample (discharge-id uint))
    (map-get? discharge-monitoring discharge-id)
)

(define-read-only (get-compliance-report (report-id uint))
    (map-get? compliance-reports report-id)
)

(define-read-only (get-infrastructure-nonce)
    (var-get infrastructure-nonce)
)

(define-read-only (get-inspection-nonce)
    (var-get inspection-nonce)
)

(define-read-only (get-maintenance-nonce)
    (var-get maintenance-nonce)
)

(define-read-only (get-pollution-nonce)
    (var-get pollution-nonce)
)

(define-read-only (get-discharge-nonce)
    (var-get discharge-nonce)
)

(define-read-only (get-report-nonce)
    (var-get report-nonce)
)

