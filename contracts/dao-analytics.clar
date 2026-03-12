;; DAOlytics - Smart DAO Analytics Contract
;; Predicts voter trends and behaviors using AI-powered analytics

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-VOTING-CLOSED (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u106))
(define-constant ERR-INVALID-TIME (err u107))

;; Data Variables
(define-data-var next-proposal-id uint u1)
(define-data-var dao-total-members uint u0)
(define-data-var dao-total-proposals uint u0)
(define-data-var dao-total-votes uint u0)
(define-data-var prediction-accuracy uint u50) ;; Start at 50% baseline

;; Data Maps
(define-map members principal {
    reputation: uint,
    total-votes: uint,
    correct-predictions: uint,
    voting-streak: uint,
    last-activity: uint,
    member-since: uint,
    voting-power: uint
})

(define-map proposals uint {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    yes-votes: uint,
    no-votes: uint,
    total-votes: uint,
    created-at: uint,
    voting-end: uint,
    status: (string-ascii 20),
    predicted-outcome: bool,
    confidence-score: uint,
    actual-outcome: (optional bool)
})

(define-map votes { proposal-id: uint, voter: principal } {
    choice: bool,
    vote-power: uint,
    prediction: bool,
    confidence: uint,
    timestamp: uint
})

(define-map voting-patterns principal {
    consistency-score: uint,
    participation-rate: uint,
    prediction-accuracy: uint,
    voting-frequency: uint,
    influence-score: uint
})

(define-map dao-analytics uint {
    period-start: uint,
    period-end: uint,
    total-participation: uint,
    average-confidence: uint,
    trend-direction: (string-ascii 10),
    volatility-index: uint,
    prediction-success-rate: uint
})

;; Private Functions
(define-private (calculate-voting-power (reputation uint) (streak uint))
    (+ reputation (/ (* streak u10) u100))
)

(define-private (update-member-stats (member principal) (correct-prediction bool))
    (let (
        (current-stats (default-to {
            reputation: u100,
            total-votes: u0,
            correct-predictions: u0,
            voting-streak: u0,
            last-activity: u0,
            member-since: stacks-block-height,
            voting-power: u100
        } (map-get? members member)))
    )
        (map-set members member {
            reputation: (if correct-prediction 
                (+ (get reputation current-stats) u10)
                (if (> (get reputation current-stats) u5)
                    (- (get reputation current-stats) u5)
                    u0
                )
            ),
            total-votes: (+ (get total-votes current-stats) u1),
            correct-predictions: (if correct-prediction 
                (+ (get correct-predictions current-stats) u1)
                (get correct-predictions current-stats)
            ),
            voting-streak: (if correct-prediction 
                (+ (get voting-streak current-stats) u1)
                u0
            ),
            last-activity: stacks-block-height,
            member-since: (get member-since current-stats),
            voting-power: (calculate-voting-power 
                (get reputation current-stats) 
                (get voting-streak current-stats)
            )
        })
    )
)

(define-private (calculate-prediction-confidence (yes-votes uint) (no-votes uint) (total-members uint))
    (let (
        (total-votes (+ yes-votes no-votes))
        (safe-total-members (if (> total-members u0) total-members u1))
        (participation-rate (/ (* total-votes u100) safe-total-members))
        (vote-margin (if (> yes-votes no-votes) 
            (- yes-votes no-votes) 
            (- no-votes yes-votes)
        ))
        (safe-total-votes (if (> total-votes u0) total-votes u1))
        (margin-percentage (/ (* vote-margin u100) safe-total-votes))
    )
        (if (> (+ participation-rate margin-percentage) u100)
            u100
            (+ participation-rate margin-percentage)
        )
    )
)

(define-private (predict-outcome (yes-votes uint) (no-votes uint) (historical-accuracy uint))
    (let (
        (confidence (calculate-prediction-confidence yes-votes no-votes (var-get dao-total-members)))
        (weighted-yes (* yes-votes confidence))
        (weighted-no (* no-votes confidence))
        (accuracy-modifier (/ historical-accuracy u100))
    )
        {
            prediction: (> weighted-yes weighted-no),
            confidence: (let ((conf-calc (+ confidence (* accuracy-modifier u20))))
                (if (> conf-calc u100) u100 conf-calc)
            )
        }
    )
)

