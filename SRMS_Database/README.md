# SRMS — Secure Student Records Management System (Database Part)

مشروع **Database Security – Term Project (Phase 2)** — الجزء الخاص بقواعد البيانات فقط، مبني على محاضرات ومراجع المادة:

- `Database Security – Term Project (Phase 2)` (ملف المشروع)
- Lecture 4 — Statistical Database Problem / Inference Control
- Lecture 5 — Sensitive Association Problem
- Lecture 6 — Encryption at Rest + Flow Control
- Lecture 6/7 — Multilevel Security (Bell–LaPadula)

> الهدف من هذا الجزء هو تصميم قاعدة بيانات SQL Server آمنة تنفّذ الخمسة نماذج المطلوبة:  
> **RBAC — Inference Control — Flow Control — MLS — Encryption at Rest**  
> بالإضافة إلى **Role Request Workflow** (Part B).

---

## 1) ترتيب التشغيل

شغّل الملفات بالترتيب من SSMS أو `sqlcmd` بحساب **sysadmin / dbo**:

| # | الملف | المحتوى |
|---|-------|---------|
| 1 | `01_Database_Encryption.sql` | إنشاء قاعدة `SRMS` + Schemas + DMK + Certificate + AES_256 Key |
| 2 | `02_Tables.sql` | الجداول السبعة + `TA_COURSE` + المفاتيح والقيود + Sequence |
| 3 | `03_Security_Context.sql` | View + دوال `fn_CurrentRole` / `fn_CurrentClearance` / `fn_CanRead` / `fn_CanWrite` / `fn_RoleRank` / `fn_IsCourseStaff` |
| 4 | `04_Stored_Procedures.sql` | كل الإجراءات (طلاب، درجات، حضور، مستخدمين، طلبات ترقية، فتح المفتاح) + **إجراءات ربط الـ GUI** |
| 5 | `05_Views.sql` | Views آمنة + تجميعات بشرط `k >= 3` |
| 6 | `06_Roles_Permissions.sql` | Roles + Logins + Users + مصفوفة GRANT / REVOKE / DENY |
| 7 | `07_Seed_Data.sql` | حسابات تجريبية + مدرّس + طلاب + مقررات + درجات + حضور + تعيين TA |
| 8 | `08_Tests.sql` | اختبارات التحقق من كل قاعدة أمنية |
| 9 | `09_Reference_Demos.sql` | **اختياري** — إعادة تمثيل أمثلة المحاضرات (Inference / Association / Flow) |

أو شغّل الملف المجمّع:

```text
SRMS_Database_Full.sql
```

> `09_Reference_Demos.sql` غير مطلوب لتشغيل النظام، لكنه مفيد جدًا في التقرير والفيفا لأنه يثبت تطبيق أمثلة المحاضرات عمليًا.

---

## 2) البنية العامة

```text
SRMS
├── tbl   ← الجداول الأساسية (الوصول المباشر ممنوع على كل الأدوار)
├── sec   ← الإجراءات والدوال الأمنية (فحص الدور + التصنيف)
└── rpt   ← Views آمنة / تجميعية / منقّحة
```

### مستويات التصنيف (MLS)

| المستوى | القيمة | الدور المقابل |
|---------|--------|----------------|
| Unclassified | 1 | Guest |
| Confidential | 2 | Student |
| Secret | 3 | TA / Instructor |
| Top Secret | 4 | Admin |

### الجداول

- `tbl.USERS` — الحسابات، كلمة المرور Salt + SHA2_512، الدور، Clearance.
- `tbl.STUDENT` — بيانات الطالب، الحقول الحساسة مشفّرة AES_256.
- `tbl.INSTRUCTOR` — بيانات المدرّس.
- `tbl.COURSE` — المقررات و`PublicInfo` المتاح للضيف.
- `tbl.GRADES` — الدرجات مشفّرة + `IsPublished` (الطالب يرى المنشور فقط).
- `tbl.ATTENDANCE` — الحضور والغياب.
- `tbl.RoleRequests` — طلبات الترقية (Pending / Approved / Denied).
- `tbl.TA_COURSE` — جدول مساند يربط الـ TA بالمقررات (Need-to-Know).

