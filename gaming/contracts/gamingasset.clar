;; Gaming Asset Marketplace - In-Game Item Trading Platform
;; Enables secure trading of gaming assets with player reputation tracking

(define-constant MARKETPLACE_OPERATOR tx-sender)
(define-constant ERR_FORBIDDEN (err u3001))
(define-constant ERR_ASSET_NOT_FOUND (err u3002))
(define-constant ERR_DUPLICATE_ASSET (err u3003))
(define-constant ERR_LOW_BALANCE (err u3004))
(define-constant ERR_PRICE_INVALID (err u3005))
(define-constant ERR_SELF_TRADE (err u3006))
(define-constant ERR_HOLDER_MISMATCH (err u3007))
(define-constant ERR_PARAM_INVALID (err u3008))
(define-constant ERR_BID_EXPIRED (err u3009))
(define-constant ERR_BID_INACTIVE (err u3010))

;; Gaming asset listings
(define-map game-assets uint {
    asset-contract: principal,
    asset-token-id: uint,
    holder-address: principal,
    asking-amount: uint,
    is-active: bool,
    posted-block: uint
})

;; Player bids on assets
(define-map player-bids { asset-id: uint, player: principal } {
    bid-amount: uint,
    valid-until-block: uint,
    bid-active: bool
})

;; Player reputation and stats
(define-map player-stats principal {
    items-traded: uint,
    total-spent: uint,
    active-listings: uint
})

;; Marketplace settings
(define-data-var platform-fee uint u200) ;; 2% in basis points
(define-data-var next-asset-id uint u1)
(define-data-var platform-volume uint u0)

;; Enhanced security with strict validation
(define-public (list-game-asset (asset-contract <game-asset-trait>) (asset-token-id uint) (asking-amount uint))
    (let ((asset-id (var-get next-asset-id))
          (holder tx-sender)
          (contract-addr (contract-of asset-contract)))
        
        ;; Strict validation
        (asserts! (> asking-amount u0) ERR_PRICE_INVALID)
        (asserts! (<= asking-amount u3000000000) ERR_PRICE_INVALID)
        (asserts! (<= asset-token-id u4294967295) ERR_PARAM_INVALID)
        (asserts! (not (is-some (map-get? game-assets asset-id))) ERR_DUPLICATE_ASSET)
        
        ;; Verify holder owns asset
        (asserts! (is-some (unwrap-panic (contract-call? asset-contract get-owner asset-token-id))) ERR_HOLDER_MISMATCH)
        
        ;; Create listing
        (map-set game-assets asset-id {
            asset-contract: contract-addr,
            asset-token-id: asset-token-id,
            holder-address: holder,
            asking-amount: asking-amount,
            is-active: true,
            posted-block: stacks-block-height
        })
        
        ;; Update player stats
        (let ((player-record (default-to { items-traded: u0, total-spent: u0, active-listings: u0 }
                                          (map-get? player-stats holder))))
            (map-set player-stats holder
                (merge player-record { active-listings: (+ (get active-listings player-record) u1) }))
        )
        
        (var-set next-asset-id (+ asset-id u1))
        (ok asset-id)
    ))

(define-public (purchase-game-asset (asset-id uint))
    (let ((asset (unwrap! (map-get? game-assets asset-id) ERR_ASSET_NOT_FOUND))
          (buyer tx-sender)
          (price (get asking-amount asset))
          (seller (get holder-address asset))
          (fee (/ (* price (var-get platform-fee)) u10000))
          (seller-amount (- price fee)))
        
        (asserts! (get is-active asset) ERR_ASSET_NOT_FOUND)
        (asserts! (not (is-eq buyer seller)) ERR_SELF_TRADE)
        
        ;; Execute transaction
        (try! (stx-transfer? seller-amount buyer seller))
        (try! (stx-transfer? fee buyer MARKETPLACE_OPERATOR))
        
        ;; Update asset status
        (map-set game-assets asset-id (merge asset { is-active: false }))
        
        ;; Update player stats
        (let ((seller-record (default-to { items-traded: u0, total-spent: u0, active-listings: u0 }
                                          (map-get? player-stats seller)))
              (buyer-record (default-to { items-traded: u0, total-spent: u0, active-listings: u0 }
                                        (map-get? player-stats buyer))))
            (map-set player-stats seller
                (merge seller-record {
                    items-traded: (+ (get items-traded seller-record) u1),
                    total-spent: (+ (get total-spent seller-record) price),
                    active-listings: (- (get active-listings seller-record) u1)
                }))
            (map-set player-stats buyer
                (merge buyer-record {
                    items-traded: (+ (get items-traded buyer-record) u1),
                    total-spent: (+ (get total-spent buyer-record) price)
                }))
        )
        
        (var-set platform-volume (+ (var-get platform-volume) price))
        (ok true)
    ))

