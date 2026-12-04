# دليل المدير — الريف المصرى (Admin Guide)

> **الجمهور:** المدير العام (Super Admin) ومسؤول التشغيل. **اللغة:** العربية أولًا مع عناوين
> إنجليزية. **المصدر:** `docs/MASTER_SPEC.md` §6–§7 و§19–§20. لا توجد بيانات اعتماد حقيقية هنا.
> **DEFAULT** = افتراضي يحتاج تأكيدًا، **ASSUMPTION** = افتراض غير مؤكد.

## English summary

- Two Super Admins (creator + sealed backup); no impersonation.
- New users are `pending`; activate only after identity/company verification. Contractors are bound
  to one company; project membership is separate.
- A/B count as progress; C/D require resubmission. Branding is Super Admin only; the creator credit
  is hard-coded and cannot be removed.
- Audit is append-only and Super Admin-only; back up daily and test restores quarterly.

## 1. الأدوار (Roles)

| الدور | يرى | يفعل |
|---|---|---|
| مقاول | بيانات شركته فقط | إنشاء/إرسال/سحب WIR، مرفقات، تعليقات، إعادة تقديم |
| مهندس مساح | مشاريعه | مراجعة المساحة، استيراد المسح، تعديل الهندسة (مُدقَّق) |
| مهندس استشاري | مقاولو مشاريعه | مراجعة السطح/الدمك، قرار المقاطع |
| مالك/مشرف | مشاريعه | عرض/تعليق/تقارير واستثناءات؛ القرار بتفويض فقط |
| ضيف | تجميعات مشروع عام | قراءة فقط؛ لا WIR/أسماء/مبالغ |
| مدير عام | الكل | المستخدمون، العلامة، التدقيق، الإعدادات |

**DEFAULT:** المراجعة متسلسلة: مساح ثم استشاري، وقابلة للتغيير لكل مشروع.

## 2. إنشاء مستخدم وتفعيله (Create / Activate)

1. أنشئ حساب المصادقة في Supabase (**Authentication → Users → Add user**) ببريد وكلمة مرور قوية،
   وانسخ `auth.users.id`.
2. أنشئ الملف الشخصي باستخدام متغيرات psql (لا بيانات حقيقية في المستودع):

```sql
insert into public.profiles
  (id, full_name, phone, email, affiliation, entity_name, company_id,
   role, activation_status, is_active, created_by)
values (:'user_id', :'full_name', :'phone', :'email', :'affiliation',
  :'entity_name', nullif(:'company_id','')::uuid, :'role', 'pending', true, :'admin_id');
```

3. أضف عضوية المشاريع:

```sql
insert into public.project_members(project_id, profile_id, role)
values (:'project_id', :'user_id', :'role')
on conflict (project_id, profile_id)
do update set role = excluded.role, is_active = true;
```

4. تحقّق من الاسم والهاتف والبريد والجهة والشركة (إلزامية للمقاول) والدور والمشاريع، ثم فعّل:

```sql
update public.profiles set activation_status='active', is_active=true where id = :'user_id';
```

5. أعلم المستخدم بالدخول الأول دون إرسال كلمات المرور في محادثة جماعية. لا تفعّل حسابًا مجهول
   الهوية، ولا تنشئ `super_admin` إلا بقرار موثّق. الحساب غير المفعّل لا يرى أي مشروع (`t08`).

## 3. التعليق وإعادة التعيين وإنهاء الجلسات (Suspend / Reset / Revoke)

```sql
update public.profiles set activation_status='suspended', is_active=false where id = :'user_id';
update public.profiles set activation_status='active',   is_active=true  where id = :'user_id';
update public.devices set revoked_at = now()
where profile_id = :'user_id' and revoked_at is null;
```

- **إعادة التعيين:** من Supabase Dashboard → Authentication → المستخدم → Reset/Update password.
- **إنهاء الجلسات:** من لوحة Supabase (أو واجهة المصادقة)، ثم ألغِ الأجهزة أعلاه. الخادم يرفض
  المستخدم غير النشط في كل طلب؛ لا تعتمد على منع الواجهة فقط.
- **PLANNED:** شاشة إدارة مستخدمين داخل التطبيق (Phase 2). كل تغيير دور/تفعيل يُسجَّل تلقائيًا.

## 4. مديران عامان والطوارئ (Two Super Admins + Break-glass)

