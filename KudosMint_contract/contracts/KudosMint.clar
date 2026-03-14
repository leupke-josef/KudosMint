;; title: KudosMint
;; version: 1.0.0
;; summary: Industry-award nominations and professional achievement recognition
;; description: KudosMint facilitates industry-award nominations and professional
;;   achievement recognition through community consensus. Users can create award
;;   categories, nominate professionals, vote on nominees, and finalize winners.

;; ============================================================
;; Constants
;; ============================================================

;; Contract deployer is the admin
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-EXISTS (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-VOTED (err u103))
(define-constant ERR-VOTING-CLOSED (err u104))
(define-constant ERR-VOTING-STILL-OPEN (err u105))
(define-constant ERR-SELF-NOMINATION (err u106))
(define-constant ERR-ALREADY-FINALIZED (err u107))
(define-constant ERR-INVALID-INPUT (err u108))
(define-constant ERR-NOMINEE-NOT-FOUND (err u109))

;; Award status
(define-constant STATUS-OPEN u1)
(define-constant STATUS-CLOSED u2)
(define-constant STATUS-FINALIZED u3)

;; ============================================================
;; Data Variables
;; ============================================================

;; Auto-incrementing IDs
(define-data-var next-award-id uint u1)
(define-data-var next-nomination-id uint u1)

;; Total counts for stats
(define-data-var total-votes-cast uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

;; Award categories (e.g., "Best Developer", "Innovation Leader")
(define-map awards
  { award-id: uint }
  {
    title: (string-ascii 64),
    description: (string-ascii 256),
    creator: principal,
    status: uint,
    created-at: uint,
    deadline: uint,
    nomination-count: uint,
    winner: (optional principal)
  }
)

;; Nominations within an award
(define-map nominations
  { nomination-id: uint }
  {
    award-id: uint,
    nominee: principal,
    nominator: principal,
    reason: (string-ascii 256),
    vote-count: uint,
    created-at: uint
  }
)

;; Track which nomination-id belongs to an award+nominee pair (for lookups)
(define-map award-nominee-index
  { award-id: uint, nominee: principal }
  { nomination-id: uint }
)

;; Track votes: one vote per voter per award
(define-map voter-record
  { award-id: uint, voter: principal }
  { nomination-id: uint }
)

;; Professional achievement profile - lifetime stats per principal
(define-map profiles
  { user: principal }
  {
    awards-won: uint,
    nominations-received: uint,
    nominations-given: uint,
    votes-cast: uint
  }
)

;; Admin list (contract owner can add co-admins)
(define-map admins
  { admin: principal }
  { active: bool }
)

;; ============================================================
;; Private Functions
;; ============================================================

;; Check if caller is admin or contract owner
(define-private (is-admin (caller principal))
  (or
    (is-eq caller CONTRACT-OWNER)
    (default-to false (get active (map-get? admins { admin: caller })))
  )
)

;; Get or initialize a user profile
(define-private (get-or-create-profile (user principal))
  (default-to
    { awards-won: u0, nominations-received: u0, nominations-given: u0, votes-cast: u0 }
    (map-get? profiles { user: user })
  )
)

;; ============================================================
;; Public Functions
;; ============================================================

;; --- Admin Management ---

;; Add a co-admin (only contract owner)
(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set admins { admin: new-admin } { active: true }))
  )
)

;; Remove a co-admin (only contract owner)
(define-public (remove-admin (admin-to-remove principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set admins { admin: admin-to-remove } { active: false }))
  )
)

;; --- Award Category Management ---

;; Create a new award category (admins only)
(define-public (create-award
    (title (string-ascii 64))
    (description (string-ascii 256))
    (deadline uint)
  )
  (let
    (
      (award-id (var-get next-award-id))
    )
    ;; Only admins can create awards
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    ;; Deadline must be in the future
    (asserts! (> deadline stacks-block-height) ERR-INVALID-INPUT)
    ;; Title must not be empty
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)

    (map-set awards
      { award-id: award-id }
      {
        title: title,
        description: description,
        creator: tx-sender,
        status: STATUS-OPEN,
        created-at: stacks-block-height,
        deadline: deadline,
        nomination-count: u0,
        winner: none
      }
    )
    (var-set next-award-id (+ award-id u1))
    (ok award-id)
  )
)

