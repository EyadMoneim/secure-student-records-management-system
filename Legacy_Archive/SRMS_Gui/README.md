# SRMS — عميل سطح المكتب (WinForms) — المرحلة الثانية

واجهة رسومية لمجتمع إدارة السجلات الطلابية الآمن **SRMS**، موصولة بقاعدة البيانات
التي أنشأتها من `SRMS_Database_Full.sql`. كل صلاحية تُفرض من قاعدة البيانات نفسها
عبر الإجراءات المخزّنة — الواجهة تعرض ولا تُصرّف.

المتطلبات التي تغطّيها هذه الواجهة (من ملف المشروع):

| البند | المكان في الكود |
|---|---|
| 5.1 تسجيل دخول آمن (Hash + Salt + كشف الدور والتصنيف) | `Forms/LoginForm.cs` + `Services/AuthService.cs` |
| 5.2 الإدارة: إدارة المستخدمين والأدوار (إضافة مستخدم + تغيير الدور) | `Forms/AdminDashboardForm.cs` + `AddUserForm.cs` |
| 5.3 المدرّس: الدرجات والحضور | `Forms/InstructorDashboardForm.cs` + `GradesForm` + `AttendanceForm` |
| 5.4 الـ TA: حضور مقرراته فقط، **بلا درجات** | `Forms/TADashboardForm.cs` |
| 5.5 الطالب: ملفه وحضوره ودرجاته المنشورة فقط | `Forms/StudentDashboardForm.cs` |
| 5.6 الضيف: المعلومات العامة للمقررات فقط | `Forms/GuestDashboardForm.cs` |
| Bonus: تعطيل النسخ في اللوحات السرية | `ClipboardCopyMode.Disable` في `GradesForm` و`AttendanceForm` و`StudentDashboardForm` |
| Bonus 4.3: رفض التصدير/الطباعة/الحفظ في اللوحات السرية | `Forms/ExportGuard.cs` — زر `Export` ظاهر ويرفض برسالة صريحة |
| Part B: طلب ترقية الدور | `Forms/RoleRequestForm.cs` + `PendingRequestsPanel.cs` |

---

## 1) المتطلبات

- **.NET 10 SDK** (أو أي SDK يدعم `net10.0-windows`).
- **SQL Server 2016 SP1 أو أحدث** (اختُبر على SQL Server 2022 Express) مع تنفيذ
  `SRMS_Database_Full.sql` أولًا — وإلا لن تعمل حسابات `srms_*`.
- **وضع المصادقة Mixed Mode** على الخادم (راجع قسم README قاعدة البيانات).
  التحقق: `SELECT SERVERPROPERTY('IsIntegratedSecurityOnly');` لازم يرجع `0`.

## 2) البناء والتشغيل

```powershell
dotnet build SRMS.Phase2.Gui.sln          # يبني الواجهة + محرك الاختبار
SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe
```

## 3) حسابات الاختبار

| الدور | اسم المستخدم | كلمة المرور | التصنيف |
|---|---|---|---|
| Admin | `srms_admin` | `Admin#123` | Top Secret (4) |
| Instructor | `srms_instructor` | `Instr#123` | Secret (3) |
| TA | `srms_ta` | `TA#123` | Secret (3) |
| Student | `srms_student` | `Stud#123` | Confidential (2) |
| Guest | `srms_guest` | `Guest#123` | Unclassified (1) |

كلمة مرور خاطئة → تبقى في نافذة الدخول مع الرسالة
`Invalid username or password.` (لا تُعرض تفاصيل تقنية أبدًا).

## 4) كيف يتصل بالقاعدة (أهم مبدأ)

```text
اسم المستخدم + كلمة المرور المكتوبة
        │
        ▼
SqlConnection (حساب المستخدم نفسه — ليس حسابًا ذا صلاحيات عالية)
        │
        ▼
sec.usp_*  (كل عملية = إجراء مخزّن يتحقق من الدور والتصنيف)
        │
        ▼
SQL Roles: Admin / Instructor / TA / Student / GuestRole
```

- **لا يوجد** `Integrated Security` ولا اتصال بصلاحيات مدير: هذا ما يجعل مصفوفة
  `GRANT / DENY` حقيقية، لأن `USER_NAME()` داخل الإجراء هو المستخدم المسجّل دخوله.
- 8 مستودعات في `Data/Sql/` كلها نداءات على إجراءات فقط، ولا تقرأ جدولًا مباشرًا:

