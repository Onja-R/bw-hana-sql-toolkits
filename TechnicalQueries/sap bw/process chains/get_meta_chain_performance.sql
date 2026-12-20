--************************************************************************************************************************************
--* Meta chain performance : META_CHAIN_ID                                                                                            *
--*                                                                                                                                  *
--* Step 1 : every DTP of the meta chain, at any sub-chain level.                                                                    *
--*   RSPCCHAIN holds one row per process of a chain (TYPE, VARIANTE).                                                               *
--*   A sub-chain is a process TYPE = 'CHAIN' whose VARIANTE is the sub-chain ID.                                                    *
--*   A DTP is a process TYPE = 'DTP_LOAD' whose VARIANTE is the DTP ID.                                                             *
--*   HANA SQL has no recursive CTE: the tree is unfolded level by level                                                             *
--*   (_Level0 = meta chain ... _Level5). Statement 2 checks that 5 levels are enough.                                               *
--*                                                                                                                                  *
--* Step 2 : run time (start -> end) of each DTP in the meta chain run of one date.                                                  *
--*   RSPCLOGCHAIN : one row per chain run (CHAIN_ID, LOG_ID, DATUM = start date).                                                   *
--*   RSPCPROCESSLOG : one row per process run of a chain run (LOG_ID), with                                                         *
--*   STARTTIMESTAMP / ENDTIMESTAMP (DEC 21,7 = YYYYMMDDhhmmss.fffffff, UTC).                                                        *
--*   Times are shown in CET (UTCTOLOCAL 'CET', summer time included); run times are                                                 *
--*   computed in UTC, so a daylight saving change during the night does not distort them.                                           *
--*   Sub-chain run : row TYPE = 'CHAIN' of the parent run, INSTANCE = LOG_ID of                                                     *
--*   the sub-chain run (checked by statement 5).                                                                                    *
--*   The tree is unfolded from the actual runs (not RSPCCHAIN): it only holds what ran.                                             *
--*   Order of a chain run: a process starts on the end event of its predecessor                                                     *
--*   (EVENTP_START = EVENTP_END of the previous process, same LOG_ID); the TRIGGER                                                  *
--*   has no EVENTP_START.                                                                                                           *
--*   Parameter RUN_DATE = CET start date of the meta chain run (YYYYMMDD). RSPCLOGCHAIN.DATUM /                                     *
--*   ZEIT are in UTC (run starting 00:02 CET on 11.12 = DATUM 20261210, ZEIT 230224): the filter                                    *
--*   converts them to CET.                                                                                                          *
--*                                                                                                                                  *
--* Statements                                                                                                                       *
--*   1. DTP list (one row per DTP and per chain path that runs it)                                                                  *
--*   2. Depth check: sub-chains below level 5 (must return no row)                                                                  *
--*   3. Process types found in the tree (checks DTP_LOAD and spots other load types)                                                *
--*   4. DTP run times for RUN_DATE, in the order of the process chain (with the sub-chain rows)                                     *
--*   5. Check of the sub-chain run link, per level (M_LINKED must equal M_CHAIN_PROCESSES)                                          *
--*   6. Summary of the run: DTP count, sum of DTP run times, meta chain start -> end                                                *
--*                                                                                                                                  *
--* Step 3 : composite providers (RVIOBJXREFHCPR) containing a target loaded by the meta chain run                                   *
--*   7. Important HCPR fed by the meta chain run of RUN_DATE, with their objects loaded by that run                                 *
--*      (part providers, V_MATERIAL sources); ZZ_TEST excluded                                                                     *
--*   8. Part provider types and association types in RVIOBJXREFHCPR                                                                 *
--*   9. Objects used in V_MATERIAL (CVC_MATERIAL) and their load by the meta chain run                                              *
--*  10. HCPR using V_MATERIAL (check)                                                                                              *
--*                                                                                                                                  *
--* Step 4 : DTP loads in error in the meta chain run of RUN_DATE                                                                    *
--*   RSPCPROCESSLOG.STATE = status of one process run (G green, R red, S...).                                                       *
--*   RSPCLOGCHAIN.ANALYZED_STATUS = status of a chain run (G green, R red).                                                         *
--*  11. DTP runs not green, with the status of their chain run and a later green run of the same DTP                                *
--*  12. Chain runs not green, their DTP runs in error and their correction that CET day                                             *
--*      (first OK load request into the target in RSPMREQUEST: process chain or manual)                                             *
--*  13. Requests (RSPMREQUEST) into the targets in error that day, all storages, with code texts                                    *
--************************************************************************************************************************************

--************************************************************************************************************************************
-- Step 1:                                                                                                               *
--************************************************************************************************************************************
-- 1 - DTP list 
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, 'F' AS LANGUAGE_ FROM DUMMY),
_ChainStep AS (
  SELECT DISTINCT CHAIN_ID, TYPE, VARIANTE FROM SAPHANADB.RSPCCHAIN WHERE OBJVERS = 'A'),
_SubChain AS (SELECT CHAIN_ID, VARIANTE AS SUB_CHAIN FROM _ChainStep WHERE TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, META_CHAIN AS CHAIN_ID, CAST(META_CHAIN AS NVARCHAR(1000)) AS CHAIN_PATH FROM _Parameters),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, s.SUB_CHAIN AS CHAIN_ID, w.CHAIN_PATH || ' > ' || s.SUB_CHAIN AS CHAIN_PATH
  FROM _Level0 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, s.SUB_CHAIN AS CHAIN_ID, w.CHAIN_PATH || ' > ' || s.SUB_CHAIN AS CHAIN_PATH
  FROM _Level1 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, s.SUB_CHAIN AS CHAIN_ID, w.CHAIN_PATH || ' > ' || s.SUB_CHAIN AS CHAIN_PATH
  FROM _Level2 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, s.SUB_CHAIN AS CHAIN_ID, w.CHAIN_PATH || ' > ' || s.SUB_CHAIN AS CHAIN_PATH
  FROM _Level3 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, s.SUB_CHAIN AS CHAIN_ID, w.CHAIN_PATH || ' > ' || s.SUB_CHAIN AS CHAIN_PATH
  FROM _Level4 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_ChainTree AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5)
