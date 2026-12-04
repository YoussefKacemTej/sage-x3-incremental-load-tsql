/* =============================================================
   01 - OPTIONAL demo source (mock of Sage X3 tables)
   -------------------------------------------------------------
   Skip this script if you have access to a real Sage X3 database.
   Columns are a representative subset of the real X3 tables.
   ============================================================= */

-- USE [DWH];
GO

DROP TABLE IF EXISTS x3demo.SINVOICE;
DROP TABLE IF EXISTS x3demo.SINVOICED;
DROP TABLE IF EXISTS x3demo.SINVOICEV;
GO

CREATE TABLE x3demo.SINVOICE (
    NUM_0        NVARCHAR(20)   NOT NULL PRIMARY KEY,  -- invoice number
    SIVTYP_0     NVARCHAR(5)    NOT NULL,              -- invoice type
    CPY_0        NVARCHAR(5)    NOT NULL,              -- company
    FCY_0        NVARCHAR(5)    NOT NULL,              -- site
    BPCINV_0     NVARCHAR(15)   NOT NULL,              -- bill-to customer
    ACCDAT_0     DATE           NOT NULL,              -- accounting date
    CUR_0        NVARCHAR(3)    NOT NULL,              -- currency
    AMTNOT_0     DECIMAL(28,8)  NOT NULL,              -- amount excl. tax
    AMTATI_0     DECIMAL(28,8)  NOT NULL,              -- amount incl. tax
    CREDATTIM_0  DATETIME       NOT NULL,              -- creation date/time
    UPDDATTIM_0  DATETIME       NOT NULL               -- last update date/time
);

CREATE TABLE x3demo.SINVOICED (
    NUM_0        NVARCHAR(20)   NOT NULL,              -- invoice number
    SIDLIN_0     INT            NOT NULL,              -- line number
    ITMREF_0     NVARCHAR(20)   NOT NULL,              -- product
    QTY_0        DECIMAL(28,8)  NOT NULL,              -- quantity
    NETPRI_0     DECIMAL(28,8)  NOT NULL,              -- net price
    AMTNOTLIN_0  DECIMAL(28,8)  NOT NULL,              -- line amount excl. tax
    CREDATTIM_0  DATETIME       NOT NULL,
    UPDDATTIM_0  DATETIME       NOT NULL,
    CONSTRAINT PK_x3demo_SINVOICED PRIMARY KEY (NUM_0, SIDLIN_0)
);

CREATE TABLE x3demo.SINVOICEV (
    NUM_0        NVARCHAR(20)   NOT NULL PRIMARY KEY,  -- invoice number
    INVTYP_0     TINYINT        NOT NULL,              -- 1=invoice, 2=credit note...
    BPCORD_0     NVARCHAR(15)   NOT NULL,              -- sold-to customer
    SOHNUM_0     NVARCHAR(20)   NULL,                  -- origin sales order
    CREDATTIM_0  DATETIME       NOT NULL,
    UPDDATTIM_0  DATETIME       NOT NULL
);
GO

/* ---------- Sample data ----------
   INV001 : old, never touched
   INV002 : created 5 days ago, 2 lines
   INV003 : created long ago, header updated 2 days ago
   INV004 : created long ago, 3 old lines. Script 99 edits line 2000,
            removes line 3000 and adds line 4000 WITHOUT touching the
            header: line 1000 must survive untouched.               */
DECLARE @old DATETIME = DATEADD(DAY, -120, GETDATE());
DECLARE @d90 DATETIME = DATEADD(DAY, -90,  GETDATE());
DECLARE @d5  DATETIME = DATEADD(DAY, -5,   GETDATE());
DECLARE @d2  DATETIME = DATEADD(DAY, -2,   GETDATE());

INSERT INTO x3demo.SINVOICE VALUES
 ('INV001','FAC','CPY01','FCY01','CUST001',CAST(@old AS DATE),'EUR',1000,1190,@old,@old),
 ('INV002','FAC','CPY01','FCY01','CUST002',CAST(@d5  AS DATE),'EUR', 500, 595,@d5 ,@d5 ),
 ('INV003','FAC','CPY01','FCY02','CUST003',CAST(@old AS DATE),'EUR', 200, 238,@old,@d2 ),
 ('INV004','FAC','CPY01','FCY01','CUST004',CAST(@d90 AS DATE),'EUR', 600, 714,@d90,@d90);

INSERT INTO x3demo.SINVOICED VALUES
 ('INV001',1000,'ITEM-A',10,100,1000,@old,@old),
 ('INV002',1000,'ITEM-B', 5, 60, 300,@d5 ,@d5 ),
 ('INV002',2000,'ITEM-C', 2,100, 200,@d5 ,@d5 ),
 ('INV003',1000,'ITEM-A', 2,100, 200,@old,@d2 ),
 ('INV004',1000,'ITEM-A', 1,100, 100,@d90,@d90),
 ('INV004',2000,'ITEM-B', 5, 60, 300,@d90,@d90),
 ('INV004',3000,'ITEM-C', 2,100, 200,@d90,@d90);

INSERT INTO x3demo.SINVOICEV VALUES
 ('INV001',1,'CUST001','SO001',@old,@old),
 ('INV002',1,'CUST002','SO002',@d5 ,@d5 ),
 ('INV003',1,'CUST003',NULL   ,@old,@d2 ),
 ('INV004',1,'CUST004','SO004',@d90,@d90);
GO
