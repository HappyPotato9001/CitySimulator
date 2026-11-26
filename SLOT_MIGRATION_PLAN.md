# City slots and legacy-copy implementation plan

The pure key/index/lease core and a DataStore wrapper are implemented. This layer reads only the slot index and per-slot lock keys; it does not access existing city blobs. Slot activation, migration, UI, save routing, and Studio verification remain pending. Current keys: city store `CitySimulator_City_v1`, legacy city key `u_<UserId>`, lock store `CitySimulator_Lock_v1`, legacy lock key `u_<UserId>`.

## Proposed storage

- Keep the legacy city value at `CitySimulator_City_v1 / u_<UserId>` indefinitely. Never delete, rewrite, or migrate it in place.
- Store new city blobs in the existing city store under `u_<UserId>_s<1..3>`.
- Store a small index in `CitySimulator_SlotIndex_v1 / u_<UserId>`. Each entry contains slot number, filtered display name, population summary, `lastSavedAt`, save schema version, app version, and a migration state. Empty slots are explicit and do not load city blobs. Implemented core validates three entries and wrappers expose index read, summary update, and per-slot lease acquire/refresh/release.
- Reuse the existing lock store with distinct keys `u_<UserId>_s<slot>` for slot writers. Keep `u_<UserId>` as the legacy lock key during migration to coordinate with older servers that still use the old code.
- Keep the app version at `0.1.0` until slot selection lands; bump to `0.2.0` only with the slot feature release, as requested. Do not bump save schema unless a required persisted field cannot be added optionally.

## Menu/session flow

1. A joining player receives a small, server-validated slot-index request. The player sees New City, Load City, Settings, Credits, and an original project title before their world is loaded.
2. The first player selects a slot. The server validates 1–3, acquires the per-slot lock, loads/validates only that blob, then initializes the shared city. A guest joining an already active server joins that world and does not load their own slots.
3. Guest build permission remains false by default and remains session-only. Existing host-leave behavior remains save-and-end; no guest save is promoted.
4. Summary names are broadcast-filtered before storage and when loaded from the index. If filtering fails, use a generic slot label; never expose unfiltered stored text.
5. Slot-index summaries update only after a verified successful city-blob save. If the summary update fails, the city blob remains valid and the index is stale-but-recoverable; opening the slot can refresh its summary.

## Legacy copy protocol

1. If the index says slot 1 migration is complete, skip. Otherwise acquire the legacy lock `u_<UserId>` and the slot-1 lock. If either lock is held, return a retry message; do not bypass the lease.
2. Read the legacy value. Validate/migrate a copy in memory; do not mutate or write the legacy key. If unreadable, stop and preserve it.
3. Read slot 1. If it contains a valid city, never overwrite it. If it is empty, write the validated copy using a conditional write that refuses an existing value.
4. Include the approved additive marker `{migration = {sourceKey, sourceSchemaVersion, copyId}}`. `copyId` is deterministic from source key, original schema version, canonical normalized size, and Adler-32 checksum.
5. Read slot 1 back, validate owner/schema/marker, remove the marker from a copy, and compare canonical serialized fields to the normalized legacy copy. Only then update the index to mark migration complete and include the filtered summary.
6. If the city write succeeds but the index write fails, retain both city data and legacy data, leave the index unmarked, and retry later. On retry, recognize and verify the same slot-1 copy; do not duplicate or replace it.
7. If slot 1 already has a valid user-created save while legacy data also exists, do not overwrite either. Present an explicit conflict state for user resolution.
8. Release acquired locks in all success/failure paths. Keep the legacy key as backup with no cleanup path until the owner separately approves cleanup.

## Approved menu and deletion behavior

- New City is only valid for an empty slot; occupied slots offer Load and Delete.
- Delete requires typing the slot city name and moves the blob into a `deleted` backup key with a 30-day minimum retention. No hard-delete path is allowed. Restore is performed by the owner using the recovery runbook.
- Slot locks are per player and slot. A held lease returns a plain message and is never stolen before expiry.
- Failed load presents Retry and Back and cannot save to that slot.
- The title screen shows only index summaries and does not load full city blobs.

The user approved the marker shape. The pure retry-safe protocol and server DataStore adapter are implemented; they are not yet invoked from the startup path. The legacy source key is read-only in this protocol.

## Required checks before release

- Test v1/v2/v3/v4 and corrupt legacy blobs; verify old-key bytes remain unchanged.
- Test simultaneous old-code/new-code server locks and two new-code sessions attempting one owner+slot.
- Inject failures before slot write, after slot write, during read-back, and before/after index update. Retry each and prove idempotence.
- Confirm an existing valid slot 1 wins over legacy data without being overwritten, and the player sees a clear resolution message.
- Run the full procedures in `TEST_PLAN.md` using disposable accounts and a separate published experience.

