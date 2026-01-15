;; title: TradeSafe Marketplace Escrow
;; version: 1.0.0
;; summary: Secure escrow system for local marketplace transactions
;; description: A decentralized escrow contract that protects buyers and sellers
;;              in local marketplace transactions by holding funds until both
;;              parties fulfill their obligations.

;; ===========================================
;; CONSTANTS
;; ===========================================

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-LISTING-NOT-FOUND (err u101))
(define-constant ERR-LISTING-NOT-ACTIVE (err u102))
(define-constant ERR-ESCROW-NOT-FOUND (err u103))
(define-constant ERR-ESCROW-NOT-ACTIVE (err u104))
(define-constant ERR-INSUFFICIENT-FUNDS (err u105))
(define-constant ERR-INVALID-AMOUNT (err u106))
(define-constant ERR-ALREADY-EXISTS (err u107))
(define-constant ERR-INVALID-STATUS (err u108))
(define-constant ERR-TIMEOUT-NOT-REACHED (err u109))
(define-constant ERR-DISPUTE-EXISTS (err u110))
(define-constant ERR-INVALID-DISPUTE (err u111))
(define-constant ERR-SELF-PURCHASE (err u112))

;; Status constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-IN-ESCROW u2)
(define-constant STATUS-COMPLETED u3)
(define-constant STATUS-CANCELLED u4)
(define-constant STATUS-DISPUTED u5)

;; Dispute resolution constants
(define-constant DISPUTE-PENDING u1)
(define-constant DISPUTE-RESOLVED u2)
(define-constant DISPUTE-BUYER-WINS u3)
(define-constant DISPUTE-SELLER-WINS u4)

;; Time constants (in blocks)
(define-constant ESCROW-TIMEOUT u1000) ;; ~7 days
(define-constant DISPUTE-TIMEOUT u500) ;; ~3.5 days

;; Fee constants (in basis points, 100 = 1%)
(define-constant PLATFORM-FEE u250) ;; 2.5%

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; ===========================================
;; DATA VARIABLES
;; ===========================================

;; Global counters
(define-data-var listing-counter uint u0)
(define-data-var escrow-counter uint u0)
(define-data-var dispute-counter uint u0)

;; Platform settings
(define-data-var platform-fee uint PLATFORM-FEE)
(define-data-var is-paused bool false)

;; ===========================================
;; DATA MAPS
;; ===========================================

;; Listings map: listing-id -> listing details
(define-map listings
    uint
    {
        seller: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        price: uint,
        category: (string-ascii 50),
        location: (string-ascii 100),
        status: uint,
        created-at: uint,
        updated-at: uint
    }
)

;; Escrow transactions map: escrow-id -> escrow details
(define-map escrows
    uint
    {
        listing-id: uint,
        buyer: principal,
        seller: principal,
        amount: uint,
        status: uint,
        created-at: uint,
        delivery-confirmed-at: (optional uint),
        timeout-block: uint,
        dispute-id: (optional uint)
    }
)

;; Disputes map: dispute-id -> dispute details
(define-map disputes
    uint
    {
        escrow-id: uint,
        initiated-by: principal,
        reason: (string-ascii 500),
        evidence: (string-ascii 1000),
        status: uint,
        resolution: (optional uint),
        created-at: uint,
        resolved-at: (optional uint)
    }
)

;; User statistics: principal -> stats
(define-map user-stats
    principal
    {
        total-sales: uint,
        total-purchases: uint,
        successful-transactions: uint,
        disputed-transactions: uint,
        rating-sum: uint,
        rating-count: uint
    }
)

;; Listing ownership: principal -> list of listing-ids
(define-map user-listings principal (list 100 uint))

;; Escrow ownership: principal -> list of escrow-ids  
(define-map user-escrows principal (list 100 uint))

;; ===========================================
;; PUBLIC FUNCTIONS
;; ===========================================

;; Create a new marketplace listing
(define-public (create-listing (title (string-ascii 100))
                              (description (string-ascii 500))
                              (price uint)
                              (category (string-ascii 50))
                              (location (string-ascii 100)))
    (let (
        (listing-id (+ (var-get listing-counter) u1))
        (current-block stacks-block-height)
        (seller tx-sender)
    )
        ;; Validate inputs
        (asserts! (> price u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len title) u0) ERR-INVALID-AMOUNT)
        (asserts! (not (var-get is-paused)) ERR-UNAUTHORIZED)
        
        ;; Create listing
        (map-set listings listing-id {
            seller: seller,
            title: title,
            description: description,
            price: price,
            category: category,
            location: location,
            status: STATUS-ACTIVE,
            created-at: current-block,
            updated-at: current-block
        })
        
        ;; Update user's listings
        (map-set user-listings seller 
            (unwrap! (as-max-len? 
                (append (default-to (list) (map-get? user-listings seller)) listing-id) 
                u100) 
                ERR-INVALID-AMOUNT))
        
        ;; Update counter
        (var-set listing-counter listing-id)
        
        ;; Initialize user stats if needed
        (if (is-none (map-get? user-stats seller))
            (map-set user-stats seller {
                total-sales: u0,
                total-purchases: u0,
                successful-transactions: u0,
                disputed-transactions: u0,
                rating-sum: u0,
                rating-count: u0
            })
            true
        )
        
        (ok listing-id)
    )
)

