## 16. OFFLINE-FIRST & SYNC RULES

- Works offline: view assigned data, create WIR drafts, run sand-cone tests, capture photos/GPS, edit notes, record review decisions (see section 9), view cached map region.
- Persistent outbox with idempotency keys, retry/backoff, visible per-item sync status. Conflict policy: server-authoritative for status/approval/progress; field-level merge for notes/comments; last-write-wins with audit for other fields; unresolved conflicts appear in "Needs attention", never silently lost.
- Delta sync via server version counters. Realtime subscriptions scoped to the user's projects (no constant polling).
- Performance: heavy work in isolates; cursor-paginated lists; images cached and downsized; measured performance checklist on a low-end Android with fixes before sign-off.
