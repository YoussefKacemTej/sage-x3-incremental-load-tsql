/* =============================================================
   02 - Synonyms to the source
   -------------------------------------------------------------
   The procedure only reads from src.SINVOICE, src.SINVOICED and
   src.SINVOICEV. Point the synonyms to wherever your X3 data lives;
   the procedure itself never changes.
   ============================================================= */

-- USE [DWH];
GO

DROP SYNONYM IF EXISTS src.SINVOICE;
DROP SYNONYM IF EXISTS src.SINVOICED;
DROP SYNONYM IF EXISTS src.SINVOICEV;
GO

/* ---- Option A : local demo (script 01) ---- */
CREATE SYNONYM src.SINVOICE  FOR x3demo.SINVOICE;
CREATE SYNONYM src.SINVOICED FOR x3demo.SINVOICED;
CREATE SYNONYM src.SINVOICEV FOR x3demo.SINVOICEV;
GO

/* ---- Option B : X3 database on the same server ----
CREATE SYNONYM src.SINVOICE  FOR [X3DB].[SCHEMA_X3].[SINVOICE];
CREATE SYNONYM src.SINVOICED FOR [X3DB].[SCHEMA_X3].[SINVOICED];
CREATE SYNONYM src.SINVOICEV FOR [X3DB].[SCHEMA_X3].[SINVOICEV];
*/

/* ---- Option C : X3 database through a linked server ----
CREATE SYNONYM src.SINVOICE  FOR [LINKED_SRV].[X3DB].[SCHEMA_X3].[SINVOICE];
CREATE SYNONYM src.SINVOICED FOR [LINKED_SRV].[X3DB].[SCHEMA_X3].[SINVOICED];
CREATE SYNONYM src.SINVOICEV FOR [LINKED_SRV].[X3DB].[SCHEMA_X3].[SINVOICEV];
*/
