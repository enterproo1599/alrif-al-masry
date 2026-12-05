# Privacy & Data Protection — الريف المصري (Al-Rif Al-Masry)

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

| Data class | Examples | Source | Purpose | Lawful basis (PDPL Art. 5) | Where stored | Who can access |
|---|---|---|---|---|---|---|
| **User profiles** | full name, phone, email, affiliation, entity, role, company, activation, last login, device name, push token | Admin creation, user profile | Authentication, RBAC, support, security | Contract / legitimate interest (Art. 5(1)(b) PDPL) | `profiles`, `devices`, Supabase Auth | Self; Super Admin; staff only where project membership requires |
| **WIR data** | WIR records, WIR items, WIR status, WIR comments, WIR links to segments | Field users, consultants, imports | Quality inspection, official record, progress tracking | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Postgres with RLS | Per WIR/project RLS: own company or assigned project; guests only aggregates |
| **Lab results** | lab test values, sample IDs, test dates, lab notes, QC results | Lab operators, field entries | Quality assurance, compliance reporting | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Postgres | Per project RLS; lab staff + assigned project team |
| **Station sheets** | station IDs, sheet numbers, inspection points, measurements, notes | Field users, consultants | Site documentation, progress records | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Postgres | Per project RLS; own company or assigned project |
| **Photos / evidence** | site photos, sand-cone photos, signatures, stamps, attachments | Device camera, uploads | Proof of work and tests | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Object storage + paths in DB | Per WIR/project RLS; public QR excludes photos |
| **GPS / location** | WIR/sample GPS point, station position, device capture time | Device GPS, map import | Locate evidence, geofence warning, spatial analysis | Contract / legitimate interest (Art. 5(1)(b) PDPL) | PostGIS `geometry`, `gps_point` | Per WIR/project; never public QR |
| **Chat messages** | in-app messages between users, handover chats, support chats | In-app chat system | Communication, coordination, support records | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Postgres with RLS | Per conversation RLS: participants + Super Admin; never guests |
| **Handover notes** | handover descriptions, status changes, responsibility transfers, sign-offs | Field users, consultants | Transition records, accountability | Contract / legitimate interest (Art. 5(1)(b) PDPL) | Postgres | Per project RLS; assigned project team + Super Admin |
| **Security / audit** | actor, role, affiliation, before/after JSON, IP, device, timestamps | Server triggers | Accountability, dispute resolution, security | Legal obligation / legitimate interest (Art. 5(1)(b) PDPL) | `audit_log` (append-only) | Super Admin only |
| **Guest analytics** | aggregated progress %, map status colors | Derived views | Public transparency | Consent/legitimate interest (Art. 5(1)(b) PDPL) | Views on Postgres | Anonymous guest, per-project visibility |

Sensitive categories (health, religion, political opinion, biometric identifiers) are **not
requested or intended**. Biometric unlock, if enabled, stays on the device and is not uploaded.
Do not upload identity documents, personal photos of people, or financial account numbers.

### Lawful basis summary per PDPL Art. 5
- **Art. 5(1)(b)**: Processing necessary for the performance of a contract to which the data subject is party.
- **Art. 5(1)(f)**: Processing necessary for the purposes of the legitimate interests pursued by the controller, except where such interests are overridden by the interests or fundamental rights of the data subject.
- Consent is used only where required (optional identifiable images, optional analytics, guest choosing to view public progress). Withdrawing consent stops that optional processing without deleting mandatory project records.


## 3. Lawful basis and consent

- Core processing is necessary to perform the client's contract and to pursue the legitimate
  interest of documenting construction quality; it is not made conditional on marketing consent.
- **Consent** is used only where required, e.g. optional identifiable images of people, optional
  analytics, or a guest choosing to view public progress. Withdrawing consent stops that optional
  processing without deleting mandatory project records.
- A short Arabic privacy notice is shown at first login and from About: what is collected, why,
  who sees it, retention, and the role-based contact. It is also linked from the public QR page.
