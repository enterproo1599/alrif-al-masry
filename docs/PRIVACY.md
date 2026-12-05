# Privacy & Data Protection — الريف المصرى (Al-Rif Al-Masry)

> This is an operational privacy baseline, not legal advice. It must be reviewed against Egyptian
> Personal Data Protection Law No. 151 of 2020 (PDPL), the client's contract and the hosting
> provider's terms before production. Items marked **DEFAULT** are project defaults; items marked
> **ASSUMPTION** require confirmation. See also `docs/THREAT_MODEL.md` and `docs/ENVIRONMENTS.md`.

## 1. Roles and contact

| Role | Assignment | Status |
|---|---|---|
| Data controller | شركة تنمية الريف المصري الجديد (the client) | **ASSUMPTION** — confirm in contract |
| Platform operator / processor | مكتب أ.د/ حسن مهدي للاستشارات الهندسية and the development team | **ASSUMPTION** — confirm in contract |
| Data Protection Contact | **ROLE**, not a named person: appointed by the client's project steering committee and recorded in the project register | Role-based, no named person |
| Security incident contact | **ROLE**: the client's designated security lead, with the platform maintainer on call | Role-based, no named person |

Requests, complaints and incident notices go to the Data Protection Contact role. No personal
phone number or home address is published in this repository.

## 2. Data inventory

| Data class | Examples | Source | Purpose | Lawful basis | Where stored | Who can access |
|---|---|---|---|---|---|---|
| **Account / identity** | full name, phone, email, affiliation, entity, role, company, activation, last login, device name, push token | Admin creation, user profile | Authentication, RBAC, support, security | Contract / legitimate interest | `profiles`, `devices`, Supabase Auth | Self; Super Admin; staff only where project membership requires |
| **Project / operational** | projects, roads, stations, WIRs, segments, decisions, comments, station sheets, lab/field tests, progress | Field users, consultants, imports | QC, inspection, progress, official record | Contract / legitimate interest | Postgres | Per RLS: own company or assigned project; guests only aggregates |
| **Financial** | BOQ `weight_value`, design quantities, contractor commercial context | Admin import | Progress weighting, reports | Contract | `boq_items` (weight column revoked from contractors) | Super Admin/authorized staff; never guests |
| **Photos / evidence** | site photos, sand-cone photos, signatures, stamps, attachments | Device camera, uploads | Proof of work and tests | Contract / legitimate interest | Object storage + paths in DB | Per WIR/project RLS; public QR excludes photos |
| **GPS / location** | WIR/sample GPS point, station position, device capture time | Device GPS, map import | Locate evidence, geofence warning | Contract / legitimate interest | PostGIS `geometry`, `gps_point` | Per WIR/project; never public QR |
| **Security / audit** | actor, role, affiliation, before/after JSON, IP, device, timestamps | Server triggers | Accountability, dispute resolution, security | Legal obligation / legitimate interest | `audit_log` (append-only) | Super Admin only |
| **Guest analytics** | aggregated progress %, map status colors | Derived views | Public transparency | Consent/legitimate interest | Views on Postgres | Anonymous guest, per-project visibility |

Sensitive categories (health, religion, political opinion, biometric identifiers) are **not
requested or intended**. Biometric unlock, if enabled, stays on the device and is not uploaded.
Do not upload identity documents, personal photos of people, or financial account numbers.

## 3. Lawful basis and consent

- Core processing is necessary to perform the client's contract and to pursue the legitimate
  interest of documenting construction quality; it is not made conditional on marketing consent.
- **Consent** is used only where required, e.g. optional identifiable images of people, optional
  analytics, or a guest choosing to view public progress. Withdrawing consent stops that optional
  processing without deleting mandatory project records.
- A short Arabic privacy notice is shown at first login and from About: what is collected, why,
  who sees it, retention, and the role-based contact. It is also linked from the public QR page.
- Data minimisation: collect only the fields needed for the WIR/lab workflow. Names and phone
  numbers are redacted from AI prompts by default (AI is **OFF** until R3).
- Employees and contractors are informed that work activity on the platform is logged and audited.

## 4. Retention schedule

Retention starts from the trigger event, not from account creation. Legal holds override deletion.

| Record | Retention | Trigger | Action at end |
|---|---|---|---|
| Account/profile | Active + 24 months | Deactivation | Anonymize name/phone/email; keep role for audit |
| WIR, segments, decisions, amendments | 5 years | Project completion | Archive, then delete/anonymize per client instruction |
| Official WIR PDFs / versions | 5 years | Project completion | Archive; keep SHA-256 longer if required for disputes |
| Photos / field evidence | 5 years **DEFAULT** (24–36 months if client approves) | Capture | Delete objects; keep metadata/audit reference |
| GPS points | Same as linked WIR/test | Capture | Delete with the parent record |
| BOQ / financial values | 5 years | Project completion | Archive; restricted access |
| Audit log | 5 years | Event | Archive append-only; never edit history |
| Sync change feed | 90 days **DEFAULT** | Change | Delete after all active cursors pass |
| Notifications | 12 months | Creation | Delete |
| Guest analytics | 90 days | Session/rollup | Aggregate or delete |
| Sentry / server logs | 30–90 days (vendor plan) | Event | Automatic purge; PII scrubbed on ingest |
| Backups | 30 daily + 12 monthly **DEFAULT** | Backup date | Encrypted deletion after rotation |
| Soft-deleted records/objects | 30 days grace | Delete action | Physical purge; audit the purge |

