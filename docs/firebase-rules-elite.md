# Firebase rules — elite-rules branch (NOT deployed)

Status: implemented and tested locally on branch `elite-rules` only.
Nothing here has been deployed, and no production data was touched.
Deploying these rules is a separate step that needs Mohamed's
explicit approval plus the compatibility checks at the bottom.

## P0 fixed: weekRollups could be deleted by any owner/manager

The published rules said:

```
allow read, write: if isManager() || (isOwner(uid) && notBlocked(uid));
allow delete: if false;
```

In Firestore, `write` means create + update + **delete**, and rules
are OR-ed — an `allow ...: if false` never subtracts a grant. So the
permanent salary record was client-deletable despite the comment
claiming otherwise. The new rules never use `write`; every
collection lists `get/list/create/update/delete` explicitly, and
`weekRollups` delete is denied for everyone. The same latent bug
class applied to `orders`/`summaries` (delete was intended there,
so it was invisible).

## Driver writing his own salary summary — what rules can and cannot do

The app has no server: the driver app computes its day summary and
week rollup and uploads them. Any rule that simply denied owner
writes to `summaries`/`weekRollups` would break the current
single-office trial outright (sync, backfill, rollup refresh all
write as the owner).

What the new rules DO enforce, backward-compatibly:

- Shape + sanity: doc id must equal `dateKey`/`weekKey`, counts and
  amounts must be non-negative and bounded, `expireAt` (when
  present) must be a timestamp, rollups must never carry `expireAt`.
- Arithmetic consistency: a summary's `salaryTotal` must equal its
  own components under either pricing mode (fixed price or
  per-order earnings, mirroring `computeDaySalary`); a rollup's
  `salaryTotal` must equal `salaryBase + adjustmentsTotal`. A total
  typed independently of its components is rejected.
  (`salaryBase` is deliberately NOT equated to the rollup component
  sum: in per-order mode `ordersAmount` does not carry time-based
  earnings, so that equality would reject legitimate rollups.)
- No forged manager stamp: a driver cannot set
  `editedByManagerUid` to anything but empty/unchanged.
- Payroll freeze gate: if a manager (or the console) sets
  `locked: true` on a summary/order/rollup doc, the owner can no
  longer update or delete it; managers still can (including
  unlocking). No existing doc is locked, so the trial is
  unaffected. Caution: do not lock detail docs that the owner's
  old-week purge still needs to delete — the purge batch will fail
  until a manager unlocks them. Lock the rollup for payroll; lock
  details only when purge is no longer expected.
- Adjustments (the manager-issued bonus/deduction lines) were
  already manager-only; manager updates are now shape-validated and
  `createdBy` must be the calling manager.

Residual risk, honestly: a **modified client** can still upload
inflated-but-consistent components (e.g. more orders at the real
price). Rules cannot distinguish that from a real day without a
trusted computation. The real fix is server-side recomputation —
a Cloud Function (or equivalent backend) that recomputes summaries
and rollups from order records, with rules then denying direct
owner writes to salary docs. That needs a billing-enabled project
decision and is a post-trial gate, not done here.

## officeId tenancy groundwork

- `users/{uid}.officeId` (string, ≤64 chars, empty = unassigned).
  Assigned only by a manager (same-office rule below) or the
  console; the owner can never set/change it, and profile creation
  cannot pre-assign it. The app carries it in `CloudAccount`
  (`copyWith` preservation) so profile full-set writes do not wipe
  an assignment. A legacy app build that does not know the field
  may *drop* it on a full-set write — allowed by the rules so old
  builds keep working; the assignment simply does not stick until
  that device updates.
- Manager access to another user's subcollections
  (orders/summaries/adjustments/weekRollups), profile updates, and
  direct profile `get` requires same office **when both sides have
  an officeId**. Either side empty = allowed, which keeps the
  current single-office trial (everyone unassigned) working.
- Profile `list` is still manager-wide. Firestore rules are not
  filters: a list rule that depends on each doc's `officeId` denies
  the manager dashboard's unfiltered `users` query. Strict
  isolation gate, in order: (1) assign every profile an officeId,
  (2) ship an app build whose manager list/watch queries
  `where('officeId', isEqualTo: myOfficeId)`, (3) only then tighten
  the list rule. Until then a manager of office A can still list
  profiles (including payout/location fields) of office B, though
  he cannot read their salary subcollections or edit them.