- Data minimisation: collect only the fields needed for the WIR/lab/workflow. Names and phone
  numbers are redacted from AI prompts by default (AI is **OFF** until R3).
- Employees and contractors are informed that work activity on the platform is logged and audited.


## 4. Retention schedule

Retention starts from the trigger event, not from account creation. Legal holds override deletion.

| Record | Retention | Trigger | Action at end | Egyptian PDPL reference |
|---|---|---|---|---|
| Account/profile | Active + 24 months | Deactivation | Anonymize name/phone/email; keep role for audit | Art. 13(1) — storage limitation |
| WIR data, segments, decisions, amendments | 5 years | Project completion | Archive, then delete/anonymize per client instruction | Art. 13(1) — purpose limitation |
| Official WIR PDFs / versions | 5 years | Project completion | Archive; keep SHA-256 hash longer if required for disputes | Art. 13(1) |
| Lab results / test records | 5 years | Project completion | Archive; retain QC summary; delete raw sample links after 24 months | Art. 13(1) |
| Station sheets | 5 years | Project completion | Archive; delete draft versions after project close | Art. 13(1) |
| Photos / field evidence | 5 years **DEFAULT** (24–36 months if client approves) | Capture | Delete objects; keep metadata/audit reference (WIR link) | Art. 13(1) |
| GPS points | Same as linked WIR/test | Capture | Delete with the parent record | Art. 13(1) |
| BOQ / financial values | 5 years | Project completion | Archive; restricted access | Art. 13(1) |
| Chat messages | 2 years | Last activity in conversation | Delete; retain audit entries if dispute-related | Art. 13(1) |
| Handover notes | 5 years | Project completion | Archive; keep sign-off metadata for audit | Art. 13(1) |
| Audit log | 5 years | Event | Archive append-only; never edit history | Art. 12 — integrity & confidentiality |
| Sync change feed | 90 days **DEFAULT** | Change | Delete after all active cursors pass | Art. 13(1) |
| Notifications | 12 months | Creation | Delete | Art. 13(1) |
| Guest analytics | 90 days | Session/rollup | Aggregate or delete | Art. 13(1) |
| Sentry / server logs | 30–90 days (vendor plan) | Event | Automatic purge; PII scrubbed on ingest | Art. 13(1) |
| Backups | 30 daily + 12 monthly **DEFAULT** | Backup date | Encrypted deletion after rotation | Art. 13(1) |
| Soft-deleted records/objects | 30 days grace | Delete action | Physical purge; audit the purge | Art. 13(1) |


## 5. Data subject rights implementation

| Right | How it is served | Target | PDPL compliance |
|---|---|---|---|
| **Access / copy** | Admin export of the person's profile, WIRs, lab results, station sheets, chat messages, handover notes, comments and evidence links | 30 days **DEFAULT** | Art. 10 — right of access |
| **Rectification** | Admin or self-service profile correction; WIR corrections use amendments, never silent edits; lab results corrected via new test entry; station sheets corrected with revision note | 30 days | Art. 11 — right to correction |
| **Erasure** | Anonymize/delete where no legal/contractual retention applies; official QC records and audit logs may be retained under legal obligation; chat messages deleted after 2 years; handover notes archived per retention | 30 days | Art. 12 — right to erasure (with exceptions) |
| **Restriction** | Suspend account or restrict processing while a dispute is reviewed; disable optional processing (analytics, public QR visibility) | Promptly | Art. 13 — right to restriction |
| **Objection** | Review with the client; stop optional processing (e.g. guest public QR, optional analytics) | 30 days | Art. 14 — right to object |
| **Portability** | Machine-readable export (JSON/CSV) plus PDFs, with a storage manifest covering profile, owned WIRs, lab results, station sheets, chat history, handover notes and evidence links | 30 days | Art. 15 — right to data portability |
| **Complaint** | Route to the Data Protection Contact role, then the client's process; acknowledge in 5 working days; investigate and respond within 30 days | Acknowledge in 5 working days | Art. 60–61 — complaint to regulator |