---

## 3) مطابقة متطلبات المشروع

| المتطلب | مكان التنفيذ |
|---------|---------------|
| SQL Roles: Admin / Instructor / TA / Student / GuestRole | `06_Roles_Permissions.sql` |
| GRANT / REVOKE / DENY | `06_Roles_Permissions.sql` (الأقسام 7، 8، 8b، 9) |
| كل عملية تمر عبر Stored Procedure تفحص الدور | `04_Stored_Procedures.sql` |
| View own profile | `usp_GetStudentProfile` |
| View / Edit grades | `usp_GetStudentGrades`, `usp_AddGrade`, `usp_PublishGrade` |
| View / Edit attendance | `usp_GetOwnAttendance`, `usp_RecordAttendance`, `usp_GetAttendanceSummary` |
| Manage users | `usp_CreateUser`, `usp_ListUsers` |
| View public course info | `usp_GetPublicCourses` (يقرأ `rpt.vw_CoursePublic`) |
| **ربط الـ GUI (كل عملية)** | `usp_GetAssignedCourses`, `usp_GetStudentsInCourse`, `usp_GetCourseGrades`, `usp_GetAttendanceRoster`, `usp_SaveAttendanceRoster`, `usp_GetPublicCourses`, `usp_UpdateUserRole` |
| Inference Control (k = 3) | `HAVING COUNT(DISTINCT StudentID) >= 3` في الإجراءات والـ Views |
| Restricted views for TA / Student | TA: `rpt.vw_StudentDirectoryLimited`, `vw_AttendanceStats` — Student: `rpt.vw_MyAttendance` |
| Flow Control / No Write Down | `sec.fn_CanWrite` + فحص قبل كل كتابة |
| MLS / No Read Up | `sec.fn_CanRead` + فلاتر الـ Views والإجراءات |
| Bell–LaPadula | `03_Security_Context.sql` + `04_Stored_Procedures.sql` |
| AES Encryption at Rest | `EncryptByKey` / `DecryptByKey` على الحقول الحساسة |
| Passwords | Salt عشوائي + `HASHBYTES('SHA2_512', salt + password)` |
| Role Request Workflow | `usp_SubmitRoleRequest` / `usp_ListPendingRoleRequests` / `usp_ReviewRoleRequest` |

> **ملاحظة مهمة عن اسم دور Guest:** تأتي قاعدة بيانات SQL Server بمستخدم داخلي اسمه حرفيًا `guest`، ولا يمكن حذفه أو إعادة تسميته، لذا يفشل `CREATE ROLE Guest` بخطأ 15023. لذلك أنشئ دور SQL باسم **`GuestRole`**. هذا يغيّر **اسم دور SQL فقط** — القيمة المخزّنة في `tbl.USERS.Role` تبقى `Guest` تمامًا كما تقتضي مصفوفة المشروع، وكل الصلاحيات مُمنوحة على `GuestRole`.

### Need-to-know للـ TA (متطلب 5.4)

- الـ TA يرى فقط الطلاب المسجّلين في المقررات المسندة إليه.
- لا يرى الدرجات إطلاقًا.
- لا يسجّل حضورًا إلا في مقرراته.
- التعيين يتم عبر `usp_AssignTAToCourse` (Admin فقط).

### نشر الدرجات (متطلب 5.5)

- الدرجة تُدخل بـ `IsPublished = 0`.
- المدرّس ينشرها بـ `usp_PublishGrade`.
- الطالب يرى الدرجات المنشورة فقط.

---

## 4) الحسابات التجريبية

| Username | Password | Role | Clearance |
|---|---|---|---|
| `srms_admin` | `Admin#123` | Admin | 4 |
| `srms_instructor` | `Instr#123` | Instructor | 3 |
| `srms_ta` | `TA#123` | TA | 3 |
| `srms_student` | `Stud#123` | Student | 2 |
| `srms_guest` | `Guest#123` | Guest | 1 |

