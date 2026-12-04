/* =============================================================
   99 - Demo run (requires scripts 00 to 06 with Option A synonyms)
   -------------------------------------------------------------
   Run it on fresh objects: re-run scripts 01, 03, 04 and 05 first
   if you want to start the demo again.
   ============================================================= */

-- USE [DWH];
GO

/* ---------------------------------------------------------------
   Run 1 : no watermark yet -> FULL load, all 4 invoices
   --------------------------------------------------------------- */
EXEC etl.usp_Load_SINVOICE;

SELECT * FROM dbo.SINVOICED WHERE NUM_0 = 'INV004' ORDER BY SIDLIN_0;

WAITFOR DELAY '00:00:02';   -- so the ETL_LOADDAT of run 2 is visibly different
GO

/* ---------------------------------------------------------------
   Changes in X3
     INV004 : line 2000 edited, line 3000 removed, line 4000 added.
              The header is NOT touched, and line 1000 is old and
              untouched: it must stay in the target as it is.
     INV005 : a brand-new invoice
   --------------------------------------------------------------- */
UPDATE x3demo.SINVOICED
SET    QTY_0 = 8, AMTNOTLIN_0 = 480, UPDDATTIM_0 = GETDATE()
WHERE  NUM_0 = 'INV004' AND SIDLIN_0 = 2000;

DELETE FROM x3demo.SINVOICED
WHERE  NUM_0 = 'INV004' AND SIDLIN_0 = 3000;

INSERT INTO x3demo.SINVOICED VALUES
 ('INV004',4000,'ITEM-D', 3, 50, 150, GETDATE(), GETDATE());

INSERT INTO x3demo.SINVOICE  VALUES
 ('INV005','FAC','CPY01','FCY01','CUST005',CAST(GETDATE() AS DATE),'EUR',150,178.5,GETDATE(),GETDATE());
INSERT INTO x3demo.SINVOICED VALUES
 ('INV005',1000,'ITEM-A', 1,150, 150, GETDATE(), GETDATE());
INSERT INTO x3demo.SINVOICEV VALUES
 ('INV005',1,'CUST005','SO005',GETDATE(),GETDATE());
GO

/* ---------------------------------------------------------------
   Run 2 : WATERMARK mode. Expected in etl.LOAD_LOG:
     SINVOICE  : 1 insert (INV005)
     SINVOICED : 2 inserts (INV004/4000, INV005/1000),
                 1 update (INV004/2000), 1 delete (INV004/3000)
     SINVOICEV : 1 insert (INV005)
   INV004 line 1000 keeps its ETL_LOADDAT from run 1.
   --------------------------------------------------------------- */
EXEC etl.usp_Load_SINVOICE;

SELECT * FROM dbo.SINVOICED WHERE NUM_0 = 'INV004' ORDER BY SIDLIN_0;
GO

/* ---------------------------------------------------------------
   Run 3 : nothing changed. The overlap re-reads the latest invoices
   but the MERGE finds no difference: 0 insert / update / delete.
   Run 4 : manual reload of the last 30 days. Same result, and the
   watermark does not move backward.
   --------------------------------------------------------------- */
EXEC etl.usp_Load_SINVOICE;
EXEC etl.usp_Load_SINVOICE @Days = 30;
GO

/* ---------------------------------------------------------------
   Check : the target must be identical to the source.
   Every query below must return 0 rows.
   --------------------------------------------------------------- */
SELECT 'missing or different in target' AS problem, * FROM (
    SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0, CREDATTIM_0, UPDDATTIM_0 FROM src.SINVOICED
    EXCEPT
    SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0, CREDATTIM_0, UPDDATTIM_0 FROM dbo.SINVOICED
) AS d
UNION ALL
SELECT 'extra in target', * FROM (
    SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0, CREDATTIM_0, UPDDATTIM_0 FROM dbo.SINVOICED
    EXCEPT
    SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0, CREDATTIM_0, UPDDATTIM_0 FROM src.SINVOICED
) AS e;

SELECT NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0, AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0 FROM src.SINVOICE
EXCEPT
SELECT NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0, AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0 FROM dbo.SINVOICE;

SELECT NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0 FROM src.SINVOICEV
EXCEPT
SELECT NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0 FROM dbo.SINVOICEV;

/* Run history and watermark */
SELECT * FROM etl.LOAD_LOG ORDER BY LOG_ID;
SELECT * FROM etl.WATERMARK;
GO