- يجب وجود **حسابين** بدور `super_admin`: المنشئ والاحتياطي (من `SEED_*_ADMIN_*` محليًا/تجريبيًا).
- **الطوارئ:** مظروف مختوم لدى العميل والمكتب يحتوي مرجع المشروع، حساب مالك Supabase، حساب مدير
  طارئ، ومكان أسرار `QR_TOKEN_SECRET` / `PDF_SIGNING_SECRET`. لا تُحفظ الأسرار في المستودع.
  لا يُفتح إلا بموافقة شخصين، مع تسجيل السبب والوقت، وتدوير أي سر استُخدم فورًا.
- **ممنوع** انتحال شخصية مستخدم آخر؛ كل وصول إداري يُنسب للحساب الفاعل في `audit_log`.
- **ASSUMPTION:** حساب مالك مشروع Supabase منفصل عن حساب المدير اليومي.

## 5. الهوية والعلامة والاعتماد (Branding / Splash / Credit)

- الاسم الافتراضي **الريف المصرى**، ويعدّله المدير العام فقط.
- الشاشة الافتتاحية: اعتماد متحرك **«إنشاء م/ عمرو حسين عيسى»**؛ المدة **0.5–5 ثوانٍ** أو تعطيل
  الحركة، **ونص الاعتماد لا يُحذف**.
- تذييل «حول» غير قابل للإزالة: «إنشاء: م/ عمرو حسين عيسى (01032258579) | بإشراف: مكتب أ.د/ حسن
  مهدي للاستشارات الهندسية | شركة تنمية الريف المصري الجديد».
- على PDF الرسمي: سطر صغير في نفس الموضع بكل صفحة **(DEFAULT)**.
- الشعار: PNG/JPG/WebP، حد **DEFAULT 2 MB** مع فحص الأبعاد؛ تُزامَن العلامة عبر Realtime وتُخزَّن.
- لا تُقبل علامة بيضاء تُخفي الاعتماد أو اسم الشركة؛ ذلك يحتاج عقدًا جديدًا لا إعدادًا.

```sql
update public.branding_settings
set app_name_ar = :'app_name', splash_duration_ms = :'duration_ms',
    splash_animated = :'animated', updated_by = :'admin_id' where id = 1;
```

## 6. أكواد الاعتماد (Approval Codes)

| الكود | المعنى | يحتسب تقدمًا؟ | يتطلب إعادة تقديم؟ |
|---|---|---|---|
| A | معتمد | نعم | لا |
| B | معتمد مع ملاحظات | نعم | لا |
| C | إعادة تقديم | لا | نعم |
| D | مرفوض | لا | نعم |

- الأكواد والأعلام في `public.approval_codes` وليست ثابتة في الكود.
- تغيير `counts_as_progress` يغيّر التقدم فورًا؛ اختبره على بيانات تجريبية ثم أعد `t06`.
- لا تحذف كودًا مستخدمًا؛ عطّله بـ `is_active=false` بعد موافقة العميل. **DEFAULT – verify** مقابل
  مواصفات المشروع الرسمية.

## 7. ترتيب إعداد المشروع (Project Setup Order)

1. **الشركة** — كود قصير فريد واسم عربي.
2. **المشروع** — P1 بطول 154,500 م وP2 بطول 7,000 م، CRS (DEFAULT 32636)، محطات 20 م، نمط
   المراجعة، إعدادات الضيف.
3. **الأعضاء** — عضوية ودور لكل مستخدم.
4. **بنود العمل والطبقات** — فرمة (طول)، حفر/ردم/طبقة أولى/ثانية (حجم)؛ التسلسل،
   `requires_layer_id`، العرض/السماكة، الدمك المطلوب، السماحية.
5. **الطرق** — `axis_code` بأحرف كبيرة (SR1, MR2…)، الطول، LineString 4326، نقطة الارتساء.
6. **المحطات والمقاطع النموذجية وBOQ** — الوزن المالي مخفي عن المقاول.
7. **الأحواض والإعدادات والمعامل** — 6000/1000 م³، أكواد الاعتماد، `app_settings`، العلامة،
   flags، `lab_tests` (MDD/OMC)، ومعايرة الساند كون.
8. **بعد ذلك فقط** — WIR. لا تبدأ قبل الطرق والطبقات والـ BOQ.

