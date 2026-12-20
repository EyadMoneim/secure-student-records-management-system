USE master;
GO

IF DB_ID(N'SRMS') IS NOT NULL
BEGIN
    ALTER DATABASE SRMS SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE SRMS;
END
GO

CREATE DATABASE SRMS;
GO

ALTER DATABASE SRMS SET RECOVERY SIMPLE;
GO

USE SRMS;
GO

/* ---------------------------------------------------------------------------
   Schemas
     tbl = base tables      (direct access is DENIED to every application role)
     sec = security objects (role + clearance checks live here)
     rpt = reporting views  (sanitised / aggregate / declassified data only)
   --------------------------------------------------------------------------- */
CREATE SCHEMA tbl AUTHORIZATION dbo;
GO
CREATE SCHEMA sec AUTHORIZATION dbo;
GO
CREATE SCHEMA rpt AUTHORIZATION dbo;
GO

/* ---------------------------------------------------------------------------
   1. Database Master Key (DMK)
      Protects the private key of the certificate below.
      It is also automatically encrypted by the Service Master Key, which is
      what allows dbo to open the symmetric key without a password.
   --------------------------------------------------------------------------- */
CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'SRMS_MasterKey#2026!';
GO

/* ---------------------------------------------------------------------------
   2. Certificate - trust anchor for the symmetric key
   --------------------------------------------------------------------------- */
CREATE CERTIFICATE SRMS_Cert
    WITH SUBJECT = N'SRMS AES column encryption certificate';
GO

/* ---------------------------------------------------------------------------
   3. Symmetric key - AES_256 for the encrypted columns
   --------------------------------------------------------------------------- */
CREATE SYMMETRIC KEY SRMS_AES_Key
    WITH ALGORITHM = AES_256
    ENCRYPTION BY CERTIFICATE SRMS_Cert;
GO

PRINT '01 - Database, schemas, DMK, certificate and AES_256 key created.';
GO
