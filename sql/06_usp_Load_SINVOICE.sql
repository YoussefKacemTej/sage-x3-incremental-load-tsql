/* =============================================================
   06 - etl.usp_Load_SINVOICE
   -------------------------------------------------------------
   Incremental load of Sage X3 sales invoices (header, lines, V table).
   Replaces the SSIS package shown in docs/ssis_package.png.

   Steps
     0. Take an application lock (two runs can never overlap)
     1. Work out the load window (watermark, @Days, or full load)
     2. Find the invoices touched in the window: header, ANY line,
        or V row created/updated -> stg.INVOICE_KEYS
     3. Stage the COMPLETE invoices for those keys: header, ALL lines
        (also the old untouched ones) and V row
     4. In one transaction: MERGE the three main tables and move the
        watermark forward

   Why a MERGE scoped to the touched invoices?
     In X3 a user can edit lines, add lines and remove lines on the
     same invoice. The line MERGE uses as its target only the lines of
     the touched invoices (a CTE), so:
       - line in staging and in target, values differ -> UPDATE
       - line in staging only                         -> INSERT (added)
       - line in target only, invoice touched         -> DELETE (removed)
     Lines of invoices that were not touched are never looked at.
     Rows whose values did not change are not rewritten.

   Why stage ALL lines of a touched invoice?
     If only the changed lines were staged, the scoped MERGE would see
     the untouched lines as "removed" and delete them.

   Usage
     EXEC etl.usp_Load_SINVOICE;              -- normal run: from the watermark
                                              -- (first run = full load)
     EXEC etl.usp_Load_SINVOICE @Days = 30;   -- manual reload of the last 30 days
   ============================================================= */

-- USE [DWH];
GO

