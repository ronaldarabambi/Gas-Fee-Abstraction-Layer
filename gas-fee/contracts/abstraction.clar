;; Gas Fee Abstraction Layer
;; Allows users to pay transaction fees using alternative tokens

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-token (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-token-not-supported (err u104))
(define-constant err-relayer-not-authorized (err u105))
(define-constant err-nonce-used (err u106))
(define-constant err-expired (err u107))
(define-constant err-invalid-rate (err u108))

;; Data Variables
(define-data-var paused bool false)
(define-data-var protocol-fee-percentage uint u50) ;; 0.5% (basis points)
(define-data-var min-relayer-stake uint u1000000) ;; 1 STX minimum

;; Data Maps
(define-map supported-tokens 
  principal 
  {
    enabled: bool,
    stx-rate: uint, ;; Rate: token amount per 1 STX
    decimals: uint,
    daily-limit: uint,
    used-today: uint,
    last-reset: uint
  }
)

(define-map relayers 
  principal 
  {
    authorized: bool,
    stake: uint,
    completed-txs: uint,
    reputation: uint
  }
)

(define-map user-nonces principal uint)

(define-map transaction-records
  {user: principal, nonce: uint}
  {
    token: principal,
    amount: uint,
    stx-equivalent: uint,
    relayer: principal,
    block-height: uint,
    completed: bool
  }
)

(define-map token-reserves principal uint)

;; Read-only functions
(define-read-only (is-paused)
  (var-get paused)
)

(define-read-only (get-protocol-fee)
  (var-get protocol-fee-percentage)
)

(define-read-only (get-token-info (token principal))
  (map-get? supported-tokens token)
)

(define-read-only (get-relayer-info (relayer principal))
  (map-get? relayers relayer)
)

(define-read-only (get-user-nonce (user principal))
  (default-to u0 (map-get? user-nonces user))
)

(define-read-only (get-transaction (user principal) (nonce uint))
  (map-get? transaction-records {user: user, nonce: nonce})
)

(define-read-only (get-token-reserve (token principal))
  (default-to u0 (map-get? token-reserves token))
)

(define-read-only (calculate-stx-equivalent (token principal) (amount uint))
  (let (
    (token-data (unwrap! (map-get? supported-tokens token) err-token-not-supported))
  )
    (ok (/ (* amount u1000000) (get stx-rate token-data)))
  )
)

(define-read-only (calculate-fee (stx-amount uint))
  (ok (/ (* stx-amount (var-get protocol-fee-percentage)) u10000))
)

(define-read-only (is-token-supported (token principal))
  (match (map-get? supported-tokens token)
    token-info (get enabled token-info)
    false
  )
)

;; Private functions
(define-private (reset-daily-limit-if-needed (token principal) (token-data {enabled: bool, stx-rate: uint, decimals: uint, daily-limit: uint, used-today: uint, last-reset: uint}))
  (let (
    (current-day (/ block-height u144)) ;; ~144 blocks per day
    (last-reset-day (/ (get last-reset token-data) u144))
  )
    (if (> current-day last-reset-day)
      (merge token-data {used-today: u0, last-reset: block-height})
      token-data
    )
  )
)

;; Admin functions
(define-public (set-paused (pause bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set paused pause))
  )
)

(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
    (ok (var-set protocol-fee-percentage new-fee))
  )
)

(define-public (add-supported-token (token principal) (stx-rate uint) (decimals uint) (daily-limit uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> stx-rate u0) err-invalid-rate)
    (ok (map-set supported-tokens token {
      enabled: true,
      stx-rate: stx-rate,
      decimals: decimals,
      daily-limit: daily-limit,
      used-today: u0,
      last-reset: block-height
    }))
  )
)

(define-public (update-token-rate (token principal) (new-rate uint))
  (let (
    (token-data (unwrap! (map-get? supported-tokens token) err-invalid-token))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-rate u0) err-invalid-rate)
    (ok (map-set supported-tokens token (merge token-data {stx-rate: new-rate})))
  )
)

