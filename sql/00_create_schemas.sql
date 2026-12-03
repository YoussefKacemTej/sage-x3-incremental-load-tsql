/* =============================================================
   00 - Schemas
   -------------------------------------------------------------
   src  : synonyms pointing to the Sage X3 source tables
   stg  : staging tables (truncated on every run)
   dbo  : main (target) tables
   etl  : logging objects
   x3demo : OPTIONAL mock of the X3 source, for local testing only
   ============================================================= */

-- USE [DWH];   -- <== your target database
GO

IF SCHEMA_ID('src')    IS NULL EXEC('CREATE SCHEMA src');
IF SCHEMA_ID('stg')    IS NULL EXEC('CREATE SCHEMA stg');
IF SCHEMA_ID('etl')    IS NULL EXEC('CREATE SCHEMA etl');
IF SCHEMA_ID('x3demo') IS NULL EXEC('CREATE SCHEMA x3demo');
GO