(define-public (place-player-bid (asset-id uint) (bid-amount uint) (bid-validity uint))
    (let ((asset (unwrap! (map-get? game-assets asset-id) ERR_ASSET_NOT_FOUND))
          (player tx-sender))
        
        (asserts! (> bid-amount u0) ERR_PRICE_INVALID)
        (asserts! (<= bid-amount u3000000000) ERR_PRICE_INVALID)
        (asserts! (> bid-validity u0) ERR_PARAM_INVALID)
        (asserts! (<= bid-validity u144000) ERR_PARAM_INVALID)
        
        (let ((valid-until (+ stacks-block-height bid-validity)))
            (asserts! (get is-active asset) ERR_ASSET_NOT_FOUND)
            (asserts! (not (is-eq player (get holder-address asset))) ERR_SELF_TRADE)
            
            ;; Lock bid amount
            (try! (stx-transfer? bid-amount player (as-contract tx-sender)))
            
            ;; Record bid
            (map-set player-bids { asset-id: asset-id, player: player } {
                bid-amount: bid-amount,
                valid-until-block: valid-until,
                bid-active: true
            })
            
            (ok true)
        )
    ))

(define-public (accept-player-bid (asset-id uint) (player principal))
    (let ((asset (unwrap! (map-get? game-assets asset-id) ERR_ASSET_NOT_FOUND))
          (seller tx-sender)
          (bid-key { asset-id: asset-id, player: player }))
        
        (asserts! (> asset-id u0) ERR_PARAM_INVALID)
        (asserts! (<= asset-id (var-get next-asset-id)) ERR_PARAM_INVALID)
        
        (let ((bid (unwrap! (map-get? player-bids bid-key) ERR_ASSET_NOT_FOUND))
              (amount (get bid-amount bid))
              (fee (/ (* amount (var-get platform-fee)) u10000))
              (seller-amount (- amount fee)))
            
            (asserts! (is-eq seller (get holder-address asset)) ERR_FORBIDDEN)
            (asserts! (get is-active asset) ERR_ASSET_NOT_FOUND)
            (asserts! (get bid-active bid) ERR_BID_INACTIVE)
            (asserts! (<= stacks-block-height (get valid-until-block bid)) ERR_BID_EXPIRED)
            
            ;; Release from escrow
            (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))
            (try! (as-contract (stx-transfer? fee tx-sender MARKETPLACE_OPERATOR)))
            
            ;; Update records
            (map-set game-assets asset-id (merge asset { is-active: false }))
            (map-set player-bids bid-key (merge bid { bid-active: false }))
            
            (var-set platform-volume (+ (var-get platform-volume) amount))
            (ok true)
        )
    ))

(define-public (unlist-game-asset (asset-id uint))
    (let ((asset (unwrap! (map-get? game-assets asset-id) ERR_ASSET_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get holder-address asset)) ERR_FORBIDDEN)
        (asserts! (get is-active asset) ERR_ASSET_NOT_FOUND)
        
        (map-set game-assets asset-id (merge asset { is-active: false }))
        (ok true)
    ))

(define-public (reclaim-expired-player-bid (asset-id uint))
    (let ((bid-key { asset-id: asset-id, player: tx-sender }))
        (asserts! (> asset-id u0) ERR_PARAM_INVALID)
        (asserts! (<= asset-id (var-get next-asset-id)) ERR_PARAM_INVALID)
        
        (let ((bid (unwrap! (map-get? player-bids bid-key) ERR_ASSET_NOT_FOUND)))
            (asserts! (get bid-active bid) ERR_BID_INACTIVE)
            (asserts! (> stacks-block-height (get valid-until-block bid)) ERR_FORBIDDEN)
            
            (try! (as-contract (stx-transfer? (get bid-amount bid) tx-sender tx-sender)))
            (map-set player-bids bid-key (merge bid { bid-active: false }))
            (ok (get bid-amount bid))
        )
    ))

(define-public (update-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender MARKETPLACE_OPERATOR) ERR_FORBIDDEN)
        (asserts! (<= new-fee u1000) ERR_PRICE_INVALID)
        (var-set platform-fee new-fee)
        (ok new-fee)
    ))

;; Read-only functions
(define-read-only (get-game-asset (asset-id uint))
    (map-get? game-assets asset-id))

(define-read-only (get-player-bid (asset-id uint) (player principal))
    (map-get? player-bids { asset-id: asset-id, player: player }))

(define-read-only (get-player-stats (player principal))
    (map-get? player-stats player))

(define-read-only (get-platform-fee)
    (var-get platform-fee))

(define-read-only (get-platform-volume)
    (var-get platform-volume))

(define-read-only (calculate-platform-fee (price uint))
    (let ((fee (/ (* price (var-get platform-fee)) u10000)))
        {
            platform-fee: fee,
            seller-amount: (- price fee)
        }
    ))

;; Game asset trait
(define-trait game-asset-trait
    (
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    ))
