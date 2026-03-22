;; Blueprint - Architectural Design Ownership Registry
;; Register building plans, structural innovations, and spatial concepts
;; before they leave the studio. Immutable proof of authorship on-chain.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-BLUEPRINT-NOT-FOUND    (err u101))
(define-constant ERR-ALREADY-REGISTERED     (err u102))
(define-constant ERR-INVALID-TITLE          (err u103))
(define-constant ERR-INVALID-HASH           (err u104))
(define-constant ERR-NOT-OWNER              (err u105))
(define-constant ERR-BLUEPRINT-REVOKED      (err u106))
(define-constant ERR-INVALID-CATEGORY       (err u107))
(define-constant ERR-COLLABORATOR-EXISTS    (err u108))
(define-constant ERR-COLLABORATOR-NOT-FOUND (err u109))
(define-constant ERR-TRANSFER-TO-SELF       (err u110))
(define-constant ERR-INVALID-FEE            (err u111))

;; Blueprint categories
(define-constant CATEGORY-BUILDING-PLAN   u1)
(define-constant CATEGORY-STRUCTURAL      u2)
(define-constant CATEGORY-SPATIAL-CONCEPT u3)
(define-constant CATEGORY-INTERIOR        u4)
(define-constant CATEGORY-LANDSCAPE       u5)
(define-constant CATEGORY-URBAN-DESIGN    u6)

;; Registration fee in microSTX (0.5 STX)
(define-constant REGISTRATION-FEE u500000)

;; Max collaborators per blueprint
(define-constant MAX-COLLABORATORS u10)

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var next-blueprint-id uint u1)
(define-data-var total-registered   uint u0)
(define-data-var total-revoked      uint u0)
(define-data-var fee-recipient      principal CONTRACT-OWNER)
(define-data-var registration-fee   uint REGISTRATION-FEE)

;; ============================================================
;; Data Maps
;; ============================================================

;; Core blueprint record
(define-map blueprints
  { blueprint-id: uint }
  {
    title:         (string-ascii 128),
    description:   (string-ascii 512),
    category:      uint,
    design-hash:   (buff 32),        ;; SHA-256 of the design file
    metadata-uri:  (string-ascii 256), ;; IPFS / Arweave URI for full docs
    owner:         principal,
    registered-at: uint,             ;; stacks-block-height at registration
    updated-at:    uint,
    version:       uint,
    is-revoked:    bool,
    is-licensed:   bool,
    license-price: uint              ;; price in microSTX, 0 = not for license
  }
)

;; Index: design-hash -> blueprint-id (prevent duplicate registrations)
(define-map hash-to-blueprint
  { design-hash: (buff 32) }
  { blueprint-id: uint }
)

;; Index: owner -> list of blueprint-ids they own
(define-map owner-blueprints
  { owner: principal }
  { ids: (list 500 uint) }
)

;; Collaborators on a blueprint (co-authors / contributors)
(define-map blueprint-collaborators
  { blueprint-id: uint, collaborator: principal }
  {
    added-at:     uint,
    role:         (string-ascii 64),
    acknowledged: bool
  }
)

;; Collaborator count per blueprint
(define-map collaborator-count
  { blueprint-id: uint }
  { count: uint }
)

;; Version history: each update creates a history entry
(define-map blueprint-history
  { blueprint-id: uint, version: uint }
  {
    design-hash:  (buff 32),
    metadata-uri: (string-ascii 256),
    updated-at:   uint,
    updated-by:   principal,
    note:         (string-ascii 256)
  }
)

;; License grants: who has been granted a license to use a blueprint
(define-map license-grants
  { blueprint-id: uint, licensee: principal }
  {
    granted-at:  uint,
    expires-at:  uint,   ;; 0 = perpetual
    paid-amount: uint
  }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-valid-category (category uint))
  (or
    (is-eq category CATEGORY-BUILDING-PLAN)
    (is-eq category CATEGORY-STRUCTURAL)
    (is-eq category CATEGORY-SPATIAL-CONCEPT)
    (is-eq category CATEGORY-INTERIOR)
    (is-eq category CATEGORY-LANDSCAPE)
    (is-eq category CATEGORY-URBAN-DESIGN)
  )
)