(define-private (analyze-voting-trend (member principal))
    (let (
        (member-data (unwrap! (map-get? members member) false))
        (total-votes (get total-votes member-data))
        (correct-predictions (get correct-predictions member-data))
        (accuracy (if (> total-votes u0) 
            (/ (* correct-predictions u100) total-votes) 
            u50
        ))
        (consistency (if (> (get voting-streak member-data) u100) u100 (get voting-streak member-data)))
        (influence-raw (calculate-voting-power (get reputation member-data) (get voting-streak member-data)))
        (influence (if (> influence-raw u100) u100 influence-raw))
    )
        (map-set voting-patterns member {
            consistency-score: consistency,
            participation-rate: (if (> (* (get total-votes member-data) u10) u100)
                u100
                (* (get total-votes member-data) u10)
            ),
            prediction-accuracy: accuracy,
            voting-frequency: (let (
                (freq-calc (/ (* (get total-votes member-data) u100) 
                    (if (> (- stacks-block-height (get member-since member-data)) u0)
                        (- stacks-block-height (get member-since member-data))
                        u1
                    )
                ))
            )
                (if (> freq-calc u100) u100 freq-calc)
            ),
            influence-score: influence
        })
        true
    )
)

;; Public Functions

;; Member Management
(define-public (register-member)
    (let (
        (caller tx-sender)
    )
        (asserts! (is-none (map-get? members caller)) ERR-ALREADY-EXISTS)
        (map-set members caller {
            reputation: u100,
            total-votes: u0,
            correct-predictions: u0,
            voting-streak: u0,
            last-activity: stacks-block-height,
            member-since: stacks-block-height,
            voting-power: u100
        })
        (var-set dao-total-members (+ (var-get dao-total-members) u1))
        (ok "Member registered successfully")
    )
)