SELECT t.CHAIN_LEVEL AS D_CHAIN_LEVEL, t.CHAIN_PATH AS D_CHAIN_PATH, t.CHAIN_ID AS D_CHAIN_ID,
  c.VARIANTE AS D_DTP, x.TXTLG AS D_DTP_TEXT,
  d.SRCTP AS D_SOURCE_TYPE, SUBSTRING_REGEXPR('^[^ ]+' IN d.SRC) AS D_SOURCE,
  CASE WHEN LOCATE(d.SRC, ' ') > 0 THEN SUBSTRING_REGEXPR('[^ ]+$' IN d.SRC) ELSE '' END AS D_SYS_SOURCE,  -- source system (data sources only)
  d.TGTTP AS D_TARGET_TLOGO, d.TGT AS D_TARGET,
  CASE                                                                   -- as in scripts/get_target_from_process_chain_.sql
    WHEN UPPER(d.TGTTP) = 'ADSO' THEN
      CASE
        WHEN o.DIRECT_UPDATE = 'X' THEN 'Adso directupdate'
        WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'Adso datamart'
        WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'Adso staging'
        ELSE 'Adso standard'
      END
    WHEN UPPER(d.TGTTP) = 'IOBJT' THEN 'Infoobject text'
    WHEN UPPER(d.TGTTP) = 'IOBJA' THEN 'Infoobject attr'
    WHEN UPPER(d.TGTTP) = 'IOBJH' THEN 'Infoobject hierarchy'               -- not in get_target_from_process_chain_.sql
    WHEN UPPER(d.TGTTP) = 'DTASRC' THEN 'Datasource'
  END AS D_TARGET_TYPE
FROM _ChainTree t
INNER JOIN _ChainStep c ON c.CHAIN_ID = t.CHAIN_ID AND c.TYPE = 'DTP_LOAD'
LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = c.VARIANTE AND d.OBJVERS = 'A'
LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = d.TGT AND o.OBJVERS = 'A'
LEFT JOIN SAPHANADB.RSBKDTPT x ON x.DTP = c.VARIANTE AND x.OBJVERS = 'A'
  AND x.LANGU = (SELECT LANGUAGE_ FROM _Parameters)
ORDER BY t.CHAIN_PATH, c.VARIANTE;

-- 2. Depth check: sub-chains still below level 5 (must return no row, otherwise add _Level6)                                        
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN FROM DUMMY),
_SubChain AS (
  SELECT DISTINCT CHAIN_ID, VARIANTE AS SUB_CHAIN FROM SAPHANADB.RSPCCHAIN WHERE OBJVERS = 'A' AND TYPE = 'CHAIN'),
_Level1 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Parameters p INNER JOIN _SubChain s ON s.CHAIN_ID = p.META_CHAIN),
_Level2 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level1 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level3 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level2 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level4 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level3 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level5 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level4 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID)
SELECT DISTINCT w.CHAIN_ID AS D_LEVEL5_CHAIN, s.SUB_CHAIN AS D_LEVEL6_CHAIN
FROM _Level5 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID;

-- 3. Process types found in the tree (number of processes per type)
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN FROM DUMMY),
_ChainStep AS (
  SELECT DISTINCT CHAIN_ID, TYPE, VARIANTE FROM SAPHANADB.RSPCCHAIN WHERE OBJVERS = 'A'),
_SubChain AS (SELECT CHAIN_ID, VARIANTE AS SUB_CHAIN FROM _ChainStep WHERE TYPE = 'CHAIN'),
_Level0 AS (SELECT META_CHAIN AS CHAIN_ID FROM _Parameters),
_Level1 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level0 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level2 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level1 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level3 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level2 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level4 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level3 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_Level5 AS (SELECT s.SUB_CHAIN AS CHAIN_ID FROM _Level4 w INNER JOIN _SubChain s ON s.CHAIN_ID = w.CHAIN_ID),
_ChainTree AS (
  SELECT CHAIN_ID FROM _Level0 UNION SELECT CHAIN_ID FROM _Level1 UNION SELECT CHAIN_ID FROM _Level2
  UNION SELECT CHAIN_ID FROM _Level3 UNION SELECT CHAIN_ID FROM _Level4 UNION SELECT CHAIN_ID FROM _Level5)
SELECT c.TYPE AS D_PROCESS_TYPE, COUNT(DISTINCT c.VARIANTE) AS M_VARIANTS, COUNT(DISTINCT c.CHAIN_ID) AS M_CHAINS
FROM _ChainTree t
INNER JOIN _ChainStep c ON c.CHAIN_ID = t.CHAIN_ID
GROUP BY c.TYPE
ORDER BY c.TYPE;

--************************************************************************************************************************************
-- Step 2 : DTP run times for one meta chain run date                                                                                *
--************************************************************************************************************************************