## 5. Data subject rights

| Right | How it is served | Target |
|---|---|---|
| Access / copy | Admin export of the person's profile, WIRs, comments, tests and evidence links | 30 days **DEFAULT** |
| Rectification | Admin or self-service profile correction; WIR corrections use amendments, never silent edits | 30 days |
| Erasure | Anonymize/delete where no legal/contractual retention applies; official QC records and audit may be retained under legal obligation | 30 days |
| Restriction | Suspend account or restrict processing while a dispute is reviewed | Promptly |
| Objection | Review with the client; stop optional processing | 30 days |
| Portability | Machine-readable export (JSON/CSV) plus PDFs, with a storage manifest | 30 days |
| Complaint | Route to the Data Protection Contact role, then the client's process | Acknowledge in 5 working days |

Identity is verified before disclosure. Requests from a contractor employee are coordinated with
the employer only where the employer is the controller for that record; the person is never denied
access to their own account data. A refusal is recorded with its legal reason.

## 6. Guest limits

Guests use limited anonymous auth and are read-only:

- See only aggregated progress percentages and map status colors for projects where
  `guest_visibility = true`.
- **Never** see contractor names, financial values, WIR details, station sheets, comments, chat,
  personnel photos, signatures or storage objects.
- Cannot export, comment, upload or use the QR page to enumerate records.
- Rate-limited (**DEFAULT** 30 requests/minute per guest, seeded in `app_settings`); abnormal
  enumeration is blocked and logged.
- Guest visibility is revoked per project by a Super Admin without deleting project data.

## 7. Contractor isolation

Contractors are isolated by `company_id` in RLS and must only see their own company's roads,
basins, WIRs, reports, comments, lab tests and storage objects. The same rule applies to Realtime
subscriptions, exports, signed storage URLs and AI context once those layers exist. Automated tests
`t01` (tenancy), `t02` (company isolation) and `t08` (guest/activation) prove the database boundary;
storage/Realtime/export tests are **PLANNED** with those layers. A cross-company read or write is a
security incident, not a UI bug.

## 8. Data residency and cross-border transfer

- Hosting region is **not asserted** in this document. The client must approve the region and any
  cross-border transfer before production; record the decision in the project register.
- **DEFAULT** preference: choose the closest available managed region that satisfies the client's
  latency, support and legal requirements; keep a self-hosted/portable path because the schema is
  standard PostgreSQL.
- Vendors used for hosting, error monitoring, push and AI must have appropriate processor terms.
  AI providers are **OFF by default**; free-tier AI may retain prompts, so it requires explicit
  approval and data minimisation.
- Backups are encrypted in transit and at rest and stored in an approved location; the storage
  manifest is protected like the data it describes.

## 9. Export and deletion

- **Client export (contractual):** an authorized Super Admin can export the project register as
  JSON/CSV, official PDFs and a storage manifest. Exports are audited and delivered over an
  encrypted channel.
- **Person export:** profile, owned WIRs, comments, tests and evidence links in machine-readable
  form.
- **Account deletion:** deactivate, revoke sessions/devices, then anonymize after the retention
  period. Content authored in official records remains attributed to a stable pseudonymous ID where
  audit integrity requires it.
- **Project closure:** export first, obtain client sign-off, then delete or archive per the retention
  schedule. Deletion covers database rows, storage objects and derived thumbnails; backups expire on
  their rotation schedule.
- **Audit of deletion:** record who deleted what, when and why — never retain the deleted content in
  the audit payload beyond what the retention policy allows.

## 11. Performance privacy

- Cold start <3s on 3GB RAM Android minimizes exposure of cold-start UI data.
- 60fps on 5000-row lists ensures smooth scrolling without frame drops that could expose
  transient screen content.
- Map smooth with 10000 vertices maintains responsive geospatial rendering; no extra data
  retained in memory beyond the current view.
- Offline WIR+sand-cone+photos cycle: cached evidence is encrypted at rest and purged when
  the offline session ends or is synced.
- 100k RLS performance <100ms guarantees that UI responsiveness is not compromised by
  database scan depth, which also limits the window of data exposure during queries.

## 10. Security and incident handling

Privacy depends on the controls in `docs/THREAT_MODEL.md`: RLS default deny, company isolation,
security-definer helpers, append-only audit, private storage with signed URLs, EXIF stripping on the
public QR page, PII scrubbing in Sentry, HTTPS-only and least-privilege admin access.

### Phase 11 security audit

- [ ] RLS on every table.
- [ ] No service-role keys in client code.
- [ ] PII scrubbed from logs.
- [ ] Encrypted local DB.
- [ ] HTTPS only.
- [ ] JWT claims re-validated.

Incident flow (**DEFAULT**): detect → contain → assess personal-data impact → notify the client's
Security/DP Contact within 24 hours → the client decides regulator/data-subject notification
(aim within 72 hours where required) → remediate → record lessons in `PROJECT_STATE.md` and the
audit log. No public statement is made without client approval.

## 11. Open confirmations

1. Controller/processor allocation and the actual DPA with the client.
2. Approved hosting region and any cross-border transfer mechanism.
3. Whether photo retention is 5 years or a shorter client-approved window.
4. The named person (outside this repository) who holds the Data Protection Contact role.
5. PDPL registration/notification obligations and the client's internal complaint channel.