بيانات تجريبية:

- 4 طلاب (1001–1004).
- 3 مقررات: `CS101` (4 درجات)، `CS102` (3)، `MA101` (2 فقط — يظهر محجوبًا بسبب `k >= 3`، ودرجاته غير منشورة).
- `srms_ta` مسند إلى `CS101` فقط.
- الطالب `1001` مرتبط بحساب `srms_student`.

---

## 5) مصفوفة الصلاحيات

| العملية | Admin | Instructor | TA | Student | Guest |
|---------|:-----:|:----------:|:--:|:-------:|:-----:|
| View own profile | ✔ | ✔ | ✔ | ✔ | ✖ |
| Edit own profile / contact | ✔ | ✔ (مقيّد بـ NWD) | ✔ (مقيّد بـ NWD) | ✖ | ✖ |
| View grades | ✔ | ✔ (مقرراته) | ✖ | ✔ (درجاته المنشورة) | ✖ |
| Edit / publish grades | ✔ | ✔ (مقرراته) | ✖ | ✖ | ✖ |
| View attendance | ✔ | ✔ (مقرراته) | ✔ (مقرراته) | ✔ (حضوره) | ✖ |
| Edit attendance | ✔ | ✔ (مقرراته) | ✔ (مقرراته) | ✖ | ✖ |
| Manage users | ✔ | ✖ | ✖ | ✖ | ✖ |
| View public course info | ✔ | ✔ | ✔ | ✔ | ✔ |
| Submit role request | ✔ | ✔ | ✔ | ✔ | ✖ |
| Approve / deny role request | ✔ | ✖ | ✖ | ✖ | ✖ |
| Assign TA to course | ✔ | ✖ | ✖ | ✖ | ✖ |

> كل الأدوار ممنوعة من `SELECT/INSERT/UPDATE/DELETE` مباشرة على Schema `tbl`.  
> الوصول فقط عبر الإجراءات والـ Views (Ownership Chaining).

---

## 6) التشفير عند الراحة

- Hierarchical key management:
  - **DMK** → **Certificate `SRMS_Cert`** → **Symmetric Key `SRMS_AES_Key` (AES_256)**.
- الحقول المشفّرة:
  - `STUDENT.StudentID_Enc`, `FullName`, `Email`, `Phone`, `DOB`
  - `GRADES.GradeValue`
  - `USERS.Username_Enc` — نسخة AES_256 من اسم المستخدم (يتطلبه الـ PDF 3.6: `Username ... Encrypted`).  
    يبقى النص الأصلي في العمود لأنه **المفتاح الأساسي** المستخدم في المصادقة والربط و`IS_ROLEMEMBER`؛ نفس نمط `StudentID` / `StudentID_Enc`.
- فتح المفتاح يتم عبر `sec.usp_OpenKey` باستخدام `EXECUTE AS OWNER`.
- المستخدمون لا يملكون `CONTROL` على الشهادة؛ فقط:
  - `EXECUTE` على `usp_OpenKey`
  - `VIEW DEFINITION` على المفتاح المتماثل.
- كلمات المرور **ليست** تشفيرًا قابلًا للفك: Salt + SHA2_512.

> ملاحظة إنتاجية: `EXECUTE AS OWNER` مناسب للمشروع/Lab. في الإنتاج الحقيقي يُفضّل التوقيع الرقمي للـ Modules (Signed Modules) أو Azure Key Vault / EKM.

---

## 7) Bell–LaPadula و Flow Control

- **No Read Up:** `sec.fn_CanRead(@ObjectLevel)` — لا يقرأ المستخدم أعلى من تصنيفه.
- **No Write Down:** `sec.fn_CanWrite(@ObjectLevel)` — لا يكتب المستخدم في تصنيف أقل من مستواه.
- **Admin** هو Trusted Principal يتجاوز NWD لإدارة النظام.
- أمثلة مطبقة:
  - Instructor (3) لا يستطيع تعديل ملف طالب Confidential (2) → يرفضه `usp_UpdateStudentContact`.
  - TA لا يرى الدرجات (Secret) إطلاقًا.
  - Guest لا يرى إلا `vw_CoursePublic`.

