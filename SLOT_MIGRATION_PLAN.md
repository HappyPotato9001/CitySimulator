# City slots and legacy-copy implementation plan

The pure key/index/lease core, DataStore wrapper, slot activation, title menu, save routing, soft delete, and legacy migration are implemented in source. Roblox Studio integration remains unverified. Current keys: city store `CitySimulator_City_v1`, legacy city key `u_<UserId>`, lock store `CitySimulator_Lock_v1`, legacy lock key `u_<UserId>`.

## Implemented storage

- The legacy value remains at `CitySimulator_City_v1 / u_<UserId>` and is read-only.
- New city blobs use the same store under `u_<UserId>_s<1..3>`.
- The index uses `CitySimulator_SlotIndex_v1 / u_<UserId>`. Each slot contains number, filtered display name, population summary, `lastSavedAt`, save schema version, app version, and migration state. Empty slots are explicit. Menu summaries do not load full blobs. Implemented core validates entries and wrappers expose index read, summary update, and per-slot lease acquire/refresh/release.
- New slot locks use `u_<UserId>_s<slot>`. Migration coordinates with the old lock key `u_<UserId>` and holds the same token in both keys while copying.
- App version is `0.2.0` after the source implementation steps 1–5. No save-schema version bump was required; the migration marker is additive.

## Menu/session flow implementation

1. A joining player receives a small, server-validated slot-index request. The player sees New City, Load City, Settings, Credits, and the provisional project title `City Foundry` before their world is loaded.
2. The first player selects a slot. The server validates 1–3, acquires the per-slot lock, loads/validates only that blob, then initializes the shared city. A guest joining an already active server joins that world and does not load their own slots.
3. Guest build permission remains false by default and remains session-only. Existing host-leave behavior remains save-and-end; no guest save is promoted.
4. Summary names are broadcast-filtered before storage and when loaded from the index. If filtering fails, use a generic slot label; never expose unfiltered stored text.
5. Slot-index summaries update only after a successful city-blob save. If the summary update fails, the city blob remains valid and the index is stale; Load performs a verified repair path without overwriting the blob.

Implemented in source; the procedures in `TEST_PLAN.md` still need Roblox Studio runs.

## Legacy copy protocol

1. If the index says complete, do not recopy. A completed summary immediately returns without accessing the stage. Otherwise acquire the legacy lock `u_<UserId>` and slot-1 lock. If either is held, return a retry message; never bypass the lease.
2. Before reading the legacy value, check the index and slot 1. If slot 1 contains data without an active `copying` record, stop with a conflict and change neither value.
3. Read and validate the legacy value, normalize it in memory, and compute deterministic `copyId` from the source key, source schema version, and canonical checksum. Check actual Roblox JSON byte size for both the stage and marked slot values; reject values at or above 4 MiB.
4. Write the normalized markerless value to the deterministic staging key, then read it back and verify canonical byte size plus checksum. Next, write and verify index state `migrationState = "copying"` with copyId, stage key, checksum, canonical byte size, and source schema version. Slot 1 remains unavailable while this state is present.
5. Conditionally write the markerless stage value into empty slot 1. Read it back and verify byte size plus checksum before adding `{migration = {sourceKey, sourceSchemaVersion, copyId}}` with conditional `UpdateAsync`. Read back and verify the marked value.
6. Write and read-verify the occupied completion summary. Step g is **retained, cleanup deferred**. Record optional `retained = true` alongside the staging key and checksum. An absent flag means retention is unknown. Never load, display, or autosave a stage.
7. If the index says `copying`, retry only from the recorded stage. Missing/corrupt stage data or a slot value whose markerless checksum differs from the recorded checksum fails closed, asks the player to retry/contact support, and never rereads legacy or overwrites either value.
8. The legacy key is never written or deleted. A crash before `copying` may leave an unreferenced stage; these orphan keys are not auto-deleted and require the manual runbook below.

## Approved menu and deletion behavior

