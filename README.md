# Sage X3 Incremental Load: SSIS Package Rewritten in T-SQL

An incremental load of **Sage X3 sales invoices** (`SINVOICE`, `SINVOICED`, `SINVOICEV`) into a SQL Server data warehouse. An SSIS package is replaced by a single **T-SQL stored procedure** scheduled with **SQL Server Agent**.

## Before: the SSIS package

![SSIS package](docs/ssis_package.png)

The package used one Execute SQL Task per step and three parallel branches (header, lines, V table).

## After: one stored procedure

`etl.usp_Load_SINVOICE` does the same work in five steps:

| Step | Action |
|------|--------|
| 0 | Take an application lock, so two runs can never overlap |
| 1 | Work out the load window: from the **watermark** (normal run), the last **N days** (manual reload), or everything (first run) |
| 2 | Find the **invoices touched** in the window: header, **any line** or V row created or updated |
| 3 | Stage the **complete** invoices: header, **all** lines (also the old untouched ones) and V row |
| 4 | In **one transaction**: `MERGE` the three main tables and move the watermark forward |

```sql
EXEC etl.usp_Load_SINVOICE;             -- normal run: from the watermark (first run = full load)
EXEC etl.usp_Load_SINVOICE @Days = 30;  -- manual reload of the last 30 days
```

## Why a MERGE scoped to the touched invoices

In X3, a user can **edit lines, add lines and remove lines** on the same invoice. A plain `MERGE` on the lines table can't handle that: with `WHEN NOT MATCHED BY SOURCE THEN DELETE` it would delete every line not in staging, which is almost the whole table, and without it removed lines would never be deleted.

So the line `MERGE` uses a CTE as its target that holds **only the lines of the touched invoices**:

| Line is... | Action |
|------------|--------|
| in staging and in the target, with different values | `UPDATE` (line edited) |
| in staging only | `INSERT` (line added) |
| in the target only, on a touched invoice | `DELETE` (line removed) |
| on an invoice that was not touched | not looked at |

This only works because step 3 stages **all** lines of a touched invoice. If only the changed lines were staged, the untouched lines would look "removed" and be deleted.

## Design choices

- **All-or-nothing.** `SET XACT_ABORT ON` plus one transaction around the three `MERGE`s and the watermark update means that if any step fails, the main tables and the watermark are left exactly as they were.
- **Short transaction.** Staging is loaded *before* the transaction starts. The main tables are only locked while the `MERGE`s run, not while data is read from X3 (which can be slow over a linked server).
- **Only real changes are written.** Rows are updated only when a value differs (`EXISTS (... EXCEPT ...)`, which also handles `NULL`s). Unchanged rows are not rewritten, and `ETL_LOADDAT` tells you when a row last changed.
- **Watermark.** `etl.WATERMARK` stores the highest X3 timestamp loaded. Each run reads from there, minus an overlap (`@OverlapMinutes`, 60 by default) to catch late commits in X3. Nothing is missed if the job doesn't run for a few days, and since the watermark comes from X3's own timestamps, the time zone of the X3 server doesn't matter. It never moves backward after a `@Days` reload, and a `@Days` run never creates it, so the first normal run is always a full load.
- **Safe to re-run.** Loading the same data twice changes nothing: the `MERGE` finds no differences.
- **One run at a time.** `sp_getapplock` makes a second run fail immediately instead of mixing up the staging tables.
- **Visible failures.** The `CATCH` block logs the error and then re-raises it with `THROW`, so the SQL Agent job shows as failed.
- **Synonyms for the source.** The procedure reads only from `src.*`. Moving from a demo to a same-server X3 database or a linked server means changing the synonyms, not the code.
- **Run log.** Every run writes its mode, load window, watermark, and the rows staged / inserted / updated / deleted per table to `etl.LOAD_LOG`.
- **Explicit column lists.** There is no `SELECT *` in the load, so a column added in X3 can't break it.

## Known limits

- **Deleted invoices.** An invoice deleted entirely in X3 leaves no timestamp behind, so it stays in the warehouse. Handling this would need a periodic key comparison or X3's deletion logs.
- **A line removed with nothing else changed.** A line removal is detected only when something else on the invoice was created or updated in the window (in practice X3 updates the header totals and date when a line is removed).

## Project structure

```
sql/
├── 00_create_schemas.sql        src / stg / etl / x3demo schemas
├── 01_demo_source_tables.sql    OPTIONAL: mock X3 tables + sample data
├── 02_create_synonyms.sql       point src.* to demo, local X3 or linked server
├── 03_create_staging_tables.sql invoice keys + complete invoices
├── 04_create_main_tables.sql
├── 05_create_log_table.sql      run log + watermark
├── 06_usp_Load_SINVOICE.sql     the stored procedure
├── 07_create_agent_job.sql      daily job at 02:00
└── 99_demo_run.sql              end-to-end demo with checks
docs/
└── ssis_package.png
```

## Quick start (demo, no Sage X3 needed)

1. Create an empty database, for example `DWH`.
2. Run scripts `00` to `06` in order, keeping **Option A** in `02_create_synonyms.sql`.
3. Run `99_demo_run.sql`. It shows:
   - the first run: a full load, because there is no watermark yet
   - on invoice `INV004`: a line edited, a line removed and a line added **without touching the header**. The second run applies all three, and the old untouched line 1000 stays in place with its original `ETL_LOADDAT`
   - a new invoice picked up through the watermark
   - a run with no changes and a `@Days` reload, both writing 0 rows
   - checks comparing source and target, which must all return 0 rows
   - the run history in `etl.LOAD_LOG` and the watermark

## Using it with a real Sage X3 database

1. In `02_create_synonyms.sql`, use **Option B** (same server) or **Option C** (linked server) and replace `X3DB`, `SCHEMA_X3` and `LINKED_SRV` with your names.
2. Adjust the column lists in scripts `03`, `04` and `06` to the columns you need.
3. Replace `DWH` in `07_create_agent_job.sql` and run it.

## Tech

SQL Server 2016 SP1+ (`CREATE OR ALTER`, `DROP ... IF EXISTS`) · T-SQL · `MERGE` · SQL Server Agent · Sage X3

## License

MIT. See [LICENSE](LICENSE).