---

## 8) Inference Control

- الحد الأدنى لمجموعة الاستعلام = **3**.
- مطبّق في:
  - `usp_GetAttendanceSummary`
  - `usp_GetGradeStats`
  - `vw_EnrollmentByDepartment`
  - `vw_AttendanceStats`
  - `vw_GradeCounts`
- المقرر `MA101` له طالبان فقط، لذلك لا يظهر في التجميعات.
- `09_Reference_Demos.sql` يعيد تمثيل هجوم المتوسطين (مع/بدون Ali) ثم يثبت أن `HAVING COUNT(*) >= 3` يمنع الاستنتاج.

---

## 9) Role Request Workflow (Part B)

1. المستخدم يقدّم طلبًا: `usp_SubmitRoleRequest @RequestedRole, @Reason`.
2. يُمنع أكثر من طلب Pending واحد.
3. يُسمح فقط بطلب دور **أعلى** (Guest < Student < TA < Instructor)، ولا يمكن طلب دور **Admin** إطلاقًا — يتم إنشاؤه بواسطة الـ DBA فقط.
4. الـ Admin يعرض الطلبات: `usp_ListPendingRoleRequests`.
5. الـ Admin يوافق/يرفض: `usp_ReviewRoleRequest @RequestID, @Decision`.
6. عند الموافقة:
   - تحديث `USERS.Role`.
   - رفع `ClearanceLevel` للحد الأدنى للدور الجديد.
   - مزامنة عضوية الـ Database Role تلقائيًا (`ALTER ROLE ... ADD/DROP MEMBER`).
     > **لماذا لا نفحص وجود المستخدم بـ `sys.database_principals`؟** لأن الإجراء يعمل غالبًا تحت `EXECUTE AS USER`، وعندها تُخفي `metadata visibility` كل صف لا يملك المستخدم المُنكر عليه صلاحية عليه، فيعيد `EXISTS(...)` القيمة 0 وتتخطى المزامنة **بصمت** (يصبح `USERS.Role = TA` بينما العضوية تبقى `Student`). لذلك نستخدم `DATABASE_PRINCIPAL_ID(@username)` وهو لا يتأثر بالـ Visibility.
7. عند الرفض: يتغير `Status` فقط، ولا يتغير دور المستخدم.

---

## 10) الاختبارات

`08_Tests.sql` يحتوي على اختبارات عملية لكل قاعدة أمنية:

1. التشفير عند الراحة (Cipher vs Plain).
2. الضيف يقرأ كتالوج المقررات.
3. الضيف ممنوع من جدول الطلاب.
4. الطالب يقرأ ملفه ودرجاته المنشورة وحضوره (عبر الإجراءات و`vw_MyAttendance`).
5. الطالب ممنوع من إدخال الدرجات.
6. الطالب ممنوع من جدول `GRADES`.
7. الطالب ممنوع من تعديل بيانات الملف (المصفوفة: Edit own profile = Student ✖).
8. Instructor لا يكتب في تصنيف أقل (No Write Down).
9. Instructor يقرأ التجميعات.
9b. Instructor ينشر درجة (داخل Transaction ثم Rollback).
9c. Admin يعدّل الحضور (داخل Transaction ثم Rollback).
10. TA: حضور مقرراته فقط، ممنوع من الدرجات، ويرى Directory منقّحًا.
11. `k >= 3` يحجب المقرر `MA101`.
12. دورة طلب الترقية كاملة (تقديم — منع التكرار — موافقة — تحديث الدور والصلاحية — استرجاع الحساب).
13. Admin يعرض المستخدمين دون كشف كلمات المرور.
14. كلمات المرور مخزّنة كـ Hash + Salt وليست Plaintext.
15. `Username` مشفَّر في `Username_Enc` ويفكّ بنفس القيمة (AES_256).

