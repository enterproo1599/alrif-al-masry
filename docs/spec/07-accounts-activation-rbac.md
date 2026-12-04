## 7. ACCOUNTS, ACTIVATION & RBAC

- Unlimited accounts. Fields: affiliation (مكتب استشاري / شركة / جهة المالك / ضيف), entity_name, role, project assignments, is_active, created_by, last_login.
- Activation: all roles except Guest are created "pending" and need Admin activation. Admin can suspend, reset password, force sign-out.
- Guest: enters without activation (limited anonymous auth); Admin sets per-project guest visibility. Guests see read-only aggregated data only (progress %, map status colors); never contractor names, financial values, WIR details, personnel photos, or chat. Rate-limited.
- Contractor isolation (critical): contractors see ONLY their company's roads/sectors/basins/WIRs/reports/chat/storage objects, enforced by RLS and storage policies. Automated tests must prove cross-company reads/writes fail, including via Realtime, storage URLs, exports, and AI.
- Permission matrix stored as data (role x action x resource):
  - Contractor: create/submit/withdraw WIR, attach files, resubmit, comment, view own data/reports. Cannot decide.
  - Survey Consultant: review survey part, comment, import survey files, edit geometry (audited).
  - Consultant Engineer: review surface/compaction, decide, view all contractors, run tests.
  - Owner Engineer: view all, comment, reports; decisions only if Admin grants.
  - Project Supervisor: view all, executive reports, exception view.
  - Super Admin: everything.
- Review order DEFAULT: Survey Consultant first, then Consultant Engineer (configurable per project: sequential or parallel).
- Admin continuity: at least two Super Admin accounts (Creator + backup) and a documented break-glass recovery. No impersonation of other users.
- Security: strong passwords, optional biometric unlock, configurable session timeout, device list with remote revoke.
