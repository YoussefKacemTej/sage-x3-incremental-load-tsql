/* =============================================================
   05 - ETL log and watermark tables
   -------------------------------------------------------------
   etl.LOAD_LOG  : one row per run: mode, window, row counts per
                   table and action, error message.
   etl.WATERMARK : the highest X3 timestamp loaded so far. The next
                   run starts from there (minus a small overlap).
   ============================================================= */

-- USE [DWH];
GO

DROP TABLE IF EXISTS etl.LOAD_LOG;
DROP TABLE IF EXISTS etl.WATERMARK;
GO

CREATE TABLE etl.LOAD_LOG (
    LOG_ID           INT IDENTITY(1,1) PRIMARY KEY,
    PROC_NAME        SYSNAME        NOT NULL,
    START_TIME       DATETIME2(0)   NOT NULL,
    END_TIME         DATETIME2(0)   NULL,
    STATUS           VARCHAR(10)    NOT NULL,   -- RUNNING / SUCCESS / FAILED
    LOAD_MODE        VARCHAR(10)    NULL,       -- FULL / WATERMARK / DAYS
    DATE_FROM        DATETIME       NULL,       -- start of the load window
    WATERMARK_TO     DATETIME       NULL,       -- watermark after the run
    INVOICES         INT NULL,                  -- invoices touched (keys)
    STG_SINVOICE  INT NULL, INS_SINVOICE  INT NULL, UPD_SINVOICE  INT NULL,
    STG_SINVOICED INT NULL, INS_SINVOICED INT NULL, UPD_SINVOICED INT NULL, DEL_SINVOICED INT NULL,
    STG_SINVOICEV INT NULL, INS_SINVOICEV INT NULL, UPD_SINVOICEV INT NULL,
    ERROR_MESSAGE    NVARCHAR(4000) NULL
);

CREATE TABLE etl.WATERMARK (
    PROC_NAME        SYSNAME        NOT NULL PRIMARY KEY,
    LAST_VALUE       DATETIME       NOT NULL,   -- max CREDATTIM_0 / UPDDATTIM_0 loaded
    UPDATED_AT       DATETIME2(0)   NOT NULL
);
GO