- New City is only valid for an empty slot; occupied slots offer Load and Delete. Creating a New City over a verified delete tombstone uses `SlotDeletionCore.replaceTombstoneTransform` inside `UpdateAsync` (never `GetAsync` followed by `RemoveAsync`) so a concurrent restore cancels the write safely.
- Delete requires typing the slot city name, verifies a unique backup under `SlotDeletionCore.backupKey` (`<= 50` chars even for 16-digit UserIds), then atomically replaces the slot blob with a recovery tombstone using a pure conditional `UpdateAsync` (fresh reads with `UseCache = false`). It never hard-deletes a backup; retention is at least 30 days. A retry completes the index update if interrupted after the tombstone, and repeating a completed delete changes nothing.
- While slot 1 has `migrationState == "copying"`, both `SaveDataService` (Load/New/autosave) and `TitleMenuController` block opening slot 1 and show `"Finishing your city upgrade"`.
- Slot locks are per player and slot. A held lease returns a plain message and is never stolen before expiry; rejected lease `UpdateAsync` calls return `nil` so contending servers never write over an active lease.
- Failed load presents Retry and Back and cannot save to that slot.
- The title screen shows only index summaries and does not load full city blobs.

The committed older validator accepts and returns unknown fields, including retained. An older writer rebuilding a summary can drop that field. Use the deterministic-key fallback in PUBLISHING.md before manual cleanup. New validators reject false and nonboolean retained values. Missing remains valid. Other unknown fields retain the historical read behavior.

The user approved the marker shape. The pure retry-safe protocol and server DataStore adapter are implemented and invoked before the title menu displays. The legacy source key is read-only. The server still needs the separate published-experience migration checks in `TEST_PLAN.md`.

## Required checks before release

- Test v1/v2/v3/v4 and corrupt legacy blobs; verify old-key bytes remain unchanged.
- Test simultaneous old-code/new-code server locks and two new-code sessions attempting one owner+slot.
- Inject failures before slot write, after slot write, during read-back, and before/after index update. Retry each and prove idempotence.
- Confirm an existing valid slot 1 wins over legacy data without being overwritten, and the player sees a clear resolution message.
- Run the full procedures in `TEST_PLAN.md` using disposable accounts and a separate published experience.

## Deleted-slot recovery runbook

1. Close every server session for the owner and preserve the slot index plus the original `CitySimulator_City_v1` keys.
2. The deleted slot key contains a tombstone with the recovery key, canonical checksum/byte size, deletedAt, app version, and schema version. Read that exact backup key from `CitySimulator_City_v1`; validate owner, schema, and the complete payload before any change.
3. Restore only with `UpdateAsync` if the slot still contains the exact same tombstone (backup key, checksum, byte size, and deletedAt). Return nil for any other slot value. Read back and validate before updating the index. If a new city has reused the slot, do not restore over it.
4. Keep the deleted backup key for at least 30 days after deletion; this build has no automatic cleanup. Never remove the legacy `u_<UserId>` key.
5. Record the backup key, destination key, verification result, and operator in the test-place recovery log. Do not perform this operation against a live player key without a separate reviewed recovery procedure.

## Migration conflict and orphan-stage runbook

- A `copying` index row is a recovery lock on slot 1. Do not load, autosave, clear, or edit the row or slot while it is present.
- If its staging key is missing or fails checksum/size verification, stop. Preserve the legacy key, stage key, index row, and slot value. Do not auto-repair from legacy data.
- If a markerless slot does not match the recorded checksum, preserve both values and record user id, slot, copyId, stage key, checksums/byte sizes, and test experience. Resolve only from verified copies in a private test/recovery place.
- Orphan stage keys with no `copying` or `complete` index reference are never automatically removed. Inspect against the index and known copy metadata; manually remove only after confirming that no active migration references the key. Never delete `u_<UserId>`.
- The old marker-first implementation was committed before these fixes, but no Studio run has occurred in this workspace, so there is no known marked-but-unverified real DataStore value. If test data from that code exists, do not auto-repair: compare its marker to the legacy source and slot payload in a disposable test experience, retain both originals, and use the normal verified-copy procedure only after a human confirms the data.