;; Purchase an item by creating escrow
(define-public (purchase-item (listing-id uint))
    (let (
        (listing (unwrap! (map-get? listings listing-id) ERR-LISTING-NOT-FOUND))
        (buyer tx-sender)
        (seller (get seller listing))
        (price (get price listing))
        (escrow-id (+ (var-get escrow-counter) u1))
        (current-block stacks-block-height)
        (timeout-block (+ current-block ESCROW-TIMEOUT))
    )
        ;; Validate purchase conditions
        (asserts! (is-eq (get status listing) STATUS-ACTIVE) ERR-LISTING-NOT-ACTIVE)
        (asserts! (not (is-eq buyer seller)) ERR-SELF-PURCHASE)
        (asserts! (>= (stx-get-balance buyer) price) ERR-INSUFFICIENT-FUNDS)
        (asserts! (not (var-get is-paused)) ERR-UNAUTHORIZED)
        
        ;; Transfer funds to contract for escrow
        (try! (stx-transfer? price buyer (as-contract tx-sender)))
        
        ;; Create escrow record
        (map-set escrows escrow-id {
            listing-id: listing-id,
            buyer: buyer,
            seller: seller,
            amount: price,
            status: STATUS-IN-ESCROW,
            created-at: current-block,
            delivery-confirmed-at: none,
            timeout-block: timeout-block,
            dispute-id: none
        })
        
        ;; Update listing status
        (map-set listings listing-id (merge listing {
            status: STATUS-IN-ESCROW,
            updated-at: current-block
        }))
        
        ;; Update user escrows
        (map-set user-escrows buyer 
            (unwrap! (as-max-len? 
                (append (default-to (list) (map-get? user-escrows buyer)) escrow-id) 
                u100) 
                ERR-INVALID-AMOUNT))
        
        (map-set user-escrows seller 
            (unwrap! (as-max-len? 
                (append (default-to (list) (map-get? user-escrows seller)) escrow-id) 
                u100) 
                ERR-INVALID-AMOUNT))
        
        ;; Update counters
        (var-set escrow-counter escrow-id)
        
        ;; Initialize buyer stats if needed
        (if (is-none (map-get? user-stats buyer))
            (map-set user-stats buyer {
                total-sales: u0,
                total-purchases: u0,
                successful-transactions: u0,
                disputed-transactions: u0,
                rating-sum: u0,
                rating-count: u0
            })
            true
        )
        
        (ok escrow-id)
    )
)

;; Seller confirms delivery of item
(define-public (confirm-delivery (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (current-block stacks-block-height)
    )
        ;; Validate delivery confirmation
        (asserts! (is-eq tx-sender (get seller escrow)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow) STATUS-IN-ESCROW) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (is-none (get dispute-id escrow)) ERR-DISPUTE-EXISTS)
        
        ;; Update escrow with delivery confirmation
        (map-set escrows escrow-id (merge escrow {
            delivery-confirmed-at: (some current-block)
        }))
        
        (ok true)
    )
)

;; Buyer releases escrow funds to seller
(define-public (release-escrow (escrow-id uint) (rating uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (listing (unwrap! (map-get? listings (get listing-id escrow)) ERR-LISTING-NOT-FOUND))
        (buyer (get buyer escrow))
        (seller (get seller escrow))
        (amount (get amount escrow))
        (platform-fee-amount (/ (* amount (var-get platform-fee)) u10000))
        (seller-amount (- amount platform-fee-amount))
        (current-block stacks-block-height)
    )
        ;; Validate release conditions
        (asserts! (is-eq tx-sender buyer) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow) STATUS-IN-ESCROW) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (<= rating u5) ERR-INVALID-AMOUNT)
        (asserts! (>= rating u1) ERR-INVALID-AMOUNT)
        
        ;; Transfer funds
        (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))
        (try! (as-contract (stx-transfer? platform-fee-amount tx-sender CONTRACT-OWNER)))
        
        ;; Update escrow status
        (map-set escrows escrow-id (merge escrow {
            status: STATUS-COMPLETED
        }))
        
        ;; Update listing status
        (map-set listings (get listing-id escrow) (merge listing {
            status: STATUS-COMPLETED,
            updated-at: current-block
        }))
        
        ;; Update user statistics
        (update-user-stats-on-completion buyer seller rating)
        
        (ok true)
    )
)

