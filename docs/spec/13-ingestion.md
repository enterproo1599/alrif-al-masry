## 13. INGESTION (R2) & INITIAL DATA

- Initial data load (R1): importers for the user's existing KMZ/KML road files, Excel status sheets, and progress PDFs/CSVs (PDF only via text extraction with a manual review screen; never trust silently). Original files are stored and linked to the import record.
- WhatsApp "جروب تسلمات": ONLY via the OS Share intent (text, Excel, images) into an Inbox, plus import of a WhatsApp "Export chat" .txt for historical deliveries. No scraping or unofficial APIs. (iOS Share Extension needs native code — document it.) Tolerant Arabic parser (road, stations in K+MMM or plain numbers, layer, company) with a review screen before saving. Fixtures must cover e.g.:
  "SR2 من 0+040 الى 0+160 يمين الطبقة الاولى دمك"
  "طريق MR3 كم 1+200 : 1+480 الطبقة الثانية مساحة"
  "SR1 - 2+000 -> 2+240 - يسار - فرمة"
  and Arabic-Indic digits (٠+٤٠). Unparseable lines go to a "needs review" list, never silently dropped.
- Excel/CSV import: template download, column mapping, dry-run with row-level errors, duplicate detection (hash of company+road+layer+range+date), overlap detection, commit only after confirmation, transactional. Every import logged (file hash, user, counts, errors) and reversible by Admin within a configurable window.
- Telegram (R3, flag): official Bot API; authorized chat IDs mapped to companies.
