## 3. DOMAIN FACTS (ground truth)

Projects:
- P1: مشروع تنفيذ شبكة مدقات ترابية مثبتة بطبقة أساس مساعد (تربة زلطية) بطول 154.5 كم — مشروع مزرعتك في مصر بمنطقة غرب غرب المنيا.
- P2: مشروع المجمع الخدمي الصناعي بطول 7 كم بغرب غرب المنيا.
- More projects (e.g., Al Tour industrial zone) must be addable by Admin without code changes.

Road axes: SR1, MR2, SR2, MR3 (appears as "mr3" in files — normalize case), SR3, MR4, SR4, SR5, MR5. Axis list editable per project.

Work items: earthworks (حفر م3, ردم م3, فرمة م.ط [linear meters], الفرمة المتبقية), base layers (الطبقة الأولى, الطبقة الثانية), basins (6000 m3 and 1000 m3 types). Earthwork quantities are entered or imported (e.g., from survey/station sheets), not computed from cross-sections.

Stationing: "K+MMM" (0+040 = 40 m; 1+250 = 1250 m). Store as numeric meters; display K+MMM. Default station interval 20 m (configurable). Validate from < to and within road length. BIDI RULE: every station/number string inside Arabic text (UI and PDF) must be wrapped in an LTR isolate (U+2066 … U+2069) so "0+040" never renders reversed; include a visual test fixture.

Actors (affiliation / entity / role): مكتب استشاري (مهندس استشاري, مهندس مساح, مشرف عام) / جهة المالك (مهندس المالك) / شركة (مقاول, مهندس موقع; e.g., شركة الفتح) / ضيف / Super Admin.

Real workflow to digitize: contractor posts daily deliveries (Excel/text) in WhatsApp group "جروب تسلمات" -> submits WIR (road, stations, layer, station sheet "ورقة المحطات المرفقة") -> Survey Consultant reviews levels/survey -> Consultant Engineer checks surface condition + compaction -> decision per segment -> rejected segments are corrected and resubmitted as a new linked WIR.

Station sheet (DEFAULT assumption – columns configurable): per-station survey readings: station, offset (L/C/R), design level, actual level, difference, tolerance flag (tolerance configurable per layer). Import from Excel/CSV or enter in-app; flag out-of-tolerance rows for the Survey Consultant.

Time: store UTC, display Africa/Cairo via the tz database (never hard-code offsets; DST rules may change). Official timestamps (submission, review, decision) = SERVER receive time. Also store client_captured_at and the device-clock offset for reference; the UI shows both when they differ by more than 5 minutes. Digits: Western or Arabic-Indic (user setting). Search/parsing must normalize Arabic text (alef/hamza variants, ya/alif maqsura, ta marbuta, diacritics, Arabic-Indic digits).
