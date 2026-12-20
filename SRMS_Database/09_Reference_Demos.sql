/* ============================================================================
   SRMS - 09 - Reference demos (optional, for the report / viva)
   ----------------------------------------------------------------------------
   This file is NOT required by the application.  It reproduces the three
   classroom examples the course is based on, inside the SRMS database, so the
   report can show that the theory was applied:

     Part A - Lecture 4 : statistical inference attack and k-anonymity fix
     Part B - Lecture 5 : sensitive association problem (Name <-> Salary)
     Part C - Lecture 6 : flow-control failure and whitelisted ETL fix

   Safe to run more than once: demo objects are dropped and recreated.
   ============================================================================ */

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   0. Clean demo schema
   --------------------------------------------------------------------------- */
IF USER_ID(N'demo_user') IS NOT NULL DROP USER demo_user;
IF DATABASE_PRINCIPAL_ID(N'demo_reader') IS NOT NULL DROP ROLE demo_reader;
GO

IF OBJECT_ID(N'demo.vAdmin_NameSalary', N'V') IS NOT NULL DROP VIEW demo.vAdmin_NameSalary;
IF OBJECT_ID(N'demo.vPublicSalaries',  N'V') IS NOT NULL DROP VIEW demo.vPublicSalaries;
IF OBJECT_ID(N'demo.vPublicNames',     N'V') IS NOT NULL DROP VIEW demo.vPublicNames;
IF OBJECT_ID(N'demo.Avg_DB101_A_KSafe',N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A_KSafe;
IF OBJECT_ID(N'demo.Avg_DB101_A_No_Ali',N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A_No_Ali;
IF OBJECT_ID(N'demo.Avg_DB101_A',      N'V') IS NOT NULL DROP VIEW demo.Avg_DB101_A;
GO

IF OBJECT_ID(N'demo.SafeETL_EmployeeReport', N'P') IS NOT NULL DROP PROCEDURE demo.SafeETL_EmployeeReport;
GO

IF OBJECT_ID(N'demo.AdminMap',           N'U') IS NOT NULL DROP TABLE demo.AdminMap;
IF OBJECT_ID(N'demo.PublicSalaries',     N'U') IS NOT NULL DROP TABLE demo.PublicSalaries;
IF OBJECT_ID(N'demo.PublicNames',        N'U') IS NOT NULL DROP TABLE demo.PublicNames;
IF OBJECT_ID(N'demo.Employees',          N'U') IS NOT NULL DROP TABLE demo.Employees;
IF OBJECT_ID(N'demo.PublicEmployeeReport',N'U') IS NOT NULL DROP TABLE demo.PublicEmployeeReport;
IF OBJECT_ID(N'demo.EmployeeData',       N'U') IS NOT NULL DROP TABLE demo.EmployeeData;
IF OBJECT_ID(N'demo.Grades',             N'U') IS NOT NULL DROP TABLE demo.Grades;
GO

IF SCHEMA_ID(N'demo') IS NULL EXEC(N'CREATE SCHEMA demo AUTHORIZATION dbo;');
GO

/* A contained reader used only by these demos. */
CREATE ROLE demo_reader;
GO
CREATE USER demo_user WITHOUT LOGIN;
GO
ALTER ROLE demo_reader ADD MEMBER demo_user;
GO

/* ============================================================================
   PART A - Statistical inference / Query Set Size Control (Lecture 4)
   ----------------------------------------------------------------------------
   With two overlapping aggregates an attacker can solve for one student:
       n1 = 4, avg1 = 85.0   -> sum1 = 340
       n2 = 3, avg2 = 86.67  -> sum2 = 260
       Ali = sum1 - sum2 = 80
   The fix is a minimum query set size (k >= 3) applied with HAVING.
   ============================================================================ */
PRINT '--- DEMO A: statistical inference attack and k-anonymity fix ---';

CREATE TABLE demo.Grades
(
    StudentID INT         NOT NULL PRIMARY KEY,
    Name      VARCHAR(50) NOT NULL,
    Course    VARCHAR(20) NOT NULL,
    Section   CHAR(1)     NOT NULL,
    Grade     INT         NOT NULL          -- sensitive
);

INSERT INTO demo.Grades (StudentID, Name, Course, Section, Grade) VALUES
    (1, 'Ali',    'DB101', 'A', 80),
    (2, 'Sara',   'DB101', 'A', 90),
    (3, 'Omar',   'DB101', 'A', 70),
    (4, 'Nada',   'DB101', 'A', 100),
    (5, 'Hassan', 'DB101', 'B', 88);
GO

CREATE VIEW demo.Avg_DB101_A
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A';
GO

CREATE VIEW demo.Avg_DB101_A_No_Ali
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A' AND Name <> 'Ali';
GO

/* k-safe replacement: small groups are not returned at all. */
CREATE VIEW demo.Avg_DB101_A_KSafe
AS
SELECT COUNT(*) AS n, AVG(Grade * 1.0) AS avg_grade
FROM demo.Grades
WHERE Course = 'DB101' AND Section = 'A'
HAVING COUNT(*) >= 3;
GO

PRINT '--- Attack: compare the two overlapping averages ---';
SELECT * FROM demo.Avg_DB101_A;
SELECT * FROM demo.Avg_DB101_A_No_Ali;

DECLARE @n1 INT, @n2 INT, @a1 DECIMAL(9,4), @a2 DECIMAL(9,4);
SELECT @n1 = n, @a1 = avg_grade FROM demo.Avg_DB101_A;
SELECT @n2 = n, @a2 = avg_grade FROM demo.Avg_DB101_A_No_Ali;

PRINT 'Inferred Ali grade = (n1*avg1) - (n2*avg2) = '
      + CONVERT(NVARCHAR(20), (@n1 * @a1) - (@n2 * @a2));
PRINT 'The k-safe view below refuses to expose the small group:';
SELECT * FROM demo.Avg_DB101_A_KSafe;
GO

/* Access control for Part A: only the k-safe aggregate is readable.
   The two overlapping unsafe views stay dbo-only, otherwise the reader could
   still perform the inference attack. */
GRANT SELECT ON demo.Avg_DB101_A_KSafe TO demo_reader;
DENY  SELECT ON demo.Avg_DB101_A       TO demo_reader;
DENY  SELECT ON demo.Avg_DB101_A_No_Ali TO demo_reader;
DENY  SELECT ON demo.Grades            TO demo_reader;
DENY  CREATE VIEW                      TO demo_reader;
GO

PRINT '--- demo_user sees only the k-safe aggregate ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.Avg_DB101_A_KSafe;
    PRINT 'PASS: k-safe aggregate is readable.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: k-safe aggregate denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.Grades;
    PRINT 'FAIL: base table demo.Grades was readable (inference risk).';
END TRY
BEGIN CATCH
    PRINT 'PASS: base table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ============================================================================
   PART B - Sensitive association problem (Lecture 5)
   ----------------------------------------------------------------------------
   A single table Employees(EmpID, FullName, Salary) links a person to a
   sensitive value.  Splitting it into two public lists with independent
   random identifiers, plus a Secret mapping table, removes the join path.
   ============================================================================ */
PRINT '--- DEMO B: sensitive association (name <-> salary) ---';

CREATE TABLE demo.Employees
(
    EmpID    INT           NOT NULL PRIMARY KEY,
    FullName NVARCHAR(100) NOT NULL,
    Salary   INT           NOT NULL
);

INSERT INTO demo.Employees (EmpID, FullName, Salary) VALUES
    (1, N'Adam A',  120000),
    (2, N'Brian B', 110000),
    (3, N'Cathy C', 100000),
    (4, N'David D',  90000),
    (5, N'Erin E',   80000),
    (6, N'Frank F',  70000);
GO

CREATE TABLE demo.PublicNames
(
    PublicNameID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    FullName     NVARCHAR(100)    NOT NULL
);

CREATE TABLE demo.PublicSalaries
(
    PublicSalaryID UNIQUEIDENTIFIER NOT NULL PRIMARY KEY DEFAULT NEWID(),
    Salary         INT              NOT NULL
);

/* The ONLY table that links the two public lists. Secret / Admin-only. */
CREATE TABLE demo.AdminMap
(
    EmpID          INT              NOT NULL PRIMARY KEY,
    PublicNameID   UNIQUEIDENTIFIER NOT NULL,
    PublicSalaryID UNIQUEIDENTIFIER NOT NULL,
    CONSTRAINT FK_AdminMap_Name
        FOREIGN KEY (PublicNameID)   REFERENCES demo.PublicNames(PublicNameID),
    CONSTRAINT FK_AdminMap_Salary
        FOREIGN KEY (PublicSalaryID) REFERENCES demo.PublicSalaries(PublicSalaryID)
);
GO

INSERT INTO demo.PublicNames (FullName)
SELECT FullName FROM demo.Employees;

INSERT INTO demo.PublicSalaries (Salary)
SELECT Salary FROM demo.Employees;

INSERT INTO demo.AdminMap (EmpID, PublicNameID, PublicSalaryID)
SELECT e.EmpID, pn.PublicNameID, ps.PublicSalaryID
FROM demo.Employees e
JOIN demo.PublicNames    pn ON pn.FullName = e.FullName
JOIN demo.PublicSalaries ps ON ps.Salary   = e.Salary;
GO

/* Public views deliberately omit the random IDs, so the two lists cannot
   be joined by an unauthorised user. */
CREATE VIEW demo.vPublicNames
AS
SELECT FullName FROM demo.PublicNames;
GO

CREATE VIEW demo.vPublicSalaries
AS
SELECT Salary FROM demo.PublicSalaries;
GO

/* Admin-only view that resolves the mapping. */
CREATE VIEW demo.vAdmin_NameSalary
AS
SELECT e.EmpID, e.FullName, e.Salary
FROM demo.AdminMap m
JOIN demo.PublicNames    pn ON pn.PublicNameID   = m.PublicNameID
JOIN demo.PublicSalaries ps ON ps.PublicSalaryID = m.PublicSalaryID
JOIN demo.Employees      e  ON e.EmpID           = m.EmpID;
GO

GRANT SELECT ON demo.vPublicNames    TO demo_reader;
GRANT SELECT ON demo.vPublicSalaries TO demo_reader;
DENY  SELECT ON demo.AdminMap        TO demo_reader;
DENY  SELECT ON demo.Employees       TO demo_reader;
DENY  SELECT ON demo.PublicNames     TO demo_reader;
DENY  SELECT ON demo.PublicSalaries  TO demo_reader;
DENY  VIEW DEFINITION ON demo.AdminMap TO demo_reader;
GO

PRINT '--- demo_user sees two unlinkable public lists ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.vPublicNames;
    SELECT * FROM demo.vPublicSalaries;
    PRINT 'PASS: both public lists are readable and contain no join key.';
END TRY
BEGIN CATCH
    PRINT 'FAIL: public view denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.AdminMap;
    PRINT 'FAIL: the Secret mapping table was readable (association leak).';
END TRY
BEGIN CATCH
    PRINT 'PASS: mapping table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* ============================================================================
   PART C - Flow control / safe ETL (Lecture 6)
   ----------------------------------------------------------------------------
   Copying every column into a "public" report leaks SSN and Salary.  The safe
   ETL procedure copies only whitelisted (Unclassified) columns.
   ============================================================================ */
PRINT '--- DEMO C: flow-control failure and whitelisted ETL ---';

CREATE TABLE demo.EmployeeData
(
    EmpID      INT           NOT NULL PRIMARY KEY,
    Name       NVARCHAR(100) NOT NULL,
    Email      NVARCHAR(100) NOT NULL,
    Salary     DECIMAL(10,2) NOT NULL,      -- Confidential
    SSN        CHAR(11)      NOT NULL,      -- Secret
    Address    NVARCHAR(200) NOT NULL,      -- Confidential
    Department NVARCHAR(50)  NOT NULL       -- Unclassified
);

INSERT INTO demo.EmployeeData VALUES
    (1, N'Alice',   N'alice@corp.com',   85000, '111-22-3333', N'NYC', N'Finance'),
    (2, N'Bob',     N'bob@corp.com',     72000, '222-33-4444', N'LA',  N'HR'),
    (3, N'Charlie', N'charlie@corp.com', 90000, '333-44-5555', N'TX',  N'IT');
GO

/* Unsafe copy: every column, including Secret/Confidential data. */
SELECT * INTO demo.PublicEmployeeReport FROM demo.EmployeeData;
GO

GRANT SELECT ON demo.PublicEmployeeReport TO demo_reader;
GO

PRINT '--- Unsafe export: demo_user can see SSN and Salary (the leak) ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.PublicEmployeeReport;
END TRY
BEGIN CATCH
    PRINT 'FAIL: ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

/* Remove the leak and replace it with a whitelist ETL procedure. */
DROP TABLE demo.PublicEmployeeReport;
GO

CREATE PROCEDURE demo.SafeETL_EmployeeReport
AS
BEGIN
    SET NOCOUNT ON;

    /* Only approved (Unclassified) columns are allowed to flow outward. */
    IF EXISTS (
        SELECT 1
        FROM sys.columns c
        WHERE c.object_id = OBJECT_ID(N'demo.EmployeeData')
          AND c.name NOT IN (N'EmpID', N'Name', N'Department')
    )
        PRINT 'WARNING: sensitive columns exist; only whitelisted columns are copied.';

    IF OBJECT_ID(N'demo.PublicEmployeeReport', N'U') IS NOT NULL
        DROP TABLE demo.PublicEmployeeReport;

    SELECT EmpID, Name, Department
    INTO demo.PublicEmployeeReport
    FROM demo.EmployeeData;

    PRINT 'Safe ETL completed: EmpID, Name, Department only.';
END;
GO

EXEC demo.SafeETL_EmployeeReport;
GRANT SELECT ON demo.PublicEmployeeReport TO demo_reader;
DENY  SELECT ON demo.EmployeeData TO demo_reader;
GO

PRINT '--- Safe export: demo_user sees only approved columns ---';
EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT * FROM demo.PublicEmployeeReport;
    PRINT 'PASS: whitelisted report is readable (no Salary / SSN).';
END TRY
BEGIN CATCH
    PRINT 'FAIL: safe report denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

EXECUTE AS USER = N'demo_user';
BEGIN TRY
    SELECT TOP (1) * FROM demo.EmployeeData;
    PRINT 'FAIL: source table demo.EmployeeData was readable (flow leak).';
END TRY
BEGIN CATCH
    PRINT 'PASS: source table denied -> ' + ERROR_MESSAGE();
END CATCH;
REVERT;
GO

PRINT '09 - Reference demos created.';
GO
