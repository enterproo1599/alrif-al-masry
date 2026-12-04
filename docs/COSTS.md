# Cost Model — الريف المصرى (Al-Rif Al-Masry)

> All prices are **DEFAULT list prices observed in December 2026 and must be re-verified at
> purchase**. No credentials or invoices appear here. Costs are planning estimates, not a quote.
> Formulas are deliberately explicit so a changed assumption produces a new number.

## 1. Scale assumptions (from `docs/MASTER_SPEC.md` §1)

| Assumption | Value | Label |
|---|---|---|
| Users | 200 | DEFAULT |
| Contractor companies | 10 | DEFAULT |
| WIRs per working day | 150 | DEFAULT |
| Stations per project | 20,000 | DEFAULT |
| Data lifetime | 5 years | DEFAULT |
| Working days per year | 365 (continuous site calendar) | **ASSUMPTION** |
| Required photos per WIR | 2 | DEFAULT |
| Compressed photo size | 350 KB average | **ASSUMPTION** (max 1600 px, quality 80) |
| PDF size per WIR version | 200 KB average | **ASSUMPTION** |
| PDF versions per WIR | 1.15 (decisions + amendments) | **ASSUMPTION** |
| Field-test photo rate | 20% of WIRs, 1 photo each | **ASSUMPTION** |
| Signature/stamp bytes | 60 KB per decided WIR | **ASSUMPTION** |
| Other attachments/station sheets | 100 KB per WIR | **ASSUMPTION** |
| Storage overhead (versions, thumbnails, temp) | +15% | **ASSUMPTION** |

## 2. Volume formulas

```
WIRs_total          = 150 × 365 × 5                     = 273,750
Photos_total        = 2 × WIRs_total                    = 547,500
Photo_storage_GB    = Photos_total × 0.35 MB / 1000     = 191.6 GB
Fieldtest_photos_GB = 0.20 × WIRs_total × 0.35 / 1000   =  19.2 GB
Signature_GB        = WIRs_total × 0.060 MB / 1000      =  16.4 GB
PDF_GB              = WIRs_total × 1.15 × 0.20 / 1000   =  63.0 GB
Other_GB            = WIRs_total × 0.10 / 1000          =  27.4 GB
Storage_nominal_GB  = 191.6 + 19.2 + 16.4 + 63.0 + 27.4 = 317.6 GB
Storage_planned_GB  = Storage_nominal_GB × 1.15         = 365.2 GB   (5-year, no pruning)
```

### Storage at different photo-retention windows

Photos and field-test photos dominate. Official WIR records/PDFs are kept for the project term;
photo evidence follows the client-approved retention schedule (see `docs/PRIVACY.md`).

| Policy | Photo/field GB | Other GB | Total ×1.15 |
|---|---|---|---|
| Keep all 5 years | 210.8 | 106.8 | **365.2 GB** |
| Photos 36 months | 126.5 | 106.8 | **268.3 GB** |
| Photos 24 months | 84.4 | 106.8 | **219.9 GB** |

## 3. Database size estimate

```
WIR + segments + reviews + audit       ≈ 12 KB/WIR  → 273,750 × 12 KB = 3.3 GB
Stations (3 projects × 20k rows)       ≈ 0.3 KB/row → 60,000 × 0.3 KB  = 18 MB
Geometry, imports, notifications       ≈ 0.8 GB
Sync feed (90-day retention)           ≈ 0.2 GB steady state
Subtotal                                                               ≈ 4.3 GB
With indexes/bloat ×1.5                                                ≈ 6.5 GB
```

- **Free tier 500 MB** is sufficient only for a pilot/demo, not a 5-year production history.
- **Pro includes 8 GB**; the estimate sits near the limit. **DEFAULT recommendation:** start on the
  included 8 GB, alert at 70%, and either archive `audit_log`/old `sync_changes` or add ~8 GB
  ($0.125/GB/month) in year 3–5. Verify with real row sizes after Phase 3.

## 4. Egress estimate (monthly)

```
Photo/PDF viewing: 200 users × 8 views/day × 0.35 MB × 30 = 16.8 GB/month
PDF downloads:     100/day × 0.20 MB × 30                =  0.6 GB/month
Delta sync:        200 users × 3 MB/day × 30             = 18.0 GB/month
Subtotal                                                 ≈ 35.4 GB/month
Peak season ×2                                           ≈ 70.8 GB/month
```

Map tiles are normally fetched from the tile provider, not Supabase storage; offline tile caches
live on the device. If tiles are proxied through Supabase, add their egress and apply the region cap.
**Pro includes 250 GB egress/month**, so the estimate is comfortably inside the plan; **Free includes
5 GB**, which is exhausted in about four days at this scale.

## 5. Scenario costs (monthly, USD)