| المستودع | الإجراءات |
|---|---|
| `SqlAuthRepository` | `usp_Authenticate` (الدخول يفتح الاتصال بأذونات المستخدم نفسه) |
| `SqlUserRepository` | `usp_ListUsers`, `usp_UpdateUserRole`, `usp_CreateUser` |
| `SqlCourseRepository` | `usp_GetAssignedCourses`, `usp_GetStudentsInCourse` |
| `SqlGradeRepository` | `usp_GetCourseGrades`, `usp_AddGrade` |
| `SqlAttendanceRepository` | `usp_GetAttendanceRoster`, `usp_SaveAttendanceRoster` |
| `SqlStudentSelfRepository` | `usp_GetStudentProfile`, `usp_GetOwnAttendance`, `usp_GetStudentGrades` |
| `SqlPublicCourseRepository` | `usp_GetPublicCourses` |
| `SqlRoleRequestRepository` | `usp_SubmitRoleRequest`, `usp_GetMyRoleRequests`, `usp_ListPendingRoleRequests`, `usp_ReviewRoleRequest` |

- اسم السيرفر الافتراضي `.\SQLEXPRESS` وقاعدة `SRMS` — يُغيَّران بمتغيرات البيئة
  `SRMS_SERVER` و`SRMS_DATABASE` دون إعادة بناء.
- ترجمة الأخطاء في `Data/Sql/Db.cs`: رفض صلاحيات SQL (229/230) أو `Access denied`
  → `UnauthorizedAccessException` تُعرض كما هي؛ أي `THROW` من إجراء → رسالة قاعدة
  آمنة للمستخدم؛ أي شيء آخر → رسالة عامة **بلا كشف تفاصيل الخادم**.

## 5) اختبارات الربط (تُشغَّل بعد `SRMS_Database_Full.sql`)

```powershell
# 1) الاختبار الرأسي: يُشغّل المستودعات الثمانية الحقيقية ضد القاعدة
dotnet run -p GuiProbe          # النتيجة: 59 PASS / 0 FAIL

# 2) اختبار الواجهة الفعلي: يفتح البرنامج ويدخل بكل الحسابات الخمسة
powershell -ExecutionPolicy Bypass -File UiSmoke.ps1   # 30 PASS / 0 FAIL
```

`GuiProbe` يترجم نفس أكواد `PASS / FAIL` الخاصة بـ `08_Tests.sql`، و`UiSmoke.ps1`
يستعمل أتمتة الواجهة (UI Automation) للتأكد من فتح اللوحة الصحيحة لكل دور مع
الدور والتصنيف القادمين من القاعدة.

## 5b) الميزتان الإضافيتان (Bonus 4.3 + زر إدارة)

**1) رفض التصدير في اللوحات السرية (`ExportGuard.cs`)**
كل لوحة تحمل بيانات سرّية (درجات المدرّس، حضور المدرّس/الـ TA، درجات الطالب)
تحتوي زر `Export` ظاهرًا؛ الضغط عليه يعرض:

```text
Export blocked.
This information is classified SECRET and cannot be downloaded,
exported, saved, printed or copied out of the system.
```

الميزة مضمونة في ثلاث طبقات: لا يوجد أي مسار تصدير/حفظ/طباعة في الكود أصلًا،
`ClipboardCopyMode.Disable` يمنع النسخ، والزر يوضّح الرفض بدل أن يكون غائبًا.

**2) إنشاء مستخدم من لوحة الأدجر (`AddUserForm.cs`)**
زر `Add User` يفتح نافذة (اسم مستخدم + كلمة مرور + الدور) ويستدعي
`sec.usp_CreateUser` الذي وحده يتحقق أن النداء من Admin، ويعمل Hash لكلمة المرور
(‏Salt + SHA2_512) ويخزّن نسخة مشفرة AES للاسم. التصنيف يُحسب تلقائيًا من الدور
(`Clearance.ForRole`) ويُعرض قبل الإنشاء.

## 6) الوضع التجريبي بدون قاعدة (اختياري)

مجلد `Data/Testing/` يحوي نماذج `Test*` لكل مستودع. لتشغيل الواجهة بدون SQL Server
بدّل في `Program.cs` كل `Sql...` بنظيره `Test...` (مذكور في أعلى `Program.cs`).

> **ملاحظة تسليم:** هذا المشروع جزء من مشروع مادة Database Security — ملف قاعدة
> البيانات الكامل وشرحه في `SRMS_Database` (‏`SRMS_Database_Full.sql` + `README.md`).