-- 4. DTP run times for RUN_DATE, in the order of the process chain
--    Order: depth first. Inside a chain run, processes by start time; the processes of a
--    sub-chain run come right after its CHAIN row. D_PREVIOUS_* = the process whose end
--    event started this one (EVENTP_END of the previous = EVENTP_START, same LOG_ID).
--    _ShownProcessType: process types listed (add rows to see AND, ADSOACT, DROPCUBE...).
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE, 'F' AS LANGUAGE_ FROM DUMMY),
_ShownProcessType AS (SELECT 'CHAIN' AS TYPE FROM DUMMY UNION ALL SELECT 'DTP_LOAD' FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID,
    LPAD(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 22, '0') || '|' || p.VARIANTE AS FLOW_STEP
  FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, LOG_ID AS META_LOG_ID, CHAIN_ID, LOG_ID, CAST(CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH,
  CAST('' AS NVARCHAR(1000)) AS FLOW_KEY FROM _MetaRun),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, w.META_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
  w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, w.META_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
  w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, w.META_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
  w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, w.META_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
  w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, w.META_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
  w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_ProcessRun AS (
  SELECT t.META_LOG_ID, t.CHAIN_LEVEL, t.CHAIN_PATH, t.CHAIN_ID, t.LOG_ID, p.TYPE, p.VARIANTE, p.INSTANCE, p.STATE,
    p.EVENTP_START, p.EVENTP_END,
    t.FLOW_KEY || '|' || LPAD(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 22, '0') || '|' || p.VARIANTE AS FLOW_KEY,
    CASE WHEN p.STARTTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS START_UTC,
    CASE WHEN p.ENDTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID),
_EndEvent AS (SELECT DISTINCT LOG_ID, EVENTP_END, TYPE, VARIANTE FROM _ProcessRun WHERE EVENTP_END != '')
SELECT r.META_LOG_ID AS D_META_LOG_ID, r.CHAIN_LEVEL AS D_CHAIN_LEVEL, r.CHAIN_PATH AS D_CHAIN_PATH, r.CHAIN_ID AS D_CHAIN_ID,
  r.TYPE AS D_PROCESS_TYPE, r.VARIANTE AS D_PROCESS, x.TXTLG AS D_DTP_TEXT,
  d.SRCTP AS D_SOURCE_TYPE, SUBSTRING_REGEXPR('^[^ ]+' IN d.SRC) AS D_SOURCE,
  CASE WHEN LOCATE(d.SRC, ' ') > 0 THEN SUBSTRING_REGEXPR('[^ ]+$' IN d.SRC) ELSE '' END AS D_SYS_SOURCE,  -- source system (data sources only)
  d.TGTTP AS D_TARGET_TLOGO, d.TGT AS D_TARGET,
  CASE                                                                   -- as in scripts/get_target_from_process_chain_.sql
    WHEN UPPER(d.TGTTP) = 'ADSO' THEN
      CASE
        WHEN o.DIRECT_UPDATE = 'X' THEN 'Adso directupdate'
        WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'Adso datamart'
        WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'Adso staging'
        ELSE 'Adso standard'
      END
    WHEN UPPER(d.TGTTP) = 'IOBJT' THEN 'Infoobject text'
    WHEN UPPER(d.TGTTP) = 'IOBJA' THEN 'Infoobject attr'
    WHEN UPPER(d.TGTTP) = 'IOBJH' THEN 'Infoobject hierarchy'               -- not in get_target_from_process_chain_.sql
    WHEN UPPER(d.TGTTP) = 'DTASRC' THEN 'Datasource'
  END AS D_TARGET_TYPE,
  e.TYPE AS D_PREVIOUS_TYPE, e.VARIANTE AS D_PREVIOUS_PROCESS,
  r.INSTANCE AS D_INSTANCE, r.STATE AS D_STATE, UTCTOLOCAL(r.START_UTC, 'CET', 'platform') AS D_START_CET, UTCTOLOCAL(r.END_UTC, 'CET', 'platform') AS D_END_CET,
  ROUND(NANO100_BETWEEN(r.START_UTC, r.END_UTC) / 10000000.0, 1) AS M_RUN_TIME_SEC,
  ROUND(NANO100_BETWEEN(r.START_UTC, r.END_UTC) / 600000000.0, 2) AS M_RUN_TIME_MIN
FROM _ProcessRun r
INNER JOIN _ShownProcessType s ON s.TYPE = r.TYPE
LEFT JOIN _EndEvent e ON e.LOG_ID = r.LOG_ID AND e.EVENTP_END = r.EVENTP_START AND r.EVENTP_START != ''
LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = r.VARIANTE AND d.OBJVERS = 'A' AND r.TYPE = 'DTP_LOAD'
LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = d.TGT AND o.OBJVERS = 'A'
LEFT JOIN SAPHANADB.RSBKDTPT x ON x.DTP = r.VARIANTE AND x.OBJVERS = 'A' AND r.TYPE = 'DTP_LOAD'
  AND x.LANGU = (SELECT LANGUAGE_ FROM _Parameters)
ORDER BY r.META_LOG_ID, r.FLOW_KEY;

-- 5. Check of the sub-chain run link, per level: M_LINKED must equal M_CHAIN_PROCESSES
--    (M_LINKED = 0 everywhere means INSTANCE is not the sub-chain LOG_ID)
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE FROM DUMMY),
_MetaRun AS (
  SELECT 
		w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, LOG_ID FROM _MetaRun),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, s.LOG_ID FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, s.LOG_ID FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, s.LOG_ID FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, s.LOG_ID FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, s.LOG_ID FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5)
SELECT t.CHAIN_LEVEL AS D_CHAIN_LEVEL, COUNT(DISTINCT t.LOG_ID) AS M_CHAIN_RUNS,
  COUNT(p.LOG_ID) AS M_CHAIN_PROCESSES, COUNT(c.LOG_ID) AS M_LINKED
FROM _ChainRun t
LEFT JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'CHAIN'
LEFT JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
GROUP BY t.CHAIN_LEVEL
ORDER BY t.CHAIN_LEVEL;