(define-public (toggle-token (token principal) (enabled bool))
  (let (
    (token-data (unwrap! (map-get? supported-tokens token) err-invalid-token))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set supported-tokens token (merge token-data {enabled: enabled})))
  )
)

;; Relayer management
(define-public (register-relayer)
  (let (
    (stake-amount (var-get min-relayer-stake))
  )
    (asserts! (not (var-get paused)) err-owner-only)
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    (ok (map-set relayers tx-sender {
      authorized: true,
      stake: stake-amount,
      completed-txs: u0,
      reputation: u100
    }))
  )
)

(define-public (unregister-relayer)
  (let (
    (relayer-data (unwrap! (map-get? relayers tx-sender) err-relayer-not-authorized))
  )
    (try! (as-contract (stx-transfer? (get stake relayer-data) tx-sender tx-sender)))
    (ok (map-delete relayers tx-sender))
  )
)

;; Core functionality
(define-public (pay-gas-with-token (token principal) (amount uint) (nonce uint) (expiry uint))
  (let (
    (token-data (unwrap! (map-get? supported-tokens token) err-token-not-supported))
    (updated-token-data (reset-daily-limit-if-needed token token-data))
    (current-nonce (get-user-nonce tx-sender))
    (stx-equiv (unwrap! (calculate-stx-equivalent token amount) err-invalid-amount))
    (fee (unwrap! (calculate-fee stx-equiv) err-invalid-amount))
  )
    (asserts! (not (var-get paused)) err-owner-only)
    (asserts! (get enabled updated-token-data) err-token-not-supported)
    (asserts! (is-eq nonce current-nonce) err-nonce-used)
    (asserts! (> expiry block-height) err-expired)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ (get used-today updated-token-data) stx-equiv) (get daily-limit updated-token-data)) err-invalid-amount)
    
    ;; Update token usage
    (map-set supported-tokens token (merge updated-token-data {
      used-today: (+ (get used-today updated-token-data) stx-equiv)
    }))
    
    ;; Update reserve
    (map-set token-reserves token (+ (get-token-reserve token) amount))
    
    ;; Increment nonce
    (map-set user-nonces tx-sender (+ current-nonce u1))
    
    ;; Record transaction
    (map-set transaction-records 
      {user: tx-sender, nonce: nonce}
      {
        token: token,
        amount: amount,
        stx-equivalent: stx-equiv,
        relayer: tx-sender,
        block-height: block-height,
        completed: true
      }
    )
    
    (ok {stx-equivalent: stx-equiv, fee: fee, nonce: (+ current-nonce u1)})
  )
)

(define-public (relay-transaction (user principal) (token principal) (amount uint) (nonce uint))
  (let (
    (relayer-data (unwrap! (map-get? relayers tx-sender) err-relayer-not-authorized))
    (token-data (unwrap! (map-get? supported-tokens token) err-token-not-supported))
    (stx-equiv (unwrap! (calculate-stx-equivalent token amount) err-invalid-amount))
  )
    (asserts! (not (var-get paused)) err-owner-only)
    (asserts! (get authorized relayer-data) err-relayer-not-authorized)
    (asserts! (get enabled token-data) err-token-not-supported)
    
    ;; Update relayer stats
    (map-set relayers tx-sender (merge relayer-data {
      completed-txs: (+ (get completed-txs relayer-data) u1),
      reputation: (+ (get reputation relayer-data) u1)
    }))
    
    (ok true)
  )
)

(define-public (withdraw-reserve (token principal) (amount uint) (recipient principal))
  (let (
    (current-reserve (get-token-reserve token))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount current-reserve) err-insufficient-balance)
    (map-set token-reserves token (- current-reserve amount))
    (ok true)
  )
)

;; Initialize contract
(begin
  (map-set user-nonces contract-owner u0)
)