**اختبارات ربط الـ GUI (Phase 9):**

16. الضيف يقرأ الكتالوج العام عبر `usp_GetPublicCourses` (وليس بقراءة جدول مباشرة).
17. المدرّس ينفّذ إجراءات المقررات + كشف الطلاب + كشف الدرجات + كشف الحضور.
18. الـ TA: يرى مقرره فقط (18a)، ممنوع من كشف مقرر غير مسند له (18b)، **وممنوع من EXECUTE على كشف الدرجات إطلاقًا** (18c).
19. تغيير الدور عبر `usp_UpdateUserRole` محصور في الـ Admin.
20. حفظ كشف الحضور اليومي كدفعة واحدة في Transaction واحد ثم Rollback.
21. إنشاء مستخدم من الواجهة عبر `usp_CreateUser` (Admin فقط): التخزين Hash + Salt + اسم مشفَّر، ورفض Student، ثم حذف الحساب المؤقت.

> **النتيجة الفعلية على SQL Server 2022 Express:** `38 PASS / 0 FAIL` لملف `SRMS_Database_Full.sql` كاملًا (تم التنفيذ الفعلي، وليس مجرد فحص نحوي).
> بالإضافة إلى **59 PASS / 0 FAIL** لاختبار الاتصال الحقيقي بعميل الـ WinForms عبر المستودعات الثمانية،
> و**30 PASS / 0 FAIL** لاختبار واجهة المستخدم الفعلية (`UiSmoke.ps1`).

> الاختبار 12 يعيد `srms_student` إلى Student و Clearance 2 في النهاية، لذلك يمكن إعادة تشغيل الملف أكثر من مرة.

---

## 11) الدروس المرجعية داخل المشروع

`09_Reference_Demos.sql` (اختياري) يحتوي على:

- **Part A — Lecture 4:** هجوم الاستدلال الإحصائي وحل k-anonymity.
- **Part B — Lecture 5:** مشكلة الربط الحساس (Name ↔ Salary) وحلها بتقسيم الجداول + معرّفات عشوائية + جدول ربط سري.
- **Part C — Lecture 6:** فشل Flow Control عند نسخ كل الأعمدة إلى تقرير عام، ثم الحل بـ Whitelisted ETL.

هذا الملف لا يمسّ جداول النظام، ويعمل داخل Schema مستقل اسمه `demo`.

---

## 12) ملاحظات مهمة

- السكربتات مكتوبة لـ **SQL Server 2016 SP1+** (بسبب `CREATE OR ALTER` و`DROP TABLE IF EXISTS`).
- يجب تشغيل `01`–`09` بحساب **sysadmin / dbo** لأن:
  - إنشاء الـ Logins يحتاج صلاحية على السيرفر.
  - إنشاء الـ DMK/Certificate/Key يحتاج صلاحيات عالية.
  - Ownership Chaining يعتمد على أن تكون الكائنات مملوكة لـ `dbo`.
- `01` يقوم بحذف قاعدة `SRMS` وإعادة إنشائها — لا تشغّله على قاعدة فيها بيانات حقيقية.

### ⚠️ شرط ضروري: وضع المصادقة Mixed Mode

الاتصال يتم **بحساب SQL Login مستقل لكل دور** (`srms_admin` … `srms_guest`)، وده هو اللي بيخلي صلاحيات SQL Roles تتطبق فعليًا. لذلك لازم تكون مصادقة SQL Server مضبوطة على **SQL Server and Windows Authentication mode**:

- في SSMS: Server Properties → Security → **SQL Server and Windows Authentication mode** → OK ثم إعادة تشغيل الخدمة.
- أو من الـ Registry: `HKLM\SOFTWARE\Microsoft\Microsoft SQL Server\<نسخة>\MSSQLServer\LoginMode = 2` ثم `Restart-Service 'MSSQL$SQLEXPRESS'`.
- تحقق: `SELECT SERVERPROPERTY('IsIntegratedSecurityOnly');` لازم يرجع **`0`**.