;; Initiate a dispute
(define-public (dispute-transaction (escrow-id uint) 
                                   (reason (string-ascii 500))
                                   (evidence (string-ascii 1000)))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (dispute-id (+ (var-get dispute-counter) u1))
        (current-block stacks-block-height)
        (initiator tx-sender)
    )
        ;; Validate dispute conditions
        (asserts! (is-eq (get status escrow) STATUS-IN-ESCROW) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (is-none (get dispute-id escrow)) ERR-DISPUTE-EXISTS)
        (asserts! (or (is-eq initiator (get buyer escrow)) 
                     (is-eq initiator (get seller escrow))) ERR-UNAUTHORIZED)
        
        ;; Create dispute
        (map-set disputes dispute-id {
            escrow-id: escrow-id,
            initiated-by: initiator,
            reason: reason,
            evidence: evidence,
            status: DISPUTE-PENDING,
            resolution: none,
            created-at: current-block,
            resolved-at: none
        })
        
        ;; Update escrow with dispute reference
        (map-set escrows escrow-id (merge escrow {
            dispute-id: (some dispute-id),
            status: STATUS-DISPUTED
        }))
        
        ;; Update listing status
        (let ((listing (unwrap! (map-get? listings (get listing-id escrow)) ERR-LISTING-NOT-FOUND)))
            (map-set listings (get listing-id escrow) (merge listing {
                status: STATUS-DISPUTED,
                updated-at: current-block
            }))
        )
        
        ;; Update counter
        (var-set dispute-counter dispute-id)
        
        (ok dispute-id)
    )
)

;; Cancel a listing (only by seller)
(define-public (cancel-listing (listing-id uint))
    (let (
        (listing (unwrap! (map-get? listings listing-id) ERR-LISTING-NOT-FOUND))
        (current-block stacks-block-height)
    )
        ;; Validate cancellation
        (asserts! (is-eq tx-sender (get seller listing)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status listing) STATUS-ACTIVE) ERR-LISTING-NOT-ACTIVE)
        
        ;; Update listing status
        (map-set listings listing-id (merge listing {
            status: STATUS-CANCELLED,
            updated-at: current-block
        }))
        
        (ok true)
    )
)

;; Emergency withdraw after timeout (buyer only)
(define-public (emergency-withdraw (escrow-id uint))
    (let (
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (listing (unwrap! (map-get? listings (get listing-id escrow)) ERR-LISTING-NOT-FOUND))
        (buyer (get buyer escrow))
        (amount (get amount escrow))
        (current-block stacks-block-height)
    )
        ;; Validate emergency withdrawal
        (asserts! (is-eq tx-sender buyer) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status escrow) STATUS-IN-ESCROW) ERR-ESCROW-NOT-ACTIVE)
        (asserts! (>= current-block (get timeout-block escrow)) ERR-TIMEOUT-NOT-REACHED)
        (asserts! (is-none (get dispute-id escrow)) ERR-DISPUTE-EXISTS)
        
        ;; Return funds to buyer
        (try! (as-contract (stx-transfer? amount tx-sender buyer)))
        
        ;; Update escrow status
        (map-set escrows escrow-id (merge escrow {
            status: STATUS-CANCELLED
        }))
        
        ;; Update listing status
        (map-set listings (get listing-id escrow) (merge listing {
            status: STATUS-CANCELLED,
            updated-at: current-block
        }))
        
        (ok true)
    )
)