(define-private (append-owner-blueprint (owner-principal principal) (blueprint-id uint))
  (let (
    (current     (default-to { ids: (list) } (map-get? owner-blueprints { owner: owner-principal })))
    (current-ids (get ids current))
  )
    (map-set owner-blueprints
      { owner: owner-principal }
      { ids: (unwrap-panic (as-max-len? (append current-ids blueprint-id) u500)) }
    )
  )
)

(define-private (get-next-id)
  (let ((id (var-get next-blueprint-id)))
    (var-set next-blueprint-id (+ id u1))
    id
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Get a blueprint by ID
(define-read-only (get-blueprint (blueprint-id uint))
  (map-get? blueprints { blueprint-id: blueprint-id })
)

;; Get blueprint by design hash
(define-read-only (get-blueprint-by-hash (design-hash (buff 32)))
  (match (map-get? hash-to-blueprint { design-hash: design-hash })
    entry (map-get? blueprints { blueprint-id: (get blueprint-id entry) })
    none
  )
)

;; Check if a design hash is already registered
(define-read-only (is-hash-registered (design-hash (buff 32)))
  (is-some (map-get? hash-to-blueprint { design-hash: design-hash }))
)

;; Get all blueprint IDs owned by a principal
(define-read-only (get-owner-blueprints (owner-principal principal))
  (default-to { ids: (list) } (map-get? owner-blueprints { owner: owner-principal }))
)

;; Get collaborator info
(define-read-only (get-collaborator (blueprint-id uint) (collaborator principal))
  (map-get? blueprint-collaborators { blueprint-id: blueprint-id, collaborator: collaborator })
)

;; Get number of collaborators on a blueprint
(define-read-only (get-collaborator-count (blueprint-id uint))
  (default-to { count: u0 } (map-get? collaborator-count { blueprint-id: blueprint-id }))
)

;; Get version history entry
(define-read-only (get-version-history (blueprint-id uint) (version uint))
  (map-get? blueprint-history { blueprint-id: blueprint-id, version: version })
)

;; Get license grant for a licensee
(define-read-only (get-license-grant (blueprint-id uint) (licensee principal))
  (map-get? license-grants { blueprint-id: blueprint-id, licensee: licensee })
)

;; Check if a licensee has an active license (non-expired)
(define-read-only (has-active-license (blueprint-id uint) (licensee principal))
  (match (map-get? license-grants { blueprint-id: blueprint-id, licensee: licensee })
    grant
      (or
        (is-eq (get expires-at grant) u0)
        (> (get expires-at grant) stacks-block-height)
      )
    false
  )
)

;; Get contract stats
(define-read-only (get-stats)
  {
    total-registered:  (var-get total-registered),
    total-revoked:     (var-get total-revoked),
    next-blueprint-id: (var-get next-blueprint-id),
    registration-fee:  (var-get registration-fee),
    fee-recipient:     (var-get fee-recipient)
  }
)

;; Get current registration fee
(define-read-only (get-registration-fee)
  (var-get registration-fee)
)

;; ============================================================
;; Public Functions
;; ============================================================

;; Register a new blueprint
(define-public (register-blueprint
    (title         (string-ascii 128))
    (description   (string-ascii 512))
    (category      uint)
    (design-hash   (buff 32))
    (metadata-uri  (string-ascii 256))
    (license-price uint)
  )
  (let (
    (caller       tx-sender)
    (blueprint-id (get-next-id))
    (fee          (var-get registration-fee))
  )
    ;; Validate inputs
    (asserts! (> (len title) u0)               ERR-INVALID-TITLE)
    (asserts! (is-valid-category category)     ERR-INVALID-CATEGORY)
    (asserts! (is-eq (len design-hash) u32)    ERR-INVALID-HASH)
    (asserts! (not (is-hash-registered design-hash)) ERR-ALREADY-REGISTERED)

    ;; Collect registration fee
    (try! (stx-transfer? fee caller (var-get fee-recipient)))

    ;; Store the blueprint
    (map-set blueprints
      { blueprint-id: blueprint-id }
      {
        title:         title,
        description:   description,
        category:      category,
        design-hash:   design-hash,
        metadata-uri:  metadata-uri,
        owner:         caller,
        registered-at: stacks-block-height,
        updated-at:    stacks-block-height,
        version:       u1,
        is-revoked:    false,
        is-licensed:   (> license-price u0),
        license-price: license-price
      }
    )

    ;; Store version 1 history entry
    (map-set blueprint-history
      { blueprint-id: blueprint-id, version: u1 }
      {
        design-hash:  design-hash,
        metadata-uri: metadata-uri,
        updated-at:   stacks-block-height,
        updated-by:   caller,
        note:         "Initial registration"
      }
    )

    ;; Index by hash
    (map-set hash-to-blueprint
      { design-hash: design-hash }
      { blueprint-id: blueprint-id }
    )

    ;; Index by owner
    (append-owner-blueprint caller blueprint-id)

    ;; Init collaborator count
    (map-set collaborator-count { blueprint-id: blueprint-id } { count: u0 })

    ;; Update global stats
    (var-set total-registered (+ (var-get total-registered) u1))

    (ok blueprint-id)
  )
)

;; Update a blueprint - creates a new version entry in history
(define-public (update-blueprint
    (blueprint-id     uint)
    (new-design-hash  (buff 32))
    (new-metadata-uri (string-ascii 256))
    (note             (string-ascii 256))
  )
  (let (
    (caller    tx-sender)
    (blueprint (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
  )
    (asserts! (is-eq (get owner blueprint) caller) ERR-NOT-OWNER)
    (asserts! (not (get is-revoked blueprint))      ERR-BLUEPRINT-REVOKED)
    (asserts! (is-eq (len new-design-hash) u32)     ERR-INVALID-HASH)

    ;; If the hash changed, make sure it is not already taken
    (if (not (is-eq (get design-hash blueprint) new-design-hash))
      (begin
        (asserts! (not (is-hash-registered new-design-hash)) ERR-ALREADY-REGISTERED)
        ;; Remove old hash index and add new one
        (map-delete hash-to-blueprint { design-hash: (get design-hash blueprint) })
        (map-set hash-to-blueprint { design-hash: new-design-hash } { blueprint-id: blueprint-id })
      )
      true
    )

    (let ((new-version (+ (get version blueprint) u1)))
      ;; Save history entry for this version
      (map-set blueprint-history
        { blueprint-id: blueprint-id, version: new-version }
        {
          design-hash:  new-design-hash,
          metadata-uri: new-metadata-uri,
          updated-at:   stacks-block-height,
          updated-by:   caller,
          note:         note
        }
      )

      ;; Update the live blueprint record
      (map-set blueprints
        { blueprint-id: blueprint-id }
        (merge blueprint {
          design-hash:  new-design-hash,
          metadata-uri: new-metadata-uri,
          updated-at:   stacks-block-height,
          version:      new-version
        })
      )
    )

    (ok true)
  )
)

;; Transfer blueprint ownership to another principal
(define-public (transfer-blueprint (blueprint-id uint) (new-owner principal))
  (let (
    (caller    tx-sender)
    (blueprint (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
  )
    (asserts! (is-eq (get owner blueprint) caller) ERR-NOT-OWNER)
    (asserts! (not (get is-revoked blueprint))      ERR-BLUEPRINT-REVOKED)
    (asserts! (not (is-eq new-owner caller))        ERR-TRANSFER-TO-SELF)

    (map-set blueprints
      { blueprint-id: blueprint-id }
      (merge blueprint {
        owner:      new-owner,
        updated-at: stacks-block-height
      })
    )

    ;; Add to new owner's index
    (append-owner-blueprint new-owner blueprint-id)

    (ok true)
  )
)

;; Revoke (soft-delete) a blueprint - preserves history but marks as inactive
(define-public (revoke-blueprint (blueprint-id uint))
  (let (
    (caller    tx-sender)
    (blueprint (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
  )
    (asserts! (is-eq (get owner blueprint) caller) ERR-NOT-OWNER)
    (asserts! (not (get is-revoked blueprint))      ERR-BLUEPRINT-REVOKED)

    (map-set blueprints
      { blueprint-id: blueprint-id }
      (merge blueprint {
        is-revoked: true,
        updated-at: stacks-block-height
      })
    )

    (var-set total-revoked (+ (var-get total-revoked) u1))

    (ok true)
  )
)

;; Add a collaborator / co-author to a blueprint
(define-public (add-collaborator
    (blueprint-id uint)
    (collaborator  principal)
    (role          (string-ascii 64))
  )
  (let (
    (caller       tx-sender)
    (blueprint    (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
    (collab-count (get count (default-to { count: u0 } (map-get? collaborator-count { blueprint-id: blueprint-id }))))
  )
    (asserts! (is-eq (get owner blueprint) caller)   ERR-NOT-OWNER)
    (asserts! (not (get is-revoked blueprint))         ERR-BLUEPRINT-REVOKED)
    (asserts! (< collab-count MAX-COLLABORATORS)       ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? blueprint-collaborators
                { blueprint-id: blueprint-id, collaborator: collaborator }))
              ERR-COLLABORATOR-EXISTS)

    (map-set blueprint-collaborators
      { blueprint-id: blueprint-id, collaborator: collaborator }
      {
        added-at:     stacks-block-height,
        role:         role,
        acknowledged: false
      }
    )

    (map-set collaborator-count
      { blueprint-id: blueprint-id }
      { count: (+ collab-count u1) }
    )

    (ok true)
  )
)

;; A collaborator acknowledges and confirms their contribution
(define-public (acknowledge-collaboration (blueprint-id uint))
  (let (
    (caller tx-sender)
    (collab (unwrap! (map-get? blueprint-collaborators
              { blueprint-id: blueprint-id, collaborator: caller })
              ERR-COLLABORATOR-NOT-FOUND))
  )
    (map-set blueprint-collaborators
      { blueprint-id: blueprint-id, collaborator: caller }
      (merge collab { acknowledged: true })
    )
    (ok true)
  )
)

;; Remove a collaborator from a blueprint (owner only)
(define-public (remove-collaborator (blueprint-id uint) (collaborator principal))
  (let (
    (caller       tx-sender)
    (blueprint    (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
    (collab-count (get count (default-to { count: u0 } (map-get? collaborator-count { blueprint-id: blueprint-id }))))
  )
    (asserts! (is-eq (get owner blueprint) caller) ERR-NOT-OWNER)
    (asserts! (is-some (map-get? blueprint-collaborators
                { blueprint-id: blueprint-id, collaborator: collaborator }))
              ERR-COLLABORATOR-NOT-FOUND)

    (map-delete blueprint-collaborators { blueprint-id: blueprint-id, collaborator: collaborator })

    (map-set collaborator-count
      { blueprint-id: blueprint-id }
      { count: (if (> collab-count u0) (- collab-count u1) u0) }
    )

    (ok true)
  )
)

;; Set or update licensing terms for a blueprint
(define-public (set-license-price (blueprint-id uint) (new-price uint))
  (let (
    (caller    tx-sender)
    (blueprint (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
  )
    (asserts! (is-eq (get owner blueprint) caller) ERR-NOT-OWNER)
    (asserts! (not (get is-revoked blueprint))      ERR-BLUEPRINT-REVOKED)

    (map-set blueprints
      { blueprint-id: blueprint-id }
      (merge blueprint {
        is-licensed:   (> new-price u0),
        license-price: new-price,
        updated-at:    stacks-block-height
      })
    )

    (ok true)
  )
)

;; Purchase a license for a blueprint
;; expires-in: number of blocks until expiry; pass u0 for a perpetual license
(define-public (purchase-license (blueprint-id uint) (expires-in uint))
  (let (
    (caller    tx-sender)
    (blueprint (unwrap! (map-get? blueprints { blueprint-id: blueprint-id }) ERR-BLUEPRINT-NOT-FOUND))
    (price     (get license-price blueprint))
  )
    (asserts! (not (get is-revoked blueprint)) ERR-BLUEPRINT-REVOKED)
    (asserts! (get is-licensed blueprint)      ERR-NOT-AUTHORIZED)
    (asserts! (> price u0)                     ERR-INVALID-FEE)

    ;; Transfer payment directly to blueprint owner
    (try! (stx-transfer? price caller (get owner blueprint)))

    (map-set license-grants
      { blueprint-id: blueprint-id, licensee: caller }
      {
        granted-at:  stacks-block-height,
        expires-at:  (if (is-eq expires-in u0) u0 (+ stacks-block-height expires-in)),
        paid-amount: price
      }
    )

    (ok true)
  )
)

;; ============================================================
;; Admin Functions (CONTRACT-OWNER only)
;; ============================================================

;; Update the registration fee (in microSTX)
(define-public (set-registration-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set registration-fee new-fee)
    (ok true)
  )
)

;; Update the address that receives registration fees
(define-public (set-fee-recipient (new-recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set fee-recipient new-recipient)
    (ok true)
  )
)