## Login lookup email exposure

`usernames/{username}` and `phones/{sha256(phone)}` are readable
without sign-in and return `{email, uid}` — that is how pre-auth
username/phone login resolves an identifier to the Auth email.
Anyone who knows (or guesses) a username, or computes the unsalted
SHA-256 of a phone number, learns the account email. Rules cannot
hide the email field while the client needs it to call
`signInWithEmailAndPassword`, and requiring auth would break login
itself.

Mitigations in this branch: lookup docs are shape-locked to exactly
`{email, uid}` / `{username, uid}` with size caps, list stays
denied, writes stay create-only and owner-bound — no extra PII can
be stuffed into a world-readable doc.

Real fix options (post-trial, needs a decision): (a) a callable
Cloud Function that resolves identifier → email behind App Check +
rate limiting, with lookup `get` then denied to clients; or
(b) synthetic per-account emails derived from the username so no
lookup doc is needed at all (migration for existing accounts).
Also enable Firebase App Check and Auth rate-limiting in the
console regardless.

## Live location expiry

`updateLiveLocation` now also writes `lastLocationExpiresAtMillis`
(now + 2 hours, `liveLocationExpiryMillis`); tracking rewrites it
while the driver works. Rules range-validate lat/lng and the
expiry horizon. `signOut` best-effort deletes the location fields
before ending the session. Readers must treat a position past its
expiry as absent (`isLiveLocationFresh`, with a legacy fallback
horizon for docs written before the field existed). This is a
staleness signal only — **never enable a TTL policy on
`users/{uid}`**, it would delete the whole profile.

## Profile self-edit hardening

Owner updates can no longer change `email`, `blocked`/`blockedAt`/
`blockedBy`, or `officeId` (drop-only for legacy builds, above),
cannot forge the manager stamp, and `mustChangePassword` may only
move true → false. Creation cannot be pre-blocked/pre-flagged/
pre-assigned. Residual: rules cannot verify the Auth password was
actually changed before `mustChangePassword` clears — that needs
custom claims set by a backend. A console-created profile doc that
lacks an `email` field will now reject owner profile saves until
the console fills it in.

## Diagnostics privacy

`AppLogService` redacts centrally before persisting and again on
decode (so older stored entries are redacted on read/export):
secrets (`password=`/`token=`/Bearer …), URL query strings,
emails, Egyptian mobile numbers, coordinate pairs, and long hex
strings. Share handling logs payload/label **lengths** instead of
raw customer address text (the in-app failure dialog still shows
the user their own received text). Trade-off: a shared log no
longer shows the exact share text that failed to parse — length +
extraction outcome remain.

## firebase.json / emulator

`firebase.json` + `firestore.indexes.json` (empty) wire the rules
file and local emulators (Firestore 8080, Auth 9099, UI off).
There is deliberately **no `.firebaserc`**: no default project, so
nothing can deploy to production by accident. Emulator/tests run
against `--project demo-deliveryflow`; a real deploy must name
`--project <id>` explicitly and needs Mohamed's approval.

Rules tests live in `rules-tests/` (emulator, `@firebase/rules-unit-testing`;
needs Java on PATH — not runnable in the sandbox where this branch
was prepared, run `cd rules-tests && npm install && npm test` on a
machine with Java before deploying) plus a static guard in
`test/elite_rules_test.dart` that runs with the normal Flutter test
suite and fails if a `write` grant or a weekRollups delete grant
ever creeps back.

## Compatibility checklist before any deploy

1. Ship the app build from this branch first (officeId carriage,
   location expiry, sign-out clear) — rules are backward-compatible
   with the old build, but office assignments only stick and
   location expiry only appears once devices update.
2. Confirm no profile doc in production lacks `email` (console-made
   docs) — owner saves would be rejected until filled.
3. Confirm manager dashboard list/watch still work in the emulator
   suite (run it first, above) and on a trial device against a **test**
   project before production.
4. Legacy summary docs missing components: stamping `expireAt` on
   a doc whose stored total does not match its components will now
   be rejected. App-written docs always carry the full shape.
5. Do not lock detail docs the owner purge still needs (above).
6. TTL policies stay console-managed: `orders`/`summaries`/
   `adjustments` on `expireAt` only — never `weekRollups`, never
   `users`.