-- 6. Summary of the run: DTP count, sum of DTP run times, meta chain start -> end (all process types)
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT LOG_ID AS META_LOG_ID, LOG_ID FROM _MetaRun),
_Level1 AS (SELECT w.META_LOG_ID, s.LOG_ID FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT w.META_LOG_ID, s.LOG_ID FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT w.META_LOG_ID, s.LOG_ID FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT w.META_LOG_ID, s.LOG_ID FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT w.META_LOG_ID, s.LOG_ID FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_ProcessRun AS (
  SELECT t.META_LOG_ID, p.TYPE, p.VARIANTE, p.STATE,
    CASE WHEN p.STARTTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS START_UTC,
    CASE WHEN p.ENDTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID)
SELECT META_LOG_ID AS D_META_LOG_ID,
  UTCTOLOCAL(MIN(START_UTC), 'CET', 'platform') AS D_META_START_CET, UTCTOLOCAL(MAX(END_UTC), 'CET', 'platform') AS D_META_END_CET,
  ROUND(NANO100_BETWEEN(MIN(START_UTC), MAX(END_UTC)) / 600000000.0, 1) AS M_META_RUN_TIME_MIN,
  SUM(CASE WHEN TYPE = 'DTP_LOAD' THEN 1 ELSE 0 END) AS M_DTP_RUNS,
  COUNT(DISTINCT CASE WHEN TYPE = 'DTP_LOAD' THEN VARIANTE END) AS M_DTPS,
  SUM(CASE WHEN TYPE = 'DTP_LOAD' AND STATE != 'G' THEN 1 ELSE 0 END) AS M_DTP_RUNS_NOT_GREEN,
  ROUND(SUM(CASE WHEN TYPE = 'DTP_LOAD' THEN NANO100_BETWEEN(START_UTC, END_UTC) END) / 600000000.0, 1) AS M_DTP_RUN_TIME_SUM_MIN
FROM _ProcessRun
GROUP BY META_LOG_ID;

--************************************************************************************************************************************
-- Step 3 : composite providers (HCPR) fed by the meta chain, and their part providers                                               *
--************************************************************************************************************************************

-- 7. HCPR fed by the meta chain run of RUN_DATE, with their objects loaded by that run.
--    Objects of an HCPR (D_VIA):
--      ''                 part provider: RVIOBJXREFHCPR ASSSOCIATIONTYPE = '005' (Receives data from).
--                         002 (Requires) = every object the HCPR uses (all its InfoObjects...).
--                         A part provider that is itself an HCPR is not expanded (user, to be confirmed).
--      'FBPA V_MATERIAL' source of the open ODS view V_MATERIAL (CVC_MATERIAL), when the HCPR uses it
--    Only objects loaded by the meta chain run are listed (other loads = test processes).
--    Test HCPR excluded: INFOAREA != 'ZZ_TEST'.
--    D_LAST_LOAD_END_* = end of the last GREEN DTP run (empty = no green run: the object is not loaded).
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT LOG_ID FROM _MetaRun),
_Level1 AS (SELECT s.LOG_ID FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT s.LOG_ID FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT s.LOG_ID FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT s.LOG_ID FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT s.LOG_ID FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_LoadedTarget AS (
  SELECT CASE WHEN d.TGTTP LIKE 'IOBJ%' THEN 'IOBJ' ELSE d.TGTTP END AS TLOGO, d.TGT AS TARGET,
    COUNT(*) AS DTP_RUNS, SUM(CASE WHEN p.STATE != 'G' THEN 1 ELSE 0 END) AS DTP_RUNS_NOT_GREEN,
    MAX(CASE WHEN p.STATE = 'G' AND p.ENDTIMESTAMP > 0                   -- last GREEN run only (a red run loads nothing)
      THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END) AS LAST_END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'DTP_LOAD'
  INNER JOIN SAPHANADB.RSBKDTP d ON d.DTP = p.VARIANTE AND d.OBJVERS = 'A'
  GROUP BY CASE WHEN d.TGTTP LIKE 'IOBJ%' THEN 'IOBJ' ELSE d.TGTTP END, d.TGT),
_MaterialIcSource AS (   -- entities read by CVC_MATERIAL (TableStructure/HANA/MasterData/CVC_MATERIAL.xml), source of V_MATERIAL
  SELECT '0MATERIAL' AS OBJECT_NAME FROM DUMMY UNION ALL SELECT '0MATL_TYPE' FROM DUMMY UNION ALL SELECT '0PLANT' FROM DUMMY
  UNION ALL SELECT 'PROJ_RD' FROM DUMMY UNION ALL SELECT '0EANUPC' FROM DUMMY),     -- bw2hana.0::EANUPC = 0EANUPC
_MaterialIcObject AS (
  SELECT CASE WHEN o.ADSONM IS NOT NULL THEN 'ADSO' ELSE 'IOBJ' END AS TLOGO, m.OBJECT_NAME
  FROM _MaterialIcSource m
  LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = m.OBJECT_NAME AND o.OBJVERS = 'A'),
_HcprXref AS (
  SELECT DISTINCT OBJECTNAME AS HCPR, INFOAREA, DEPENDENTTLOGO AS PART_TLOGO, DEPENDENTOBJECT AS PART_PROVIDER, ASSSOCIATIONTYPE
  FROM SAPHANADB.RVIOBJXREFHCPR WHERE TLOGO = 'HCPR' AND VERSION = 'A'),
_HcprPart AS (SELECT DISTINCT HCPR, INFOAREA, PART_TLOGO, PART_PROVIDER FROM _HcprXref WHERE ASSSOCIATIONTYPE = '005'),
_HcprObject AS (
  SELECT HCPR, INFOAREA, '' AS VIA, PART_TLOGO AS TLOGO, PART_PROVIDER AS OBJECT_NAME FROM _HcprPart
  UNION ALL
  SELECT u.HCPR, u.INFOAREA, 'FBPA V_MATERIAL', m.TLOGO, m.OBJECT_NAME
  FROM (SELECT DISTINCT HCPR, INFOAREA FROM _HcprXref WHERE PART_TLOGO = 'FBPA' AND PART_PROVIDER = 'V_MATERIAL') u
  CROSS JOIN _MaterialIcObject m),
_outTab AS (
	SELECT h.HCPR AS D_HCPR, h.INFOAREA AS D_HCPR_INFOAREA, h.VIA AS D_VIA, h.TLOGO AS D_OBJECT_TLOGO, h.OBJECT_NAME AS D_OBJECT,
	  CASE
	    WHEN h.TLOGO = 'ADSO' THEN
	      CASE
	        WHEN o.DIRECT_UPDATE = 'X' THEN 'Adso directupdate'
	        WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'Adso datamart'
	        WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'Adso staging'
	        ELSE 'Adso standard'
	      END
	  END AS D_ADSO_TYPE,
	  g.DTP_RUNS AS M_DTP_RUNS, g.DTP_RUNS_NOT_GREEN AS M_DTP_RUNS_NOT_GREEN, TO_DATE(UTCTOLOCAL(g.LAST_END_UTC, 'CET', 'platform')) AS D_LAST_LOAD_END_DATE,
  TO_TIME(UTCTOLOCAL(g.LAST_END_UTC, 'CET', 'platform')) AS D_LAST_LOAD_END_TIME
	FROM _HcprObject h
	INNER JOIN _LoadedTarget g ON g.TLOGO = h.TLOGO AND g.TARGET = h.OBJECT_NAME
	LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = h.OBJECT_NAME AND o.OBJVERS = 'A' AND h.TLOGO = 'ADSO'
	WHERE h.INFOAREA != 'ZZ_TEST')
SELECT * FROM _outTab WHERE D_HCPR IN (   -- important composite providers (user)
	'/IMO/V_PUR01', '/IMO/V_SD50', '/SFA/V_WFM01', '/IMO/V_FIAR03', '/IMO/V_FICA09', '/IMO/V_PUR01'
  )
ORDER BY D_HCPR, D_VIA, D_OBJECT_TLOGO, D_OBJECT;

-- 8. Content of RVIOBJXREFHCPR (VERSION = 'A'): part provider types and association types
--    (shows whether an HCPR can contain another HCPR, and which association types exist)
SELECT 
	TLOGO AS D_TLOGO, DEPENDENTTLOGO AS D_PART_TLOGO, ASSSOCIATIONTYPE AS D_ASSOCIATION_TYPE,
  COUNT(DISTINCT OBJECTNAME) AS M_HCPR, COUNT(*) AS M_ROWS
FROM SAPHANADB.RVIOBJXREFHCPR
WHERE VERSION = 'A'
GROUP BY TLOGO, DEPENDENTTLOGO, ASSSOCIATIONTYPE
ORDER BY TLOGO, DEPENDENTTLOGO, ASSSOCIATIONTYPE;

-- 9. Objects used in V_MATERIAL (entities of CVC_MATERIAL) and their load by the meta chain run of RUN_DATE
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT LOG_ID FROM _MetaRun),
_Level1 AS (SELECT s.LOG_ID FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT s.LOG_ID FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT s.LOG_ID FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT s.LOG_ID FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT s.LOG_ID FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_LoadedTarget AS (
  SELECT CASE WHEN d.TGTTP LIKE 'IOBJ%' THEN 'IOBJ' ELSE d.TGTTP END AS TLOGO, d.TGT AS TARGET,
    COUNT(*) AS DTP_RUNS, SUM(CASE WHEN p.STATE != 'G' THEN 1 ELSE 0 END) AS DTP_RUNS_NOT_GREEN,
    MAX(CASE WHEN p.STATE = 'G' AND p.ENDTIMESTAMP > 0                   -- last GREEN run only (a red run loads nothing)
      THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END) AS LAST_END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'DTP_LOAD'
  INNER JOIN SAPHANADB.RSBKDTP d ON d.DTP = p.VARIANTE AND d.OBJVERS = 'A'
  GROUP BY CASE WHEN d.TGTTP LIKE 'IOBJ%' THEN 'IOBJ' ELSE d.TGTTP END, d.TGT),
_MaterialIcSource AS (   -- entities read by CVC_MATERIAL (TableStructure/HANA/MasterData/CVC_MATERIAL.xml), source of V_MATERIAL
  SELECT '0MATERIAL' AS OBJECT_NAME FROM DUMMY UNION ALL SELECT '0MATL_TYPE' FROM DUMMY UNION ALL SELECT '0PLANT' FROM DUMMY
  UNION ALL SELECT 'PROJ_RD' FROM DUMMY UNION ALL SELECT '0EANUPC' FROM DUMMY),     -- bw2hana.0::EANUPC = 0EANUPC
_MaterialIcObject AS (
  SELECT CASE WHEN o.ADSONM IS NOT NULL THEN 'ADSO' ELSE 'IOBJ' END AS TLOGO, m.OBJECT_NAME
  FROM _MaterialIcSource m
  LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = m.OBJECT_NAME AND o.OBJVERS = 'A')
SELECT h.TLOGO AS D_OBJECT_TLOGO, h.OBJECT_NAME AS D_OBJECT,
  CASE
    WHEN h.TLOGO = 'ADSO' THEN
      CASE
        WHEN o.DIRECT_UPDATE = 'X' THEN 'Adso directupdate'
        WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'Adso datamart'
        WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'Adso staging'
        ELSE 'Adso standard'
      END
  END AS D_ADSO_TYPE,
  CASE WHEN g.TARGET IS NOT NULL THEN 'X' ELSE '' END AS D_LOADED_BY_META_CHAIN,
  COALESCE(g.DTP_RUNS, 0) AS M_DTP_RUNS, COALESCE(g.DTP_RUNS_NOT_GREEN, 0) AS M_DTP_RUNS_NOT_GREEN, TO_DATE(UTCTOLOCAL(g.LAST_END_UTC, 'CET', 'platform')) AS D_LAST_LOAD_END_DATE,
  TO_TIME(UTCTOLOCAL(g.LAST_END_UTC, 'CET', 'platform')) AS D_LAST_LOAD_END_TIME
FROM _MaterialIcObject h
LEFT JOIN _LoadedTarget g ON g.TLOGO = h.TLOGO AND g.TARGET = h.OBJECT_NAME
LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = h.OBJECT_NAME AND o.OBJVERS = 'A' AND h.TLOGO = 'ADSO'
ORDER BY h.TLOGO, h.OBJECT_NAME;

-- 10. HCPR using the open ODS view V_MATERIAL (checks its name in RVIOBJXREFHCPR and the association types)
SELECT OBJECTNAME AS D_HCPR, INFOAREA AS D_HCPR_INFOAREA, ASSSOCIATIONTYPE AS D_ASSOCIATION_TYPE
FROM SAPHANADB.RVIOBJXREFHCPR
WHERE TLOGO = 'HCPR' AND VERSION = 'A' AND DEPENDENTTLOGO = 'FBPA' AND DEPENDENTOBJECT = 'V_MATERIAL'
ORDER BY OBJECTNAME, ASSSOCIATIONTYPE;

--************************************************************************************************************************************
-- Step 4 : DTP loads in error in the meta chain run of RUN_DATE                                                                     *
--************************************************************************************************************************************

-- 11. DTP runs not green (RSPCPROCESSLOG.STATE != 'G'), in start order.
--     D_CHAIN_RUN_STATUS = RSPCLOGCHAIN.ANALYZED_STATUS of the chain run that holds the DTP.
--     D_REPAIRED = 'X' when the same DTP ran green later in the same chain run (D_GREEN_END_*).
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE, 'F' AS LANGUAGE_ FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, CHAIN_ID, LOG_ID, CAST(CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH FROM _MetaRun),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_DtpRun AS (
  SELECT t.CHAIN_LEVEL, t.CHAIN_PATH, t.CHAIN_ID, t.LOG_ID, p.VARIANTE AS DTP, p.INSTANCE, p.STATE,
    CASE WHEN p.STARTTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS START_UTC,
    CASE WHEN p.ENDTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'DTP_LOAD'),
_LaterGreen AS (
  SELECT f.LOG_ID, f.DTP, f.START_UTC, MIN(g.END_UTC) AS GREEN_END_UTC
  FROM _DtpRun f
  INNER JOIN _DtpRun g ON g.LOG_ID = f.LOG_ID AND g.DTP = f.DTP AND g.STATE = 'G' AND g.START_UTC > f.START_UTC
  WHERE f.STATE != 'G'
  GROUP BY f.LOG_ID, f.DTP, f.START_UTC)
SELECT r.CHAIN_LEVEL AS D_CHAIN_LEVEL, r.CHAIN_PATH AS D_CHAIN_PATH, r.CHAIN_ID AS D_CHAIN_ID, c.ANALYZED_STATUS AS D_CHAIN_RUN_STATUS,
  r.DTP AS D_DTP, x.TXTLG AS D_DTP_TEXT, SUBSTRING_REGEXPR('^[^ ]+' IN d.SRC) AS D_SOURCE,
  d.TGTTP AS D_TARGET_TLOGO, d.TGT AS D_TARGET,
  CASE                                                                   -- as in scripts/get_target_from_process_chain_.sql
    WHEN UPPER(d.TGTTP) = 'ADSO' THEN
      CASE
        WHEN o.DIRECT_UPDATE = 'X' THEN 'Adso directupdate'
        WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'Adso datamart'
        WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'Adso staging'
        ELSE 'Adso standard'
      END
    WHEN UPPER(d.TGTTP) = 'IOBJT' THEN 'Infoobject text'
    WHEN UPPER(d.TGTTP) = 'IOBJA' THEN 'Infoobject attr'
    WHEN UPPER(d.TGTTP) = 'IOBJH' THEN 'Infoobject hierarchy'
    WHEN UPPER(d.TGTTP) = 'DTASRC' THEN 'Datasource'
  END AS D_TARGET_TYPE,
  r.INSTANCE AS D_INSTANCE, r.STATE AS D_STATE,
  TO_DATE(UTCTOLOCAL(r.START_UTC, 'CET', 'platform')) AS D_START_DATE, TO_TIME(UTCTOLOCAL(r.START_UTC, 'CET', 'platform')) AS D_START_TIME,
  TO_TIME(UTCTOLOCAL(r.END_UTC, 'CET', 'platform')) AS D_END_TIME,
  ROUND(NANO100_BETWEEN(r.START_UTC, r.END_UTC) / 10000000.0, 1) AS M_RUN_TIME_SEC,
  CASE WHEN w.GREEN_END_UTC IS NOT NULL THEN 'X' ELSE '' END AS D_REPAIRED,
  TO_DATE(UTCTOLOCAL(w.GREEN_END_UTC, 'CET', 'platform')) AS D_GREEN_END_DATE, TO_TIME(UTCTOLOCAL(w.GREEN_END_UTC, 'CET', 'platform')) AS D_GREEN_END_TIME
FROM _DtpRun r
LEFT JOIN _LaterGreen w ON w.LOG_ID = r.LOG_ID AND w.DTP = r.DTP AND w.START_UTC = r.START_UTC
LEFT JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = r.LOG_ID AND c.CHAIN_ID = r.CHAIN_ID
LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = r.DTP AND d.OBJVERS = 'A'
LEFT JOIN SAPHANADB.RSOADSO o ON o.ADSONM = d.TGT AND o.OBJVERS = 'A'
LEFT JOIN SAPHANADB.RSBKDTPT x ON x.DTP = r.DTP AND x.OBJVERS = 'A'
  AND x.LANGU = (SELECT LANGUAGE_ FROM _Parameters)
WHERE r.STATE != 'G'
ORDER BY r.START_UTC, r.DTP;

-- 12. Chain runs not green (RSPCLOGCHAIN.ANALYZED_STATUS != 'G'), their DTP runs in error, and the
--     correction on RUN_DATE (CET day): first load request (STORAGE AQ%, inbound table) into the same
--     target, started after the failed request, with status OK (GG in REQUEST_STATUS,
--     REQUEST_STATUS_BEFORE_DELETION or LAST_REQUEST_STATUS). From a process chain or manual.
--     D_CORRECTION_CHAIN empty = manual DTP run (no RSPCPROCESSLOG row with INSTANCE = 'DTPR__' || REQUEST_TSN).
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE, 'F' AS LANGUAGE_ FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, CHAIN_ID, LOG_ID, CAST(CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH FROM _MetaRun),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_DtpRun AS (
  SELECT t.CHAIN_LEVEL, t.CHAIN_PATH, t.CHAIN_ID, t.LOG_ID, p.VARIANTE AS DTP, p.INSTANCE, p.STATE,
    CASE WHEN p.STARTTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS START_UTC,
    CASE WHEN p.ENDTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'DTP_LOAD'),
_FailedDtp AS (   -- DTP runs in error (S = skipped, INSTANCE '%%SKIPPED%%': not an error)
  SELECT r.CHAIN_LEVEL, r.CHAIN_PATH, r.CHAIN_ID, r.LOG_ID, r.DTP, r.STATE, r.INSTANCE, d.TGTTP AS TARGET_TLOGO, d.TGT AS TARGET, r.START_UTC, r.END_UTC
  FROM _DtpRun r
  LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = r.DTP AND d.OBJVERS = 'A'
  WHERE r.STATE NOT IN ('G', 'S')),
_Request AS (     -- requests into the targets in error; REQUEST_TSN / CREATION_END_TIME / LAST_TIME_STAMP start with a UTC timestamp
  SELECT q.DATATARGET, q.REQUEST_TSN, q.STORAGE, q.LAST_OPERATION_TYPE, q.REQUEST_STATUS, q.REQUEST_STATUS_BEFORE_DELETION,
    q.LAST_REQUEST_STATUS, q.UNAME, q.RECORDS,
    TO_SECONDDATE(LEFT(q.REQUEST_TSN, 14), 'YYYYMMDDHH24MISS') AS START_UTC,
    CASE WHEN LEFT(q.CREATION_END_TIME, 14) != '00000000000000' THEN TO_SECONDDATE(LEFT(q.CREATION_END_TIME, 14), 'YYYYMMDDHH24MISS') END AS END_UTC,
    CASE WHEN LEFT(q.LAST_TIME_STAMP, 14) != '00000000000000' THEN TO_SECONDDATE(LEFT(q.LAST_TIME_STAMP, 14), 'YYYYMMDDHH24MISS') END AS LAST_CHANGE_UTC,
    CASE WHEN 'GG' IN (q.REQUEST_STATUS, q.REQUEST_STATUS_BEFORE_DELETION, q.LAST_REQUEST_STATUS) THEN 'X' ELSE '' END AS LOAD_OK,
    c.CHAIN_ID AS PROCESS_CHAIN
  FROM SAPHANADB.RSPMREQUEST q
  INNER JOIN (SELECT DISTINCT TARGET FROM _FailedDtp) f ON f.TARGET = q.DATATARGET
  LEFT JOIN SAPHANADB.RSPCPROCESSLOG z ON z.TYPE = 'DTP_LOAD' AND z.INSTANCE = 'DTPR__' || q.REQUEST_TSN
  LEFT JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = z.LOG_ID),
_Correction AS (
  SELECT f.LOG_ID AS ERROR_LOG_ID, f.DTP AS ERROR_DTP, f.START_UTC AS ERROR_START_UTC, q.*,
    ROW_NUMBER() OVER (PARTITION BY f.LOG_ID, f.DTP, f.START_UTC ORDER BY q.REQUEST_TSN) AS RANK_
  FROM _FailedDtp f
  INNER JOIN _Request q ON q.DATATARGET = f.TARGET AND q.STORAGE LIKE 'AQ%' AND q.LOAD_OK = 'X'
    AND q.START_UTC > f.START_UTC AND 'DTPR__' || q.REQUEST_TSN != f.INSTANCE
  INNER JOIN _Parameters p ON TO_VARCHAR(UTCTOLOCAL(q.START_UTC, 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE)
SELECT t.CHAIN_LEVEL AS D_CHAIN_LEVEL, t.CHAIN_PATH AS D_CHAIN_PATH, t.CHAIN_ID AS D_CHAIN_ID, t.LOG_ID AS D_LOG_ID,
  c.ANALYZED_STATUS AS D_CHAIN_RUN_STATUS,
  f.DTP AS D_DTP, f.STATE AS D_STATE, f.TARGET_TLOGO AS D_TARGET_TLOGO, f.TARGET AS D_TARGET,
  TO_TIME(UTCTOLOCAL(f.END_UTC, 'CET', 'platform')) AS D_ERROR_TIME,
  CASE WHEN k.REQUEST_TSN IS NOT NULL THEN 'X' ELSE '' END AS D_CORRECTED,
  k.REQUEST_TSN AS D_CORRECTION_REQUEST, k.UNAME AS D_CORRECTION_USER, k.PROCESS_CHAIN AS D_CORRECTION_CHAIN,
  k.LAST_OPERATION_TYPE AS D_CORRECTION_OPERATION, k.REQUEST_STATUS AS D_CORRECTION_STATUS, k.RECORDS AS M_CORRECTION_RECORDS,
  TO_DATE(UTCTOLOCAL(k.START_UTC, 'CET', 'platform')) AS D_CORRECTION_DATE,
  TO_TIME(UTCTOLOCAL(k.START_UTC, 'CET', 'platform')) AS D_CORRECTION_START_TIME,
  TO_TIME(UTCTOLOCAL(k.END_UTC, 'CET', 'platform')) AS D_CORRECTION_END_TIME
FROM _ChainRun t
INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = t.LOG_ID AND c.CHAIN_ID = t.CHAIN_ID
LEFT JOIN _FailedDtp f ON f.LOG_ID = t.LOG_ID
LEFT JOIN _Correction k ON k.ERROR_LOG_ID = f.LOG_ID AND k.ERROR_DTP = f.DTP AND k.ERROR_START_UTC = f.START_UTC AND k.RANK_ = 1
WHERE c.ANALYZED_STATUS != 'G'
ORDER BY t.CHAIN_PATH, f.START_UTC;

-- 13. Requests (RSPMREQUEST) into the targets in error, from the error to the end of RUN_DATE (CET), all storages.
--     Codes (user): STORAGE AQ inbound, AT active, CL change log (…AT / …TE / …HI: master data attributes / texts / hierarchies);
--     LAST_OPERATION_TYPE C create (request run), U update (loaded into the inbound table, not activated),
--     M move (activated), D delete, R retrieve; REQUEST_STATUS GG overall and technically OK, M moved, D deleted…
--     D_LOAD_OK = 'X': GG in REQUEST_STATUS, REQUEST_STATUS_BEFORE_DELETION or LAST_REQUEST_STATUS.
--     D_PROCESS_CHAIN empty = manual DTP run.
WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS META_CHAIN, '20261211' AS RUN_DATE, 'F' AS LANGUAGE_ FROM DUMMY),
_MetaRun AS (
  SELECT w.CHAIN_ID, w.LOG_ID FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.META_CHAIN
    AND w.DATUM IN (p.RUN_DATE, TO_VARCHAR(ADD_DAYS(TO_DATE(p.RUN_DATE, 'YYYYMMDD'), -1), 'YYYYMMDD'))      -- DATUM is a UTC date
    AND TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE),
_SubChainRun AS (
  SELECT p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (SELECT 0 AS CHAIN_LEVEL, CHAIN_ID, LOG_ID, CAST(CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH FROM _MetaRun),
_Level1 AS (SELECT 1 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (SELECT 2 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (SELECT 3 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (SELECT 4 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (SELECT 5 AS CHAIN_LEVEL, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH
  FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_DtpRun AS (
  SELECT t.CHAIN_LEVEL, t.CHAIN_PATH, t.CHAIN_ID, t.LOG_ID, p.VARIANTE AS DTP, p.INSTANCE, p.STATE,
    CASE WHEN p.STARTTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS START_UTC,
    CASE WHEN p.ENDTIMESTAMP > 0 THEN TO_TIMESTAMP(TO_VARCHAR(TO_DECIMAL(p.ENDTIMESTAMP, 21, 7)), 'YYYYMMDDHH24MISS.FF7') END AS END_UTC
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID AND p.TYPE = 'DTP_LOAD'),
_FailedDtp AS (   -- DTP runs in error (S = skipped, INSTANCE '%%SKIPPED%%': not an error)
  SELECT r.CHAIN_LEVEL, r.CHAIN_PATH, r.CHAIN_ID, r.LOG_ID, r.DTP, r.STATE, r.INSTANCE, d.TGTTP AS TARGET_TLOGO, d.TGT AS TARGET, r.START_UTC, r.END_UTC
  FROM _DtpRun r
  LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = r.DTP AND d.OBJVERS = 'A'
  WHERE r.STATE NOT IN ('G', 'S')),
_Request AS (     -- requests into the targets in error; REQUEST_TSN / CREATION_END_TIME / LAST_TIME_STAMP start with a UTC timestamp
  SELECT q.DATATARGET, q.REQUEST_TSN, q.STORAGE, q.LAST_OPERATION_TYPE, q.REQUEST_STATUS, q.REQUEST_STATUS_BEFORE_DELETION,
    q.LAST_REQUEST_STATUS, q.UNAME, q.RECORDS,
    TO_SECONDDATE(LEFT(q.REQUEST_TSN, 14), 'YYYYMMDDHH24MISS') AS START_UTC,
    CASE WHEN LEFT(q.CREATION_END_TIME, 14) != '00000000000000' THEN TO_SECONDDATE(LEFT(q.CREATION_END_TIME, 14), 'YYYYMMDDHH24MISS') END AS END_UTC,
    CASE WHEN LEFT(q.LAST_TIME_STAMP, 14) != '00000000000000' THEN TO_SECONDDATE(LEFT(q.LAST_TIME_STAMP, 14), 'YYYYMMDDHH24MISS') END AS LAST_CHANGE_UTC,
    CASE WHEN 'GG' IN (q.REQUEST_STATUS, q.REQUEST_STATUS_BEFORE_DELETION, q.LAST_REQUEST_STATUS) THEN 'X' ELSE '' END AS LOAD_OK,
    c.CHAIN_ID AS PROCESS_CHAIN
  FROM SAPHANADB.RSPMREQUEST q
  INNER JOIN (SELECT DISTINCT TARGET FROM _FailedDtp) f ON f.TARGET = q.DATATARGET
  LEFT JOIN SAPHANADB.RSPCPROCESSLOG z ON z.TYPE = 'DTP_LOAD' AND z.INSTANCE = 'DTPR__' || q.REQUEST_TSN
  LEFT JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = z.LOG_ID)
SELECT f.TARGET AS D_TARGET, TO_TIME(UTCTOLOCAL(f.END_UTC, 'CET', 'platform')) AS D_ERROR_TIME,
  q.REQUEST_TSN AS D_REQUEST_TSN, q.STORAGE AS D_STORAGE,
  CASE q.STORAGE WHEN 'AQ' THEN 'Inbound Table' WHEN 'AX' THEN 'Inbound Table (Cold)' WHEN 'CL' THEN 'Change Log Table'
    WHEN 'AT' THEN 'Active Data Table' WHEN 'RP' THEN 'Reference Point Table' WHEN 'VT' THEN 'Validity Table' WHEN 'AR' THEN 'Archive'
    WHEN 'AQAT' THEN 'Inbound Table MD Attributes' WHEN 'ATAT' THEN 'Active Data Table MD Attributes' WHEN 'CLAT' THEN 'Change Log Table MD Attributes'
    WHEN 'AQTE' THEN 'Inbound Table MD Texts' WHEN 'ATTE' THEN 'Active Data Table MD Texts' WHEN 'CLTE' THEN 'Change Log Table MD Texts'
    WHEN 'ATXA' THEN 'Active Data Table MD XXL Attributes' WHEN 'AQHI' THEN 'Inbound Table Hierarchies' WHEN 'ATHI' THEN 'Active Data Table Hierarchies'
    WHEN 'INCL' THEN 'Active Data Table SID Structure Hierarchies' END AS D_STORAGE_TEXT,
  q.LAST_OPERATION_TYPE AS D_LAST_OPERATION_TYPE,
  CASE q.LAST_OPERATION_TYPE WHEN 'C' THEN 'Create' WHEN 'R' THEN 'Retrieve' WHEN 'U' THEN 'Update' WHEN 'D' THEN 'Delete' WHEN 'M' THEN 'Move' END AS D_LAST_OPERATION_TEXT,
  q.REQUEST_STATUS AS D_REQUEST_STATUS,
  CASE q.REQUEST_STATUS WHEN '' THEN 'New' WHEN 'Y' THEN 'Active' WHEN 'YG' THEN 'Technical OK' WHEN 'GG' THEN 'Overall and technically OK'
    WHEN 'GR' THEN 'Overall OK but technically not OK' WHEN 'YR' THEN 'Technical not OK' WHEN 'RR' THEN 'Overall and technically not OK'
    WHEN 'RG' THEN 'Overall not OK but technically OK' WHEN 'X' THEN 'Deleting' WHEN 'D' THEN 'Deleted' WHEN 'M' THEN 'Moved'
    WHEN 'U' THEN 'Updating' WHEN 'N' THEN 'Moving' END AS D_REQUEST_STATUS_TEXT,
  q.REQUEST_STATUS_BEFORE_DELETION AS D_STATUS_BEFORE_DELETION, q.LAST_REQUEST_STATUS AS D_LAST_REQUEST_STATUS, q.LOAD_OK AS D_LOAD_OK,
  q.UNAME AS D_USER, q.PROCESS_CHAIN AS D_PROCESS_CHAIN,
  TO_DATE(UTCTOLOCAL(q.START_UTC, 'CET', 'platform')) AS D_REQUEST_DATE, TO_TIME(UTCTOLOCAL(q.START_UTC, 'CET', 'platform')) AS D_REQUEST_START_TIME,
  TO_TIME(UTCTOLOCAL(q.END_UTC, 'CET', 'platform')) AS D_REQUEST_END_TIME, 
  TO_DATE(UTCTOLOCAL(q.LAST_CHANGE_UTC, 'CET', 'platform')) AS D_LAST_CHANGE_DATE, TO_TIME(UTCTOLOCAL(q.LAST_CHANGE_UTC, 'CET', 'platform')) AS D_LAST_CHANGE_TIME,
  q.RECORDS AS M_RECORDS
FROM (SELECT TARGET, MIN(START_UTC) AS START_UTC, MIN(END_UTC) AS END_UTC FROM _FailedDtp GROUP BY TARGET) f
INNER JOIN _Request q ON q.DATATARGET = f.TARGET AND q.START_UTC >= ADD_SECONDS(f.START_UTC, -1)
INNER JOIN _Parameters p ON TO_VARCHAR(UTCTOLOCAL(q.START_UTC, 'CET', 'platform'), 'YYYYMMDD') = p.RUN_DATE
ORDER BY f.TARGET, q.REQUEST_TSN, q.STORAGE;
