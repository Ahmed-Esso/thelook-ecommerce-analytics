/* =====================================================================
   PART 1 - DATABASE AND SCHEMAS (EcommerceDW)
   ===================================================================== */
USE master;
GO

IF DB_ID('EcommerceDW') IS NULL
    CREATE DATABASE EcommerceDW;
GO

USE EcommerceDW;
GO

IF SCHEMA_ID('bronze') IS NULL EXEC('CREATE SCHEMA bronze');
IF SCHEMA_ID('silver') IS NULL EXEC('CREATE SCHEMA silver');
IF SCHEMA_ID('gold')   IS NULL EXEC('CREATE SCHEMA gold');
GO