| Scenario | Fixed | Usage overage | Planning total | Verdict |
|---|---|---|---|---|
| **Free pilot** | $0 | $0 (hard limits: 500 MB DB, 1 GB storage, 5 GB egress; pauses after 7 inactive days) | **$0** | Dev/demo only; storage allows ~2,800 photos. |
| **Pro, 5-year storage** | $25 (includes Micro compute, 8 GB DB, 100 GB storage, 250 GB egress) | Storage 265 GB × $0.0213 = $5.64; DB overage ~$0–1 | **≈ $31–32** | Recommended starting point. |
| **Pro, 24-month photo retention** | $25 | Storage 120 GB × $0.0213 = $2.56 | **≈ $28** | Lower storage, more deletion work. |
| **Pro + extra projects** | $25 + $10 per additional project compute | Storage/egress as above | **≈ $41–52** | If staging is a second paid project. |
| **Self-hosted** | VPS 4 vCPU/8 GB ≈ $40 + 500 GB object storage ≈ $10–15 + backup ≈ $5 | Ops labor 2–4 h/month | **≈ $60–80 + labor** | Only for residency/portability requirements. |
| **Team** | $599 | — | **$599+** | Not needed for 200 users; only SOC 2/SSO/HIPAA. |

Annual planning range for the recommended managed path: **≈ $336–624/year** before taxes, Sentry
Team and any extra compute. This excludes development labor, devices, Apple Developer ($99/year),
Google Play ($25 one-time), domain/hosting for the web dashboard and tile-provider fees.

## 6. Adjacent services

| Service | Free allowance | Planning assumption | Cost |
|---|---|---|---|
| **Supabase Edge Functions** | 500k invocations/month | ~15k/month (QR verify + PDF + health) | $0; Pro includes 2M, then usage-based (verify) |
| **Sentry** | 5k errors/month | Sample 20–50%; 200 users | $0 initially; **DEFAULT** budget $26/month if volume exceeds free |
| **FCM push** | Free | WIR event notifications | $0 |
| **Map tiles** | Provider-dependent | Offline region cap (DEFAULT 500 MB/region, 2 GB/device) | $0 if using a free provider; paid if SLA required |
| **Apple / Google distribution** | — | iOS TestFlight, Play internal testing | $99/year + $25 one-time |
| **SMS/email** | Provider-dependent | Use Supabase Auth email; no SMS in R1 | $0 **ASSUMPTION** |

## 7. Cost controls

1. **Compress on device** — max 1600 px, quality 80; reject files above the configured size; strip
   EXIF/GPS from derived/public copies.
2. **Limit required photos** — DEFAULT 2 per inspection; extra photos are optional, not automatic.
3. **PDF discipline** — one current PDF per decided WIR; amendments create a new version but old
   versions can move to cheaper archival storage after the retention window.
4. **Prune sync feed** — delete `sync_changes` older than 90 days (DEFAULT) after all active cursors
   pass; keep `audit_log` append-only and archive it, never mutate it.
5. **Deduplicate** — hash source files on import; do not store the same KMZ/Excel twice.
6. **Thumbnails first** — list/dashboard views use thumbnails; full image only on tap.
7. **Signed URL expiry** — short-lived URLs (DEFAULT 5 minutes) reduce hot-linking and leakage.
8. **Tile-cache cap** — DEFAULT 500 MB per downloaded region and 2 GB per device; warn before
   download with a size estimate.
9. **Usage visibility** — Admin storage-usage screen (PLANNED Phase 6) with bucket totals, top
   projects/companies, orphan candidates and an 80% budget alert.
10. **Soft-delete grace** — 30 days before physical object deletion so mistaken deletes are
    recoverable; then purge and record the purge in the audit log.
11. **Feature flags** — R2/R3 (chat, AI, advanced tiles) stay off until funded and approved.
12. **Budget alerts** — set Supabase spend cap and billing alerts; review monthly during the first
    year and quarterly thereafter.

## 8. Sensitivity (what changes the number most)

| Variable | Low | Base | High | Effect |
|---|---|---|---|---|
| WIRs/day | 75 | 150 | 300 | Linear on storage, PDFs, audit, egress |
| Avg photo size | 250 KB | 350 KB | 500 KB | ±30% on photo storage |
| Photo retention | 24 months | 36 months | 60 months | 220 ↔ 365 GB total |
| PDF versions/WIR | 1.0 | 1.15 | 1.5 | ±25% on PDF storage |
| Required photos | 1 | 2 | 4 | Linear on photo storage |
| Active users | 100 | 200 | 300 | Linear on egress, not storage |

## 9. Explicit DEFAULT / ASSUMPTION register

- **DEFAULT** 200 users, 10 contractors, 150 WIR/day, 20k stations/project, 5 years, 2 photos/WIR.
- **DEFAULT** Supabase Pro at $25/month with Micro compute, 8 GB DB, 100 GB storage, 250 GB egress.
- **DEFAULT** photo compression 1600 px / quality 80; **DEFAULT** PDF 200 KB.
- **DEFAULT** sync-feed retention 90 days; **DEFAULT** soft-delete grace 30 days.
- **ASSUMPTION** continuous 365-day work calendar and 1.15 PDF versions per WIR.
- **ASSUMPTION** 15% storage overhead and 20% of WIRs carrying a field-test photo.
- **ASSUMPTION** prices and free-tier limits do not change materially; re-check before purchase.
- **ASSUMPTION** no PITR and no paid support tier in the base scenario; add them if the client
  requires a stronger RPO or SLA.

## 10. Out of scope

Developer/consultant labor, devices, connectivity, vehicles, laboratory equipment, third-party
survey software, payment processing, taxes and currency conversion. These are client-side costs and
are not modeled here.
