/* =============================================================
   03 - Staging tables
   -------------------------------------------------------------
   stg.INVOICE_KEYS : the invoice numbers touched since the last run
                      (header, any line or V row created/updated)
   stg.SINVOICE*    : the COMPLETE invoice (header + ALL its lines +
                      V row) for every key, not only the changed rows

   Primary keys guarantee one source row per target row, which
   MERGE requires (a duplicate would make it fail).
   All tables are truncated at the start of every run.
   ============================================================= */

-- USE [DWH];
GO

DROP TABLE IF EXISTS stg.INVOICE_KEYS;
DROP TABLE IF EXISTS stg.SINVOICE;
DROP TABLE IF EXISTS stg.SINVOICED;
DROP TABLE IF EXISTS stg.SINVOICEV;
GO

CREATE TABLE stg.INVOICE_KEYS (
    NUM_0        NVARCHAR(20)   NOT NULL,
    CONSTRAINT PK_stg_INVOICE_KEYS PRIMARY KEY (NUM_0)
);

CREATE TABLE stg.SINVOICE (
    NUM_0        NVARCHAR(20)   NOT NULL,
    SIVTYP_0     NVARCHAR(5)    NOT NULL,
    CPY_0        NVARCHAR(5)    NOT NULL,
    FCY_0        NVARCHAR(5)    NOT NULL,
    BPCINV_0     NVARCHAR(15)   NOT NULL,
    ACCDAT_0     DATE           NOT NULL,
    CUR_0        NVARCHAR(3)    NOT NULL,
    AMTNOT_0     DECIMAL(28,8)  NOT NULL,
    AMTATI_0     DECIMAL(28,8)  NOT NULL,
    CREDATTIM_0  DATETIME       NOT NULL,
    UPDDATTIM_0  DATETIME       NOT NULL,
    CONSTRAINT PK_stg_SINVOICE PRIMARY KEY (NUM_0)
);

CREATE TABLE stg.SINVOICED (
    NUM_0        NVARCHAR(20)   NOT NULL,
    SIDLIN_0     INT            NOT NULL,
    ITMREF_0     NVARCHAR(20)   NOT NULL,
    QTY_0        DECIMAL(28,8)  NOT NULL,
    NETPRI_0     DECIMAL(28,8)  NOT NULL,
    AMTNOTLIN_0  DECIMAL(28,8)  NOT NULL,
    CREDATTIM_0  DATETIME       NOT NULL,
    UPDDATTIM_0  DATETIME       NOT NULL,
    CONSTRAINT PK_stg_SINVOICED PRIMARY KEY (NUM_0, SIDLIN_0)
);

CREATE TABLE stg.SINVOICEV (
    NUM_0        NVARCHAR(20)   NOT NULL,
    INVTYP_0     TINYINT        NOT NULL,
    BPCORD_0     NVARCHAR(15)   NOT NULL,
    SOHNUM_0     NVARCHAR(20)   NULL,
    CREDATTIM_0  DATETIME       NOT NULL,
    UPDDATTIM_0  DATETIME       NOT NULL,
    CONSTRAINT PK_stg_SINVOICEV PRIMARY KEY (NUM_0)
);
GO