CREATE OR ALTER PROCEDURE etl.usp_Load_SINVOICE
    @Days           INT = NULL,   -- NULL = use the watermark; a value = reload the last N days
    @OverlapMinutes INT = 60      -- re-read this much before the watermark (late commits in X3)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;   -- any runtime error dooms and rolls back the transaction

    DECLARE @ProcName  NVARCHAR(255) = CONCAT(OBJECT_SCHEMA_NAME(@@PROCID), N'.', OBJECT_NAME(@@PROCID));
    DECLARE @LogId     INT,
            @LockRc    INT,
            @LoadMode  VARCHAR(10),
            @Watermark DATETIME,
            @DateFrom  DATETIME,
            @MaxSeen   DATETIME,
            @Invoices  INT;

    DECLARE @StgH INT, @StgD INT, @StgV INT;
    DECLARE @Actions TABLE (TBL VARCHAR(10) NOT NULL, ACT NVARCHAR(10) NOT NULL);

    INSERT INTO etl.LOAD_LOG (PROC_NAME, START_TIME, STATUS)
    VALUES (@ProcName, SYSDATETIME(), 'RUNNING');
    SET @LogId = SCOPE_IDENTITY();

    BEGIN TRY
        /* ---------------------------------------------------------
           0. ONE RUN AT A TIME
           --------------------------------------------------------- */
        EXEC @LockRc = sp_getapplock
             @Resource    = @ProcName,
             @LockMode    = 'Exclusive',
             @LockOwner   = 'Session',
             @LockTimeout = 0;
        IF @LockRc < 0
            THROW 50001, 'etl.usp_Load_SINVOICE is already running.', 1;

        /* ---------------------------------------------------------
           1. LOAD WINDOW
           --------------------------------------------------------- */
        SELECT @Watermark = LAST_VALUE
        FROM   etl.WATERMARK
        WHERE  PROC_NAME = @ProcName;

        IF @Days IS NOT NULL
        BEGIN
            SET @LoadMode = 'DAYS';
            SET @DateFrom = DATEADD(DAY, -@Days, CAST(CAST(GETDATE() AS DATE) AS DATETIME));
        END
        ELSE IF @Watermark IS NULL
        BEGIN
            SET @LoadMode = 'FULL';
            SET @DateFrom = '19000101';
        END
        ELSE
        BEGIN
            SET @LoadMode = 'WATERMARK';
            SET @DateFrom = DATEADD(MINUTE, -@OverlapMinutes, @Watermark);
        END;

        UPDATE etl.LOAD_LOG
        SET    LOAD_MODE = @LoadMode, DATE_FROM = @DateFrom
        WHERE  LOG_ID = @LogId;

        /* ---------------------------------------------------------
           2. TOUCHED INVOICES (outside the transaction: staging only)
           --------------------------------------------------------- */
        TRUNCATE TABLE stg.INVOICE_KEYS;
        TRUNCATE TABLE stg.SINVOICE;
        TRUNCATE TABLE stg.SINVOICED;
        TRUNCATE TABLE stg.SINVOICEV;

        INSERT INTO stg.INVOICE_KEYS (NUM_0)
        SELECT NUM_0 FROM src.SINVOICE
        WHERE  CREDATTIM_0 >= @DateFrom OR UPDDATTIM_0 >= @DateFrom
        UNION
        SELECT NUM_0 FROM src.SINVOICED
        WHERE  CREDATTIM_0 >= @DateFrom OR UPDDATTIM_0 >= @DateFrom
        UNION
        SELECT NUM_0 FROM src.SINVOICEV
        WHERE  CREDATTIM_0 >= @DateFrom OR UPDDATTIM_0 >= @DateFrom;
        SET @Invoices = @@ROWCOUNT;

        /* ---------------------------------------------------------
           3. STAGE THE COMPLETE INVOICES
           --------------------------------------------------------- */
        INSERT INTO stg.SINVOICE
              (NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
               AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT s.NUM_0, s.SIVTYP_0, s.CPY_0, s.FCY_0, s.BPCINV_0, s.ACCDAT_0, s.CUR_0,
               s.AMTNOT_0, s.AMTATI_0, s.CREDATTIM_0, s.UPDDATTIM_0
        FROM   src.SINVOICE     AS s
        JOIN   stg.INVOICE_KEYS AS k ON k.NUM_0 = s.NUM_0;
        SET @StgH = @@ROWCOUNT;

        INSERT INTO stg.SINVOICED
              (NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
               CREDATTIM_0, UPDDATTIM_0)
        SELECT s.NUM_0, s.SIDLIN_0, s.ITMREF_0, s.QTY_0, s.NETPRI_0, s.AMTNOTLIN_0,
               s.CREDATTIM_0, s.UPDDATTIM_0
        FROM   src.SINVOICED    AS s
        JOIN   stg.INVOICE_KEYS AS k ON k.NUM_0 = s.NUM_0;
        SET @StgD = @@ROWCOUNT;

        INSERT INTO stg.SINVOICEV
              (NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0)
        SELECT s.NUM_0, s.INVTYP_0, s.BPCORD_0, s.SOHNUM_0, s.CREDATTIM_0, s.UPDDATTIM_0
        FROM   src.SINVOICEV    AS s
        JOIN   stg.INVOICE_KEYS AS k ON k.NUM_0 = s.NUM_0;
        SET @StgV = @@ROWCOUNT;

        -- Highest X3 timestamp seen in this run: the next watermark
        SELECT @MaxSeen = MAX(x.v)
        FROM (
            SELECT CREDATTIM_0, UPDDATTIM_0 FROM stg.SINVOICE
            UNION ALL
            SELECT CREDATTIM_0, UPDDATTIM_0 FROM stg.SINVOICED
            UNION ALL
            SELECT CREDATTIM_0, UPDDATTIM_0 FROM stg.SINVOICEV
        ) AS r (c, u)
        CROSS APPLY (VALUES (r.c), (r.u)) AS x (v);

        /* ---------------------------------------------------------
           4. MERGE INTO THE MAIN TABLES (all or nothing)
           --------------------------------------------------------- */
        BEGIN TRANSACTION;

        -- 4a. Header: insert new invoices, update changed ones
        MERGE dbo.SINVOICE WITH (HOLDLOCK) AS t
        USING stg.SINVOICE AS s
           ON t.NUM_0 = s.NUM_0
        WHEN MATCHED AND EXISTS (
                SELECT s.SIVTYP_0, s.CPY_0, s.FCY_0, s.BPCINV_0, s.ACCDAT_0, s.CUR_0,
                       s.AMTNOT_0, s.AMTATI_0, s.CREDATTIM_0, s.UPDDATTIM_0
                EXCEPT
                SELECT t.SIVTYP_0, t.CPY_0, t.FCY_0, t.BPCINV_0, t.ACCDAT_0, t.CUR_0,
                       t.AMTNOT_0, t.AMTATI_0, t.CREDATTIM_0, t.UPDDATTIM_0)
            THEN UPDATE SET
                 SIVTYP_0 = s.SIVTYP_0, CPY_0 = s.CPY_0, FCY_0 = s.FCY_0,
                 BPCINV_0 = s.BPCINV_0, ACCDAT_0 = s.ACCDAT_0, CUR_0 = s.CUR_0,
                 AMTNOT_0 = s.AMTNOT_0, AMTATI_0 = s.AMTATI_0,
                 CREDATTIM_0 = s.CREDATTIM_0, UPDDATTIM_0 = s.UPDDATTIM_0,
                 ETL_LOADDAT = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (NUM_0, SIVTYP_0, CPY_0, FCY_0, BPCINV_0, ACCDAT_0, CUR_0,
                         AMTNOT_0, AMTATI_0, CREDATTIM_0, UPDDATTIM_0)
                 VALUES (s.NUM_0, s.SIVTYP_0, s.CPY_0, s.FCY_0, s.BPCINV_0, s.ACCDAT_0, s.CUR_0,
                         s.AMTNOT_0, s.AMTATI_0, s.CREDATTIM_0, s.UPDDATTIM_0)
        OUTPUT 'SINVOICE', $action INTO @Actions (TBL, ACT);

        -- 4b. V table: same pattern as the header
        MERGE dbo.SINVOICEV WITH (HOLDLOCK) AS t
        USING stg.SINVOICEV AS s
           ON t.NUM_0 = s.NUM_0
        WHEN MATCHED AND EXISTS (
                SELECT s.INVTYP_0, s.BPCORD_0, s.SOHNUM_0, s.CREDATTIM_0, s.UPDDATTIM_0
                EXCEPT
                SELECT t.INVTYP_0, t.BPCORD_0, t.SOHNUM_0, t.CREDATTIM_0, t.UPDDATTIM_0)
            THEN UPDATE SET
                 INVTYP_0 = s.INVTYP_0, BPCORD_0 = s.BPCORD_0, SOHNUM_0 = s.SOHNUM_0,
                 CREDATTIM_0 = s.CREDATTIM_0, UPDDATTIM_0 = s.UPDDATTIM_0,
                 ETL_LOADDAT = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET
            THEN INSERT (NUM_0, INVTYP_0, BPCORD_0, SOHNUM_0, CREDATTIM_0, UPDDATTIM_0)
                 VALUES (s.NUM_0, s.INVTYP_0, s.BPCORD_0, s.SOHNUM_0, s.CREDATTIM_0, s.UPDDATTIM_0)
        OUTPUT 'SINVOICEV', $action INTO @Actions (TBL, ACT);

        -- 4c. Lines: target = only the lines of the touched invoices,
        --     so "not in staging" means "removed from the invoice in X3"
        WITH tgt AS (
            SELECT d.NUM_0, d.SIDLIN_0, d.ITMREF_0, d.QTY_0, d.NETPRI_0, d.AMTNOTLIN_0,
                   d.CREDATTIM_0, d.UPDDATTIM_0, d.ETL_LOADDAT
            FROM   dbo.SINVOICED AS d WITH (HOLDLOCK)
            WHERE  EXISTS (SELECT 1 FROM stg.INVOICE_KEYS AS k WHERE k.NUM_0 = d.NUM_0)
        )
        MERGE tgt AS t
        USING stg.SINVOICED AS s
           ON t.NUM_0 = s.NUM_0 AND t.SIDLIN_0 = s.SIDLIN_0
        WHEN MATCHED AND EXISTS (
                SELECT s.ITMREF_0, s.QTY_0, s.NETPRI_0, s.AMTNOTLIN_0, s.CREDATTIM_0, s.UPDDATTIM_0
                EXCEPT
                SELECT t.ITMREF_0, t.QTY_0, t.NETPRI_0, t.AMTNOTLIN_0, t.CREDATTIM_0, t.UPDDATTIM_0)
            THEN UPDATE SET                                      -- line edited
                 ITMREF_0 = s.ITMREF_0, QTY_0 = s.QTY_0, NETPRI_0 = s.NETPRI_0,
                 AMTNOTLIN_0 = s.AMTNOTLIN_0,
                 CREDATTIM_0 = s.CREDATTIM_0, UPDDATTIM_0 = s.UPDDATTIM_0,
                 ETL_LOADDAT = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET                               -- line added
            THEN INSERT (NUM_0, SIDLIN_0, ITMREF_0, QTY_0, NETPRI_0, AMTNOTLIN_0,
                         CREDATTIM_0, UPDDATTIM_0, ETL_LOADDAT)
                 VALUES (s.NUM_0, s.SIDLIN_0, s.ITMREF_0, s.QTY_0, s.NETPRI_0, s.AMTNOTLIN_0,
                         s.CREDATTIM_0, s.UPDDATTIM_0, SYSDATETIME())
        WHEN NOT MATCHED BY SOURCE                               -- line removed
            THEN DELETE
        OUTPUT 'SINVOICED', $action INTO @Actions (TBL, ACT);

        -- 4d. Move the watermark forward, never backward (e.g. after a @Days reload).
        --     A @Days run never CREATES the watermark: it did not load older
        --     invoices, so the first normal run must still be a full load.
        IF @MaxSeen IS NOT NULL
           AND (   (@Watermark IS NULL AND @LoadMode <> 'DAYS')
                OR  @MaxSeen > @Watermark)
        BEGIN
            UPDATE etl.WATERMARK
            SET    LAST_VALUE = @MaxSeen, UPDATED_AT = SYSDATETIME()
            WHERE  PROC_NAME = @ProcName;

            IF @@ROWCOUNT = 0
                INSERT INTO etl.WATERMARK (PROC_NAME, LAST_VALUE, UPDATED_AT)
                VALUES (@ProcName, @MaxSeen, SYSDATETIME());

            SET @Watermark = @MaxSeen;
        END;

        COMMIT TRANSACTION;

        /* ---------------------------------------------------------
           5. LOG AND RELEASE
           --------------------------------------------------------- */
        UPDATE l
        SET    END_TIME = SYSDATETIME(), STATUS = 'SUCCESS',
               WATERMARK_TO  = @Watermark,
               INVOICES      = @Invoices,
               STG_SINVOICE  = @StgH,
               INS_SINVOICE  = a.InsH, UPD_SINVOICE  = a.UpdH,
               STG_SINVOICED = @StgD,
               INS_SINVOICED = a.InsD, UPD_SINVOICED = a.UpdD, DEL_SINVOICED = a.DelD,
               STG_SINVOICEV = @StgV,
               INS_SINVOICEV = a.InsV, UPD_SINVOICEV = a.UpdV
        FROM   etl.LOAD_LOG AS l
        CROSS JOIN (
            SELECT InsH = COUNT(CASE WHEN TBL = 'SINVOICE'  AND ACT = 'INSERT' THEN 1 END),
                   UpdH = COUNT(CASE WHEN TBL = 'SINVOICE'  AND ACT = 'UPDATE' THEN 1 END),
                   InsD = COUNT(CASE WHEN TBL = 'SINVOICED' AND ACT = 'INSERT' THEN 1 END),
                   UpdD = COUNT(CASE WHEN TBL = 'SINVOICED' AND ACT = 'UPDATE' THEN 1 END),
                   DelD = COUNT(CASE WHEN TBL = 'SINVOICED' AND ACT = 'DELETE' THEN 1 END),
                   InsV = COUNT(CASE WHEN TBL = 'SINVOICEV' AND ACT = 'INSERT' THEN 1 END),
                   UpdV = COUNT(CASE WHEN TBL = 'SINVOICEV' AND ACT = 'UPDATE' THEN 1 END)
            FROM   @Actions
        ) AS a
        WHERE  l.LOG_ID = @LogId;

        EXEC sp_releaseapplock @Resource = @ProcName, @LockOwner = 'Session';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF APPLOCK_MODE('public', @ProcName, 'Session') <> 'NoLock'
            EXEC sp_releaseapplock @Resource = @ProcName, @LockOwner = 'Session';

        UPDATE etl.LOAD_LOG
        SET    END_TIME = SYSDATETIME(), STATUS = 'FAILED',
               ERROR_MESSAGE = CONCAT('Error ', ERROR_NUMBER(), ' line ', ERROR_LINE(), ': ', ERROR_MESSAGE())
        WHERE  LOG_ID = @LogId;

        THROW;   -- re-raise so the SQL Agent job is marked as failed
    END CATCH
END;
GO
