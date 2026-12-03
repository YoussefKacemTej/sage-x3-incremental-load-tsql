# Sage X3 Incremental Load: SSIS Package Rewritten in T-SQL

An incremental load of **Sage X3 sales invoices** (`SINVOICE`, `SINVOICED`, `SINVOICEV`) into a SQL Server data warehouse. An SSIS package is replaced by a single **T-SQL stored procedure** scheduled with **SQL Server Agent**.

## Before: the SSIS package

![SSIS package](docs/ssis_package.png)

The package used one Execute SQL Task per step and three parallel branches (header, lines, V table).

## After: one stored procedure

`etl.usp_Load_SINVOICE` does the same work in four steps, inside **one transaction**:

| Step | Action |
|------|--------|
| 1 | `TRUNCATE` the staging tables |
| 2 | Load staging with rows **created or updated in the last N days** (`CREDATTIM_0` / `UPDDATTIM_0`) |
| 3 | `DELETE` from the main tables every invoice present in staging, matched on `NUM_0` |
| 4 | `INSERT` the staging rows into the main tables |

```sql
EXEC etl.usp_Load_SINVOICE;            -- default: last 30 days
EXEC etl.usp_Load_SINVOICE @Days = 7;  -- custom window
```

## Design choices

- **All-or-nothing.** `SET XACT_ABORT ON` plus one transaction means that if any step fails, the main tables are left exactly as they were.
- **Visible failures.** The `CATCH` block logs the error and then re-raises it with `THROW`, so the SQL Agent job shows as failed.
- **Lines deleted by invoice number.** Deleting by `NUM_0` (and not `NUM_0 + SIDLIN_0`) means lines removed from an invoice in X3 also disappear from the target.
- **Synonyms for the source.** The procedure reads only from `src.*`. Moving from a demo to a same-server X3 database or a linked server means changing the synonyms, not the code.
- **Run log.** Every run writes its status, load window, row counts per table and any error message to `etl.LOAD_LOG`.
- **Explicit column lists.** There is no `SELECT *`, so a column added in X3 can't break the load.

## Project structure

```
sql/
├── 00_create_schemas.sql        src / stg / etl / x3demo schemas
├── 01_demo_source_tables.sql    OPTIONAL: mock X3 tables + sample data
├── 02_create_synonyms.sql       point src.* to demo, local X3 or linked server
├── 03_create_staging_tables.sql
├── 04_create_main_tables.sql
├── 05_create_log_table.sql
├── 06_usp_Load_SINVOICE.sql     the stored procedure
├── 07_create_agent_job.sql      daily job at 02:00
└── 99_demo_run.sql              end-to-end demo
docs/
└── ssis_package.png
```

## Quick start (demo, no Sage X3 needed)

1. Create an empty database, for example `DWH`.
2. Run scripts `00` to `06` in order, keeping **Option A** in `02_create_synonyms.sql`.
3. Run `99_demo_run.sql`. It shows:
   - the first load (an old invoice outside the window is skipped)
   - a line deleted and a line updated in the source, then the second load bringing the target back in sync
   - the run history in `etl.LOAD_LOG`

## Using it with a real Sage X3 database

1. In `02_create_synonyms.sql`, use **Option B** (same server) or **Option C** (linked server) and replace `X3DB`, `SCHEMA_X3` and `LINKED_SRV` with your names.
2. Adjust the column lists in scripts `03`, `04` and `06` to the columns you need.
3. Replace `DWH` in `07_create_agent_job.sql` and run it.

## Possible improvements

- **Driven by the header.** In some setups, changing a line only updates the header's date. In that case, load the lines with `WHERE NUM_0 IN (SELECT NUM_0 FROM stg.SINVOICE)` instead of filtering them on their own dates.
- **Watermark table.** Store the last successful load time and load from there, instead of a fixed number of days.
- **`MERGE` version.** Replace delete + insert with `MERGE` (the original package had disabled MERGE steps).
- **Hard deletes.** Detect invoices deleted in X3. A window-based load can't see those.

## Tech

SQL Server 2016 SP1+ (`CREATE OR ALTER`, `DROP ... IF EXISTS`) · T-SQL · SQL Server Agent · Sage X3

## License

MIT. See [LICENSE](LICENSE).
