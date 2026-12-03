/* =============================================================
   07 - SQL Server Agent job (daily at 02:00)
   -------------------------------------------------------------
   Replace DWH with your target database name.
   ============================================================= */

USE msdb;
GO

DECLARE @JobName SYSNAME = N'ETL - Load SINVOICE from Sage X3';

IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @JobName)
    EXEC msdb.dbo.sp_delete_job @job_name = @JobName;

EXEC msdb.dbo.sp_add_job
     @job_name    = @JobName,
     @description = N'Incremental load of SINVOICE / SINVOICED / SINVOICEV (last 30 days).',
     @enabled     = 1;

EXEC msdb.dbo.sp_add_jobstep
     @job_name      = @JobName,
     @step_name     = N'Run etl.usp_Load_SINVOICE',
     @subsystem     = N'TSQL',
     @database_name = N'DWH',                       -- <== your target database
     @command       = N'EXEC etl.usp_Load_SINVOICE @Days = 30;',
     @retry_attempts = 1,
     @retry_interval = 5;                           -- minutes

EXEC msdb.dbo.sp_add_schedule
     @schedule_name     = N'Daily 02:00 - SINVOICE',
     @freq_type         = 4,        -- daily
     @freq_interval     = 1,        -- every day
     @active_start_time = 020000;   -- HHMMSS

EXEC msdb.dbo.sp_attach_schedule
     @job_name      = @JobName,
     @schedule_name = N'Daily 02:00 - SINVOICE';

EXEC msdb.dbo.sp_add_jobserver
     @job_name = @JobName;   -- local server
GO