Identity is verified before disclosure. Requests from a contractor employee are coordinated with
the employer only where the employer is the controller for that record; the person is never denied
access to their own account data. A refusal is recorded with its legal reason.

All data subject rights requests are logged in `PROJECT_STATE.md` with the request ID, date,
nature of request, actions taken, and completion date.


## 6. Guest limits

Guests use limited anonymous auth and are read-only:

- See only aggregated progress percentages and map status colors for projects where
  `guest_visibility = true`.
- **Never** see contractor names, financial values, WIR details, station sheets, lab results,
  chat messages, handover notes, personnel photos, signatures or storage objects.
- Cannot export, comment, upload or use the QR page to enumerate records.
- Rate-limited (**DEFAULT** 30 requests/minute per guest, seeded in `app_settings`); abnormal
  enumeration is blocked and logged.
- Guest visibility is revoked per project by a Super Admin without deleting project data.


## 7. Contractor isolation

Contractors are isolated by `company_id` in RLS and must only see their own company's roads,
basins, WIRs, reports, lab tests, station sheets, comments, chat messages and storage objects.
The same rule applies to Realtime subscriptions, exports, signed storage URLs and AI context
once those layers exist. Automated tests `t01` (tenancy), `t02` (company isolation) and `t08`
(guest/activation) prove the database boundary; storage/Realtime/export tests are **PLANNED**
with those layers. A cross-company read or write is a security incident, not a UI bug.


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
- Cross-border transfers may only occur where the recipient country ensures an adequate level of
  protection per PDPL Art. 16, or with explicit data subject consent or a legal basis. Standard
  Contractual Clauses (SCCs) or an approved code of conduct / certification may be used.


## 9. Export and deletion

- **Client export (contractual):** an authorized Super Admin can export the project register as
  JSON/CSV, official PDFs and a storage manifest. Exports are audited and delivered over an
  encrypted channel.
- **Data subject export:** profile, owned WIRs, lab results, station sheets, chat messages,
  handover notes and evidence links in machine-readable form (JSON/CSV), with a storage manifest
  listing every object, its path, type and retention trigger.
- **Account deletion:** deactivate, revoke sessions/devices, then anonymize after the retention
  period. Content authored in official records remains attributed to a stable pseudonymous ID where
  audit integrity requires it.
- **Project closure:** export first, obtain client sign-off, then delete or archive per the retention
  schedule. Deletion covers database rows, storage objects and derived thumbnails; backups expire
  on their rotation schedule.
- **Audit of deletion:** record who deleted what, when and why — never retain the deleted content
  in the audit payload beyond what the retention policy allows.
- **Chat/message export:** export per-data-subject, respecting conversation RLS; only the
  participants' data and Super Admin audit copies are included.
- **Handover notes export:** included in per-subject export; archived notes retain stable
  pseudonymous attribution.


## 10. Security and incident handling

Privacy depends on the controls in `docs/THREAT_MODEL.md`: RLS default deny, company isolation,
security-definer helpers, append-only audit, private storage with signed URLs, EXIF stripping on the
public QR page, PII scrubbing in Sentry, HTTPS-only and least-privilege admin access.

Incident flow (**DEFAULT**): detect → contain → assess personal-data impact → notify the client's
Security/DP Contact within 24 hours → the client decides regulator/data-subject notification
(aim within 72 hours where required) → remediate → record lessons in `PROJECT_STATE.md` and the
audit log. No public statement is made without client approval.


## 11. Open confirmations

1. Controller/processor allocation and the actual DPA with the client.
2. Approved hosting region and any cross-border transfer mechanism.
3. Whether photo retention is 5 years or a shorter client-approved window.
4. Whether lab result retention is 5 years or a client-approved shorter window.
5. Whether chat message retention is 2 years or a client-approved window.
6. The named person (outside this repository) who holds the Data Protection Contact role.
7. PDPL registration/notification obligations and the client's internal complaint channel.
8. Confirmation that biometric data never leaves the device.