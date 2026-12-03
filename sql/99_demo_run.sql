/* =============================================================
   99 - Demo run (requires scripts 00 to 06 with Option A synonyms)
   ============================================================= */

-- USE [DWH];
GO

/* Run 1 : INV002 and INV003 are loaded, INV001 is outside the window */
EXEC etl.usp_Load_SINVOICE @Days = 30;

SELECT * FROM dbo.SINVOICE  ORDER BY NUM_0;
SELECT * FROM dbo.SINVOICED ORDER BY NUM_0, SIDLIN_0;

/* Change in the source: line 2000 of INV002 is deleted,
   line 1000 is updated (quantity 5 -> 8) */
DELETE FROM x3demo.SINVOICED WHERE NUM_0 = 'INV002' AND SIDLIN_0 = 2000;

UPDATE x3demo.SINVOICED
SET    QTY_0 = 8, AMTNOTLIN_0 = 480, UPDDATTIM_0 = GETDATE()
WHERE  NUM_0 = 'INV002' AND SIDLIN_0 = 1000;

/* Run 2 : INV002 now has only one line, with quantity 8 */
EXEC etl.usp_Load_SINVOICE @Days = 30;

SELECT * FROM dbo.SINVOICED ORDER BY NUM_0, SIDLIN_0;

/* Run history */
SELECT * FROM etl.LOAD_LOG ORDER BY LOG_ID DESC;
GO
