/* =============================================================================
   Olist E-Commerce SQL Project
   Script 00 : Create database and schemas
   Target    : Microsoft SQL Server 2017 or newer (tested syntax: T-SQL)
   Run in    : SQL Server Management Studio (SSMS), connected to your instance
   -----------------------------------------------------------------------------
   Schemas
     stg  : raw staging tables, every column is text, loaded 1:1 from the CSVs
     olist: clean, typed tables with primary keys and foreign keys
     rpt  : reporting views used by the analysis scripts
   This script is safe to re-run.
============================================================================= */

USE master;
GO

/* 1. Version check: BULK INSERT ... FORMAT = 'CSV', TRIM() and TRANSLATE()
      used later in this project require SQL Server 2017 (major version 14). */
IF CAST(SERVERPROPERTY('ProductMajorVersion') AS INT) < 14
BEGIN
    RAISERROR(N'This project needs SQL Server 2017 or newer. Run SELECT @@VERSION to check your version.', 16, 1);
    SET NOEXEC ON;   -- stop executing the rest of this script
END;
GO

/* 2. Create the database (only if it does not exist yet). */
IF DB_ID(N'OlistEcommerce') IS NULL
BEGIN
    CREATE DATABASE OlistEcommerce;
    PRINT N'Database OlistEcommerce created.';
END
ELSE
    PRINT N'Database OlistEcommerce already exists - reusing it.';
GO

/* SIMPLE recovery keeps the transaction log small while loading 1M+ rows. */
ALTER DATABASE OlistEcommerce SET RECOVERY SIMPLE;
GO

USE OlistEcommerce;
GO

/* 3. Create schemas. CREATE SCHEMA must be the only statement in its batch,
      so it is wrapped in EXEC. */
IF SCHEMA_ID(N'stg')   IS NULL EXEC (N'CREATE SCHEMA stg AUTHORIZATION dbo;');
IF SCHEMA_ID(N'olist') IS NULL EXEC (N'CREATE SCHEMA olist AUTHORIZATION dbo;');
IF SCHEMA_ID(N'rpt')   IS NULL EXEC (N'CREATE SCHEMA rpt AUTHORIZATION dbo;');
GO

SELECT
    DB_NAME()                                   AS database_name,
    CAST(SERVERPROPERTY('ProductVersion') AS NVARCHAR(50)) AS sql_server_version,
    CAST(SERVERPROPERTY('Edition') AS NVARCHAR(100))       AS sql_server_edition,
    (SELECT STRING_AGG(name, N', ') FROM sys.schemas WHERE name IN (N'stg', N'olist', N'rpt')) AS project_schemas;
GO

SET NOEXEC OFF;
GO