(define-public (update-reputation (member principal) (adjustment int))
    (let (
        (caller tx-sender)
        (current-member (unwrap! (map-get? members member) ERR-NOT-FOUND))
        (new-reputation (if (< adjustment 0)
            (if (>= (get reputation current-member) (- (to-uint adjustment)))
                (- (get reputation current-member) (- (to-uint adjustment)))
                u0
            )
            (+ (get reputation current-member) (to-uint adjustment))
        ))
    )
        (asserts! (is-eq caller CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (map-set members member (merge current-member { reputation: new-reputation }))
        (ok new-reputation)
    )
)

;; Proposal System
(define-public (create-proposal (title (string-ascii 100)) (description (string-ascii 500)) (voting-duration uint))
    (let (
        (proposal-id (var-get next-proposal-id))
        (creator tx-sender)
        (voting-end (+ stacks-block-height voting-duration))
    )
        (asserts! (is-some (map-get? members creator)) ERR-UNAUTHORIZED)
        (asserts! (> voting-duration u0) ERR-INVALID-INPUT)
        (asserts! (< (len title) u101) ERR-INVALID-INPUT)
        (asserts! (< (len description) u501) ERR-INVALID-INPUT)
        
        (map-set proposals proposal-id {
            creator: creator,
            title: title,
            description: description,
            yes-votes: u0,
            no-votes: u0,
            total-votes: u0,
            created-at: stacks-block-height,
            voting-end: voting-end,
            status: "active",
            predicted-outcome: true,
            confidence-score: u50,
            actual-outcome: none
        })
        
        (var-set next-proposal-id (+ proposal-id u1))
        (var-set dao-total-proposals (+ (var-get dao-total-proposals) u1))
        (ok proposal-id)
    )
)

(define-public (cast-vote (proposal-id uint) (choice bool) (prediction bool))
    (let (
        (voter tx-sender)
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (member-data (unwrap! (map-get? members voter) ERR-UNAUTHORIZED))
        (vote-key { proposal-id: proposal-id, voter: voter })
        (voting-power (get voting-power member-data))
    )
        (asserts! (< stacks-block-height (get voting-end proposal)) ERR-VOTING-CLOSED)
        (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
        (asserts! (is-eq (get status proposal) "active") ERR-VOTING-CLOSED)
        (asserts! (>= (get reputation member-data) u10) ERR-INSUFFICIENT-REPUTATION)
        
        ;; Record the vote
        (map-set votes vote-key {
            choice: choice,
            vote-power: voting-power,
            prediction: prediction,
            confidence: (let ((conf-calc (/ (get reputation member-data) u2)))
                (if (> conf-calc u100) u100 conf-calc)
            ),
            timestamp: stacks-block-height
        })
        
        ;; Update proposal vote counts
        (map-set proposals proposal-id (merge proposal {
            yes-votes: (if choice (+ (get yes-votes proposal) voting-power) (get yes-votes proposal)),
            no-votes: (if choice (get no-votes proposal) (+ (get no-votes proposal) voting-power)),
            total-votes: (+ (get total-votes proposal) voting-power)
        }))
        
        (var-set dao-total-votes (+ (var-get dao-total-votes) u1))
        (ok "Vote cast successfully")
    )
)

(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (caller tx-sender)
        (yes-votes (get yes-votes proposal))
        (no-votes (get no-votes proposal))
        (actual-outcome (> yes-votes no-votes))
        (prediction-data (predict-outcome yes-votes no-votes (var-get prediction-accuracy)))
    )
        (asserts! (or (is-eq caller (get creator proposal)) (is-eq caller CONTRACT-OWNER)) ERR-UNAUTHORIZED)
        (asserts! (>= stacks-block-height (get voting-end proposal)) ERR-INVALID-TIME)
        (asserts! (is-eq (get status proposal) "active") ERR-VOTING-CLOSED)
        
        ;; Update proposal with final results
        (map-set proposals proposal-id (merge proposal {
            status: "finalized",
            actual-outcome: (some actual-outcome),
            predicted-outcome: (get prediction prediction-data),
            confidence-score: (get confidence prediction-data)
        }))
        
        ;; Update prediction accuracy
        (let (
            (prediction-correct (is-eq actual-outcome (get prediction prediction-data)))
            (current-accuracy (var-get prediction-accuracy))
        )
            (var-set prediction-accuracy 
                (if prediction-correct
                    (if (> (+ current-accuracy u5) u100) u100 (+ current-accuracy u5))
                    (if (> current-accuracy u5) (- current-accuracy u5) u0)
                )
            )
        )
        
        (ok actual-outcome)
    )
)

;; Analytics Functions
(define-public (analyze-voting-patterns (member principal))
    (begin
        (asserts! (is-some (map-get? members member)) ERR-NOT-FOUND)
        (analyze-voting-trend member)
        (ok "Analysis complete")
    )
)

(define-public (predict-vote-outcome (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (prediction (predict-outcome 
            (get yes-votes proposal) 
            (get no-votes proposal) 
            (var-get prediction-accuracy)
        ))
    )
        (map-set proposals proposal-id (merge proposal {
            predicted-outcome: (get prediction prediction),
            confidence-score: (get confidence prediction)
        }))
        (ok prediction)
    )
)

(define-public (calculate-trend-score (period-start uint) (period-end uint))
    (let (
        (total-members (var-get dao-total-members))
        (total-votes (var-get dao-total-votes))
        (accuracy (var-get prediction-accuracy))
        (participation (if (> total-members u0) (/ (* total-votes u100) total-members) u0))
        (trend-direction (if (> accuracy u50) "bullish" "bearish"))
        (volatility (if (> total-votes u10) 
            (let ((vol-calc (/ total-votes u10)))
                (if (> vol-calc u100) u100 vol-calc)
            )
            u100
        ))
    )
        (map-set dao-analytics period-start {
            period-start: period-start,
            period-end: period-end,
            total-participation: participation,
            average-confidence: accuracy,
            trend-direction: trend-direction,
            volatility-index: volatility,
            prediction-success-rate: accuracy
        })
        (ok {
            participation: participation,
            confidence: accuracy,
            trend: trend-direction,
            volatility: volatility
        })
    )
)

;; Read-only functions
(define-read-only (get-member-info (member principal))
    (map-get? members member)
)

(define-read-only (get-proposal-stats (proposal-id uint))
    (map-get? proposals proposal-id)
)

(define-read-only (get-vote-info (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-voting-pattern (member principal))
    (map-get? voting-patterns member)
)

(define-read-only (get-dao-analytics (period uint))
    (map-get? dao-analytics period)
)

(define-read-only (get-dao-summary)
    {
        total-members: (var-get dao-total-members),
        total-proposals: (var-get dao-total-proposals),
        total-votes: (var-get dao-total-votes),
        prediction-accuracy: (var-get prediction-accuracy),
        next-proposal-id: (var-get next-proposal-id)
    }
)

;; title: dao-analytics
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

