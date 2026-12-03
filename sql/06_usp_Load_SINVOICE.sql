/* =============================================================
   06 - etl.usp_Load_SINVOICE
   -------------------------------------------------------------
   Incremental load of Sage X3 sales invoices (header, lines, V table).
   Replaces the SSIS package shown in docs/ssis_package.png.

   Steps
     1. Truncate staging tables
     2. Load staging with rows created OR updated in the last @Days days
     3. Delete from main tables every invoice present in staging (by NUM_0)
     4. Insert staging rows into main tables

   Why delete lines by NUM_0 (and not NUM_0 + SIDLIN_0)?
     If a line is removed from an invoice in X3, a key-by-key delete
     would leave it orphaned in the target. Deleting all lines of the
     invoice and reloading them keeps the target identical to X3.

   Note: a line is only reloaded if the line itself was created/updated
   in the window. If your X3 version updates only the header when lines
   change, use the "driven by header" variant described in the README.

   Usage
     EXEC etl.usp_Load_SINVOICE;              -- last 30 days
     EXEC etl.usp_Load_SINVOICE @Days = 7;    -- last 7 days
   ============================================================= */

-- USE [DWH];
GO

CREATE OR ALTER PROCEDURE etl.usp_Load_SINVOICE
    @Days INT = 30
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;   -- any runtime error dooms and rolls back the transaction

    DECLARE @DateFrom DATETIME = DATEADD(DAY, -@Days, CAST(CAST(GETDATE() AS DATE) AS DATETIME));
    DECLARE @LogId    INT;

    DECLARE @StgH INT, @DelH INT, @InsH INT,
            @StgD INT, @DelD INT, @InsD INT,
            @StgV INT, @DelV INT, @InsV INT;

    INSERT INTO etl.LOAD_LOG (PROC_NAME, START_TIME, STATUS, DATE_FROM)
    VALUES (OBJECT_NAME(@@PROCID), SYSDATETIME(), 'RUNNING', @DateFrom);
    SET @LogId = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        /* ---------------------------------------------------------
           1. TRUNCATE STAGING
           --------------------------------------------------------- */
        TRUNCATE TABLE stg.SINVOICE;
        TRUNCATE TABLE stg.SINVOICED;
        TRUNCATE TABLE stg.SINVOICEV;

        /* ---------------------------------------------------------
           2. LOAD STAGING (created or updated since @DateFrom)
           --------------------------------------------------------- */
        INSERT INTO stg.SINVOICE
              (NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
               AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
               AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0
        FROM   src.SINVOICE
        WHERE  CREDATTIM_0 >= @DateFrom
            OR UPDDATTIM_0 >= @DateFrom;
        SET @StgH = @@ROWCOUNT;

        INSERT INTO stg.SINVOICED
              (NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
               CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
               CREDATTIM_0, UPDDATTIM_0
        FROM   src.SINVOICED
        WHERE  CREDATTIM_0 >= @DateFrom
            OR UPDDATTIM_0 >= @DateFrom;
        SET @StgD = @@ROWCOUNT;

        INSERT INTO stg.SINVOICEV
              (NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0
        FROM   src.SINVOICEV
        WHERE  CREDATTIM_0 >= @DateFrom
            OR UPDDATTIM_0 >= @DateFrom;
        SET @StgV = @@ROWCOUNT;

        /* ---------------------------------------------------------
           3. DELETE FROM MAIN the invoices found in staging
           --------------------------------------------------------- */
        DELETE m
        FROM   dbo.SINVOICE AS m
        WHERE  EXISTS (SELECT 1 FROM stg.SINVOICE AS s WHERE s.NUM_0 = m.NUM_0);
        SET @DelH = @@ROWCOUNT;

        DELETE m
        FROM   dbo.SINVOICED AS m
        WHERE  EXISTS (SELECT 1 FROM stg.SINVOICED AS s WHERE s.NUM_0 = m.NUM_0);
        SET @DelD = @@ROWCOUNT;

        DELETE m
        FROM   dbo.SINVOICEV AS m
        WHERE  EXISTS (SELECT 1 FROM stg.SINVOICEV AS s WHERE s.NUM_0 = m.NUM_0);
        SET @DelV = @@ROWCOUNT;

        /* ---------------------------------------------------------
           4. INSERT INTO MAIN from staging
           --------------------------------------------------------- */
        INSERT INTO dbo.SINVOICE
              (NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
               AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
               AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0
        FROM   stg.SINVOICE;
        SET @InsH = @@ROWCOUNT;

        INSERT INTO dbo.SINVOICED
              (NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
               CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
               CREDATTIM_0, UPDDATTIM_0
        FROM   stg.SINVOICED;
        SET @InsD = @@ROWCOUNT;

        INSERT INTO dbo.SINVOICEV
              (NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0
        FROM   stg.SINVOICEV;
        SET @InsV = @@ROWCOUNT;

        COMMIT TRANSACTION;

        UPDATE etl.LOAD_LOG
        SET    END_TIME = SYSDATETIME(), STATUS = 'SUCCESS',
               STG_SINVOICE  = @StgH, DEL_SINVOICE  = @DelH, INS_SINVOICE  = @InsH,
               STG_SINVOICED = @StgD, DEL_SINVOICED = @DelD, INS_SINVOICED = @InsD,
               STG_SINVOICEV = @StgV, DEL_SINVOICEV = @DelV, INS_SINVOICEV = @InsV
        WHERE  LOG_ID = @LogId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE etl.LOAD_LOG
        SET    END_TIME = SYSDATETIME(), STATUS = 'FAILED',
               ERROR_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ' line ', ERROR_LINE(), ': ', ERROR_MESSAGE())
        WHERE  LOG_ID = @LogId;

        THROW;   -- re-raise so the SQL Agent job is marked as failed
    END CATCH
END;
GO
