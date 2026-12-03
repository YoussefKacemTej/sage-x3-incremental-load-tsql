/* =============================================================
   05 - ETL log table
   -------------------------------------------------------------
   One row per run: status, row counts per table, error message.
   ============================================================= */

-- USE [DWH];
GO

DROP TABLE IF EXISTS etl.LOAD_LOG;
GO

CREATE TABLE etl.LOAD_LOG (
    LOG_ID           INT IDENTITY(1,1) PRIMARY KEY,
    PROC_NAME        SYSNAME        NOT NULL,
    START_TIME       DATETIME2(0)   NOT NULL,
    END_TIME         DATETIME2(0)   NULL,
    STATUS           VARCHAR(10)    NOT NULL,   -- RUNNING / SUCCESS / FAILED
    DATE_FROM        DATETIME       NULL,       -- start of the load window
    STG_SINVOICE     INT NULL,  DEL_SINVOICE  INT NULL,  INS_SINVOICE  INT NULL,
    STG_SINVOICED    INT NULL,  DEL_SINVOICED INT NULL,  INS_SINVOICED INT NULL,
    STG_SINVOICEV    INT NULL,  DEL_SINVOICEV INT NULL,  INS_SINVOICEV INT NULL,
    ERROR_MESSAGE    NVARCHAR(4000) NULL
);
GO