> لو كانت مضبوطة على Windows Authentication فقط، هيفشل كل تسجيل دخول في الـ GUI بخطأ `Login failed for user 'srms_...'` رغم أن الحسابات موجودة.

---

## 13) ربط الـ GUI بقاعدة البيانات

عميل **WinForms** (`SRMS_Gui`) موصول بالملف الكبير عن طريق **8 مستودعات** في `Data/Sql/`:

| مستودع الـ GUI | الإجراء في القاعدة |
|---|---|
| `SqlAuthRepository` | `sec.usp_Authenticate` |
| `SqlUserRepository` | `sec.usp_ListUsers`, `sec.usp_UpdateUserRole` |
| `SqlCourseRepository` | `sec.usp_GetAssignedCourses`, `sec.usp_GetStudentsInCourse` |
| `SqlGradeRepository` | `sec.usp_GetCourseGrades`, `sec.usp_AddGrade` |
| `SqlAttendanceRepository` | `sec.usp_GetAttendanceRoster`, `sec.usp_SaveAttendanceRoster` |
| `SqlStudentSelfRepository` | `sec.usp_GetStudentProfile`, `sec.usp_GetOwnAttendance`, `sec.usp_GetStudentGrades` |
| `SqlPublicCourseRepository` | `sec.usp_GetPublicCourses` |
| `SqlRoleRequestRepository` | `sec.usp_SubmitRoleRequest`, `usp_GetMyRoleRequests`, `usp_ListPendingRoleRequests`, `usp_ReviewRoleRequest` |

**اختبارات الربط (تُشغَّل بعد الملف الكبير):**

- `GuiProbe/` — مشروع داخل حل الـ GUI يُشغّل المستودعات الثمانية **الحقيقية** ضد القاعدة:
  `dotnet run -p GuiProbe` → **59 PASS / 0 FAIL**.
- `UiSmoke.ps1` — يفتح **برنامج الـ GUI فعليًا** بأتمتة الواجهة ويدخل بكل الحسابات
  الخمسة ويتكلّم اللوحات والرسائل → **30 PASS / 0 FAIL**.

**مبدأ الاتصال (مهم):** الـ GUI بيفتح Connection **بحساب المستخدم اللي سجّل دخوله هو**، مش بحساب صلاحيات عالية:

```text
srms_student / Stud#123   →  SqlConnection  →  sec.usp_*  →  USER_NAME() = srms_student
```

لو الاتصل بحساب مدير (أو `Integrated Security`) كانت كل مصفوفة الصلاحيات هتتخطى. الإجراءات هي اللي بتحقق الدور والتصنيف، والـ GUI بس بيعرض.

- اسم السيرفر الافتراضي: `.\SQLEXPRESS` (يُغيَّر بمتغير البيئة `SRMS_SERVER`).
- قاعدة البيانات: `SRMS` (يُغيَّر بمتغير البيئة `SRMS_DATABASE`).

---

## 14) حالة التحقق الفعلية

تم تنفيذ المشروع على **SQL Server 2022 Express** فعليًا (وليست مجرد فحص نحوي):

| الفحص | النتيجة |
|---|---|
| `SRMS_Database_Full.sql` من الصفر (حذف + إعادة إنشاء) | **38 PASS / 0 FAIL** |
| إعادة تشغيل الملف مرة ثانية | بدون أخطاء |
| فحص نحوي ScriptDom `TSql130Parser` (هدف 2016 SP1) | **0 خطأ** على كل الملفات |
| فحص نحوي ScriptDom `TSql160Parser` (هدف 2022) | **0 خطأ** على كل الملفات |
| اختبار المستودعات الثمانية للـ GUI ضد القاعدة (5 أدوار + Part B) | **59 PASS / 0 FAIL** |
| اختبار الواجهة الفعلية `UiSmoke.ps1` (5 أدوار + كلمة مرور خاطئة + Add User + رفض التصدير) | **30 PASS / 0 FAIL** |