**DEFAULT:** مراجعة تسلسلية، صورتان مطلوبتان، تقريب منزلتين، تحذير GPS 100 م، تجاوز طول 0.5%.

## 8. مراجعة سجل التدقيق (Audit Review)

- القراءة للمدير العام فقط؛ السجل **append-only** (لا تعديل/حذف/إدراج يدوي) ويثبته `t07`.
- راجع أسبوعيًا: تغييرات الأدوار/التفعيل، العلامة، الحذف الناعم، الاستيراد الكبير، والرفض.

```sql
select occurred_at, actor_role, action, entity, entity_id, ip, device
from public.audit_log where occurred_at > now() - interval '7 days'
order by occurred_at desc limit 200;
```
- **علامات حمراء:** ترقية `super_admin`، تعطيل مقاول أثناء نزاع، تغيير علامة، حذف مشروع/شركة،
  استيراد يتجاوز الحد، نشاط خارج ساعات العمل.

## 9. النسخ الاحتياطي والاستعادة (Backup / Restore)

**DEFAULT:** يومية + بيان تخزين، احتفاظ 30 يومية + 12 شهرية، RPO ≤ 24 ساعة، RTO ≤ 4 ساعات. الخطة
المجانية قد توقف المشاريع الخاملة ولا توفر PITR.

```bash
# الأسرار من خزنة الأسرار، لا من المستودع
pg_dump --format=custom --no-owner --no-privileges \
  --file="/secure/backup/alrif_$(date +%F).dump" "$PGDATABASE"
# بيان التخزين: أسماء الكائنات والأحجام وبصمات SHA-256، يُشفَّر مع النسخة
createdb alrif_restore
pg_restore --no-owner --no-privileges --dbname=alrif_restore /secure/backup/alrif_YYYY-MM-DD.dump
```

**اختبار الاستعادة:** استعد لقاعدة منفصلة، وتحقق من عدد المشاريع (2) وWIRs والمقاطع وأحدث PDF؛
طابق بيان التخزين وبصمة SHA-256 لعينة PDF؛ شغّل `./supabase/rls_tests/run.sh` على القاعدة
المستعادة؛ سجّل الوقت والنتائج. أي فشل يوقف الترقية.

## 10. أخطاء شائعة وحلولها (Common Errors)

| الرسالة/العرض | السبب | الحل |
|---|---|---|
| لا تظهر بيانات | غير مفعّل أو لا عضوية مشروع | تحقق `activation_status` و`project_members` |
| `Account is not active` | انتظار/تعليق | فعّل بعد المراجعة |
| `New WIR must be created as DRAFT` | إنشاء بحالة غير مسودة | أنشئ DRAFT ثم أرسل |
| `Range overlaps active WIR` | تداخل مع WIR نشط/معتمد | صحّح النطاق أو أعد التقديم مرتبطًا |
| `Previous layer has no approved coverage` | السابقة غير معتمدة | اعتمدها أو استخدم تجاوزًا مُدقَّقًا |
| `Station range is outside the road length` | محطة > طول الطريق | صحّح الطول/المحطة |
| `Non-approval segments require a reason` | C/D بدون سبب | أدخل سببًا |
| `Segments do not cover the full requested range` | فجوة/تداخل | أعد تقسيم المقاطع كاملة |
| `Decided WIRs are immutable` | تعديل بعد القرار | استخدم `wir_amendments` |
| `Initial jar mass must be greater...` | خطأ ساند كون | صحّح الكتل |
| `Lab test with MDD is required` | لا اختبار معملي | اربط اختبارًا به MDD |

## 11. قائمة الفحص (Checklist)

- **يوميًا:** فشل المزامنة، المعلّقون، WIR متأخرة 3 أيام (DEFAULT)، مساحة التخزين.
- **أسبوعيًا:** `audit_log`، الأجهزة المفقودة، النسخة الاحتياطية.
- **شهريًا:** التخزين/الخروج، الميزانية، الأدوار، استعادة تجريبية. **قبل الإصدار:** RLS + ترحيل +
  نسخة احتياطية + موافقة العميل.

## 12. جهات الاتصال (roles, not persons)

- **Data Protection Contact / Security Contact:** دوران تعيّنهما لجنة المشروع لدى العميل.
- **Super Admin:** حسابان موثّقان في سجل المشروع. لا تُنشر أرقام أو عناوين شخصية هنا.