;; Close nominations/voting for an award early (admins only)
(define-public (close-award (award-id uint))
  (let
    (
      (award (unwrap! (map-get? awards { award-id: award-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status award) STATUS-OPEN) ERR-VOTING-CLOSED)
    (map-set awards
      { award-id: award-id }
      (merge award { status: STATUS-CLOSED })
    )
    (ok true)
  )
)

;; --- Nominations ---

;; Nominate a professional for an award
(define-public (nominate
    (award-id uint)
    (nominee principal)
    (reason (string-ascii 256))
  )
  (let
    (
      (award (unwrap! (map-get? awards { award-id: award-id }) ERR-NOT-FOUND))
      (nom-id (var-get next-nomination-id))
      (nominator-profile (get-or-create-profile tx-sender))
      (nominee-profile (get-or-create-profile nominee))
    )
    ;; Award must be open
    (asserts! (is-eq (get status award) STATUS-OPEN) ERR-VOTING-CLOSED)
    ;; Deadline not passed
    (asserts! (<= stacks-block-height (get deadline award)) ERR-VOTING-CLOSED)
    ;; Cannot nominate yourself
    (asserts! (not (is-eq tx-sender nominee)) ERR-SELF-NOMINATION)
    ;; Cannot nominate the same person twice for the same award
    (asserts! (is-none (map-get? award-nominee-index { award-id: award-id, nominee: nominee })) ERR-ALREADY-EXISTS)

    ;; Store nomination
    (map-set nominations
      { nomination-id: nom-id }
      {
        award-id: award-id,
        nominee: nominee,
        nominator: tx-sender,
        reason: reason,
        vote-count: u0,
        created-at: stacks-block-height
      }
    )

    ;; Index for lookups
    (map-set award-nominee-index
      { award-id: award-id, nominee: nominee }
      { nomination-id: nom-id }
    )

    ;; Update award nomination count
    (map-set awards
      { award-id: award-id }
      (merge award { nomination-count: (+ (get nomination-count award) u1) })
    )

    ;; Update profiles
    (map-set profiles { user: tx-sender }
      (merge nominator-profile { nominations-given: (+ (get nominations-given nominator-profile) u1) })
    )
    (map-set profiles { user: nominee }
      (merge nominee-profile { nominations-received: (+ (get nominations-received nominee-profile) u1) })
    )

    (var-set next-nomination-id (+ nom-id u1))
    (ok nom-id)
  )
)

;; --- Voting ---

;; Vote for a nominee (one vote per voter per award)
(define-public (vote (award-id uint) (nomination-id uint))
  (let
    (
      (award (unwrap! (map-get? awards { award-id: award-id }) ERR-NOT-FOUND))
      (nomination (unwrap! (map-get? nominations { nomination-id: nomination-id }) ERR-NOMINEE-NOT-FOUND))
      (voter-profile (get-or-create-profile tx-sender))
    )
    ;; Award must be open
    (asserts! (is-eq (get status award) STATUS-OPEN) ERR-VOTING-CLOSED)
    ;; Deadline not passed
    (asserts! (<= stacks-block-height (get deadline award)) ERR-VOTING-CLOSED)
    ;; Nomination must belong to this award
    (asserts! (is-eq (get award-id nomination) award-id) ERR-INVALID-INPUT)
    ;; One vote per voter per award
    (asserts! (is-none (map-get? voter-record { award-id: award-id, voter: tx-sender })) ERR-ALREADY-VOTED)

    ;; Record the vote
    (map-set voter-record
      { award-id: award-id, voter: tx-sender }
      { nomination-id: nomination-id }
    )

    ;; Increment vote count on the nomination
    (map-set nominations
      { nomination-id: nomination-id }
      (merge nomination { vote-count: (+ (get vote-count nomination) u1) })
    )

    ;; Update voter profile
    (map-set profiles { user: tx-sender }
      (merge voter-profile { votes-cast: (+ (get votes-cast voter-profile) u1) })
    )

    ;; Update global vote counter
    (var-set total-votes-cast (+ (var-get total-votes-cast) u1))

    (ok true)
  )
)

;; --- Finalization ---

;; Finalize an award by declaring a winner (admins only)
(define-public (finalize-award (award-id uint) (winning-nomination-id uint))
  (let
    (
      (award (unwrap! (map-get? awards { award-id: award-id }) ERR-NOT-FOUND))
      (nomination (unwrap! (map-get? nominations { nomination-id: winning-nomination-id }) ERR-NOMINEE-NOT-FOUND))
      (winner (get nominee nomination))
      (winner-profile (get-or-create-profile winner))
    )
    ;; Only admins
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    ;; Cannot finalize if already finalized
    (asserts! (not (is-eq (get status award) STATUS-FINALIZED)) ERR-ALREADY-FINALIZED)
    ;; Nomination must belong to this award
    (asserts! (is-eq (get award-id nomination) award-id) ERR-INVALID-INPUT)

    ;; Mark award as finalized with winner
    (map-set awards
      { award-id: award-id }
      (merge award { status: STATUS-FINALIZED, winner: (some winner) })
    )

    ;; Update winner profile
    (map-set profiles { user: winner }
      (merge winner-profile { awards-won: (+ (get awards-won winner-profile) u1) })
    )

    (ok winner)
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Get award details
(define-read-only (get-award (award-id uint))
  (map-get? awards { award-id: award-id })
)

;; Get nomination details
(define-read-only (get-nomination (nomination-id uint))
  (map-get? nominations { nomination-id: nomination-id })
)

;; Get nomination by award and nominee
(define-read-only (get-nomination-by-nominee (award-id uint) (nominee principal))
  (match (map-get? award-nominee-index { award-id: award-id, nominee: nominee })
    index-entry (map-get? nominations { nomination-id: (get nomination-id index-entry) })
    none
  )
)

;; Check if a user has voted for a specific award
(define-read-only (has-voted (award-id uint) (voter principal))
  (is-some (map-get? voter-record { award-id: award-id, voter: voter }))
)

;; Get which nomination a voter voted for
(define-read-only (get-vote (award-id uint) (voter principal))
  (map-get? voter-record { award-id: award-id, voter: voter })
)

;; Get a user's profile
(define-read-only (get-profile (user principal))
  (map-get? profiles { user: user })
)

;; Check if an address is admin
(define-read-only (is-admin-check (account principal))
  (is-admin account)
)

;; Get the current award counter (next ID to be assigned)
(define-read-only (get-next-award-id)
  (var-get next-award-id)
)

;; Get the current nomination counter
(define-read-only (get-next-nomination-id)
  (var-get next-nomination-id)
)

;; Get total votes cast across all awards
(define-read-only (get-total-votes)
  (var-get total-votes-cast)
)

;; Check if an award's voting deadline has passed
(define-read-only (is-deadline-passed (award-id uint))
  (match (map-get? awards { award-id: award-id })
    award (> stacks-block-height (get deadline award))
    false
  )
)

;; Get the winner of a finalized award
(define-read-only (get-winner (award-id uint))
  (match (map-get? awards { award-id: award-id })
    award (get winner award)
    none
  )
)