;; Resolve dispute (contract owner only)
(define-public (resolve-dispute (dispute-id uint) (resolution uint))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR-INVALID-DISPUTE))
        (escrow-id (get escrow-id dispute))
        (escrow (unwrap! (map-get? escrows escrow-id) ERR-ESCROW-NOT-FOUND))
        (listing (unwrap! (map-get? listings (get listing-id escrow)) ERR-LISTING-NOT-FOUND))
        (amount (get amount escrow))
        (current-block stacks-block-height)
    )
        ;; Validate resolution
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status dispute) DISPUTE-PENDING) ERR-INVALID-STATUS)
        (asserts! (or (is-eq resolution DISPUTE-BUYER-WINS) 
                     (is-eq resolution DISPUTE-SELLER-WINS)) ERR-INVALID-DISPUTE)
        
        ;; Execute resolution
        (if (is-eq resolution DISPUTE-BUYER-WINS)
            ;; Refund to buyer
            (try! (as-contract (stx-transfer? amount tx-sender (get buyer escrow))))
            ;; Pay to seller
            (let ((platform-fee-amount (/ (* amount (var-get platform-fee)) u10000))
                  (seller-amount (- amount platform-fee-amount)))
                (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller escrow))))
                (try! (as-contract (stx-transfer? platform-fee-amount tx-sender CONTRACT-OWNER)))
            )
        )
        
        ;; Update dispute
        (map-set disputes dispute-id (merge dispute {
            status: DISPUTE-RESOLVED,
            resolution: (some resolution),
            resolved-at: (some current-block)
        }))
        
        ;; Update escrow
        (map-set escrows escrow-id (merge escrow {
            status: STATUS-COMPLETED
        }))
        
        ;; Update listing
        (map-set listings (get listing-id escrow) (merge listing {
            status: STATUS-COMPLETED,
            updated-at: current-block
        }))
        
        ;; Update dispute statistics
        (update-dispute-stats (get buyer escrow) (get seller escrow))
        
        (ok true)
    )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get listing details
(define-read-only (get-listing (listing-id uint))
    (map-get? listings listing-id)
)

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows escrow-id)
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id)
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

;; Get user's listings
(define-read-only (get-user-listings (user principal))
    (default-to (list) (map-get? user-listings user))
)

;; Get user's escrows
(define-read-only (get-user-escrows (user principal))
    (default-to (list) (map-get? user-escrows user))
)

;; Get current counters
(define-read-only (get-counters)
    {
        listings: (var-get listing-counter),
        escrows: (var-get escrow-counter),
        disputes: (var-get dispute-counter)
    }
)

;; Get platform settings
(define-read-only (get-platform-settings)
    {
        fee: (var-get platform-fee),
        paused: (var-get is-paused)
    }
)

;; Calculate user rating
(define-read-only (get-user-rating (user principal))
    (match (map-get? user-stats user)
        stats (let ((rating-count (get rating-count stats))
                   (rating-sum (get rating-sum stats)))
                 (if (> rating-count u0)
                     (some (/ rating-sum rating-count))
                     none))
        none
    )
)

;; ===========================================
;; PRIVATE FUNCTIONS
;; ===========================================

;; Update user statistics on successful completion
(define-private (update-user-stats-on-completion (buyer principal) (seller principal) (rating uint))
    (let (
        (buyer-stats (default-to {
            total-sales: u0,
            total-purchases: u0,
            successful-transactions: u0,
            disputed-transactions: u0,
            rating-sum: u0,
            rating-count: u0
        } (map-get? user-stats buyer)))
        (seller-stats (default-to {
            total-sales: u0,
            total-purchases: u0,
            successful-transactions: u0,
            disputed-transactions: u0,
            rating-sum: u0,
            rating-count: u0
        } (map-get? user-stats seller)))
    )
        ;; Update buyer stats
        (map-set user-stats buyer (merge buyer-stats {
            total-purchases: (+ (get total-purchases buyer-stats) u1),
            successful-transactions: (+ (get successful-transactions buyer-stats) u1)
        }))
        
        ;; Update seller stats
        (map-set user-stats seller (merge seller-stats {
            total-sales: (+ (get total-sales seller-stats) u1),
            successful-transactions: (+ (get successful-transactions seller-stats) u1),
            rating-sum: (+ (get rating-sum seller-stats) rating),
            rating-count: (+ (get rating-count seller-stats) u1)
        }))
    )
)

;; Update dispute statistics
(define-private (update-dispute-stats (buyer principal) (seller principal))
    (let (
        (buyer-stats (default-to {
            total-sales: u0,
            total-purchases: u0,
            successful-transactions: u0,
            disputed-transactions: u0,
            rating-sum: u0,
            rating-count: u0
        } (map-get? user-stats buyer)))
        (seller-stats (default-to {
            total-sales: u0,
            total-purchases: u0,
            successful-transactions: u0,
            disputed-transactions: u0,
            rating-sum: u0,
            rating-count: u0
        } (map-get? user-stats seller)))
    )
        ;; Update both user's dispute counts
        (map-set user-stats buyer (merge buyer-stats {
            disputed-transactions: (+ (get disputed-transactions buyer-stats) u1)
        }))
        
        (map-set user-stats seller (merge seller-stats {
            disputed-transactions: (+ (get disputed-transactions seller-stats) u1)
        }))
    )
)
