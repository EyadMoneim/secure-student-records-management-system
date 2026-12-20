# SRMS — ملفات التسليم (Phase 2)

مجلد التسليم الجاهز لرفعه للمدرّس. المجلدات القديمة على سطح المكتب لم تُمسّ.

## 1) `SRMS_Database.zip` — قاعدة البيانات (الجزء الأساسي)

| الملف | المحتوى |
|---|---|
| `SRMS_Database_Full.sql` | **الملف الكبير الواحد** — كل شيء فيه (هذا الملف يُسلَّم للمدرّس) |
| `01` … `09_*.sql` | نفس المحتوى مقسّمًا للتشغيل التدريجي من SSMS |
| `README.md` | التوثيق الكامل بالعربية (النماذج الخمسة + المصفوفة + Part B) |
| `SRMS.bak` | نسخة احتياطية جاهزة للاستعادة مباشرة |

**التشغيل:**

```powershell
# الطريقة الأولى: الملف الكبير كاملاً (ينشئ القاعدة من الصفر)
sqlcmd -S .\SQLEXPRESS -E -i SRMS_Database_Full.sql

# الطريقة الثانية: استعادة النسخة الاحتياطية
#   SSMS → Right-click Databases → Restore Database → Device → SRMS.bak
```

**شرط تشغيل:** وضع المصادقة Mixed Mode
(`SELECT SERVERPROPERTY('IsIntegratedSecurityOnly');` لازم يرجع `0`).

## 2) `SRMS_Design_Client.zip` — الواجهة الأساسية (Python / PySide6)

الواجهة الرئيسية للمشروع: تصميم `Midnight and Champagne` **مربوط بقاعدة `SRMS` الحقيقية**
— كل رقم واسم ودرجة وسجل حضور على الشاشة يخرج من SQL Server عبر إجراءات `sec.usp_*`.

| الملف | المحتوى |
|---|---|
| `preview.py` | التطبيق كاملًا (شاشة دخول + 11 شاشة لكل دور + الأحداث) |
| `db.py` | الاتصال والجلسة وترجمة الأخطاء (نفس عقد `Db.cs`) |
| `test_db.py` | **39 فحصًا** لكل الأدوار: نجاح + رفض صلاحيات + دورة طلب ترقية |
| `README.md` | التوثيق الإنجليزي (المتطلبات، الحسابات، عقد الاتصال) |
| `fonts/`, `chevron.svg` | الخطوط والأيقونات |
| `screenshots/` | 19 لقطة مولّدة ببيانات حقيقية (`--shots`) |

**المتطلبات:** Python 3.12 + ODBC Driver 17 + `pip install PySide6 pyodbc` + قاعدة `SRMS` مستعادة.

**التشغيل:**

```powershell
pip install PySide6 pyodbc
python test_db.py      # 39 PASS / 0 FAIL
python preview.py      # افتح البرنامج وسجّل الدخول
```

**سيرفر آخر:** `setx SRMS_SERVER "YOURSERVER\SQLEXPRESS"` أو غيّر الافتراضي في `db.py`.

## 3) `SRMS_Gui.zip` — ملحق: عميل ويندوز (WinForms) وشرط `.sln`

الواجهة الأصلية بالـWinForms — محفوظة كملحق لتحقيق شرط تسليم ملف `.sln`
(الشرح والفيديو والأساسي: الواجهة Python أعلاه).

| الملف | المحتوى |
|---|---|
| `SRMS.Phase2.Gui.sln` | ملف الحلّ المطلوب في التسليم |
| `SRMS.Gui/` | الواجهة + 8 مستودعات `Data/Sql` موصولة بالإجراءات المخزّنة |
| `GuiProbe/` | اختبار رأسي يُشغّل المستودعات الثمانية ضد القاعدة مباشرة |
| `UiSmoke.ps1` | اختبار الواجهة الفعلي بأتمتة الواجهة |
| `README.md` | توثيق الربط بالعربية |

**التشغيل:**

```powershell
dotnet build SRMS.Phase2.Gui.sln
SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe
```

## 4) حسابات الاختبار

| الدور | المستخدم | كلمة المرور |
|---|---|---|
| Admin | `srms_admin` | `Admin#123` |
| Instructor | `srms_instructor` | `Instr#123` |
| TA | `srms_ta` | `TA#123` |
| Student | `srms_student` | `Stud#123` |
| Guest | `srms_guest` | `Guest#123` |

## 5) نتائج التحقق الفعلية (كلها نُفِّذت، ليست مجرد فحص)

| الفحص | النتيجة |
|---|---|
| `SRMS_Database_Full.sql` من الصفر على SQL Server 2022 Express | **38 PASS / 0 FAIL** |
| فحص نحوي ScriptDom `TSql130` + `TSql160` على كل الملفات | **0 خطأ** |
| `python test_db.py` — الواجهة الأساسية ضد القاعدة (5 أدوار + رفض الصلاحيات + Part B) | **39 PASS / 0 FAIL** |
| `python preview.py --shots` — 19 شاشة ببيانات حقيقية بدون أي خطأ | **0 أخطاء** |
| `GuiProbe` — المستودعات الثمانية ضد القاعدة (5 أدوار + Part B) | **59 PASS / 0 FAIL** |
| `UiSmoke.ps1` — تشغيل البرنامج الفعلي ودخول بـ 5 أدوار + Add User + رفض التصدير | **30 PASS / 0 FAIL** |
| بناء `SRMS.Phase2.Gui.sln` (الملحق) | **0 Warnings / 0 Errors** |

سيناريو فيديو العرض (5 دقائق): راجع `Demo_Script.md`.
