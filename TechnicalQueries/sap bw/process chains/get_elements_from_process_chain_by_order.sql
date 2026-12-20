--************************************************************************************************************************************
--* Process chain elements in order of execution, as the process chain log tree (analysis/Screenshot 2026-12-15 102846.png)          *
--*                                                                                                                                  *
--*   One run of the chain: the chain, then its processes by start time; the processes of a sub-chain run right after                *
--*   its CHAIN row (indented one level more), at any level. Date and time not shown (to be added later).                            *
--*   RSPCLOGCHAIN: one row per chain run (CHAIN_ID, LOG_ID, DATUM / ZEIT = start, in UTC; ANALYZED_STATUS).                         *
--*   RSPCPROCESSLOG: one row per process run of a chain run (TYPE, VARIANTE, INSTANCE, STATE, STARTTIMESTAMP in UTC).               *
--*   Sub-chain run: row TYPE = 'CHAIN' of the parent run, INSTANCE = LOG_ID of the sub-chain run. HANA SQL has no                   *
--*   recursive CTE: the run tree is unfolded level by level (_Level0 = the chain ... _Level5, enough for META_CHAIN_ID).            *
--*   DTP: INSTANCE = 'DTPR__' || RSPMREQUEST.REQUEST_TSN; records from its load request (STORAGE AQ...).                            *
--*   An AND has one row per incoming branch; a process restarted in the same run has one row per attempt.                           *
--*   STATE: G green, R red, F finished (TRIGGER, AND, OR, ABAP), S skipped.                                                         *
--*                                                                                                                                  *
--* Parameters: CHAIN_ID; RUN_DATE = CET start date of the run (YYYYMMDD), '' = last run of the chain.                               *
--*   A chain run several times on RUN_DATE gives one tree per run (D_RUN_LOG_ID).                                                   *
--************************************************************************************************************************************

WITH _Parameters AS (SELECT 'META_CHAIN_ID' AS CHAIN_ID, '' AS RUN_DATE FROM DUMMY),
_ChainRunAll AS (
  SELECT
    w.CHAIN_ID, w.LOG_ID, w.ANALYZED_STATUS,
    TO_VARCHAR(UTCTOLOCAL(TO_SECONDDATE(w.DATUM || w.ZEIT, 'YYYYMMDDHH24MISS'), 'CET', 'platform'), 'YYYYMMDD') AS RUN_DATE_CET,
    ROW_NUMBER() OVER (ORDER BY w.DATUM DESC, w.ZEIT DESC) AS RANK_
  FROM SAPHANADB.RSPCLOGCHAIN w
  INNER JOIN _Parameters p ON w.CHAIN_ID = p.CHAIN_ID),
_RootRun AS (
  SELECT
    r.CHAIN_ID, r.LOG_ID, r.ANALYZED_STATUS
  FROM _ChainRunAll r
  INNER JOIN _Parameters p ON (p.RUN_DATE = '' AND r.RANK_ = 1) OR (p.RUN_DATE != '' AND r.RUN_DATE_CET = p.RUN_DATE)),
_SubChainRun AS (
  SELECT 
    p.LOG_ID AS PARENT_LOG_ID, c.CHAIN_ID, c.LOG_ID,
    LPAD(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 22, '0') || '|' || p.VARIANTE AS FLOW_STEP
  FROM SAPHANADB.RSPCPROCESSLOG p
  INNER JOIN SAPHANADB.RSPCLOGCHAIN c ON c.LOG_ID = p.INSTANCE AND c.CHAIN_ID = p.VARIANTE
  WHERE p.TYPE = 'CHAIN'),
_Level0 AS (
  SELECT
    0 AS CHAIN_LEVEL, LOG_ID AS ROOT_LOG_ID, CHAIN_ID, LOG_ID, CAST(CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH,
    CAST('' AS NVARCHAR(1000)) AS FLOW_KEY
  FROM _RootRun),
_Level1 AS (
  SELECT
    1 AS CHAIN_LEVEL, w.ROOT_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
    w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY
  FROM _Level0 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level2 AS (
  SELECT
    2 AS CHAIN_LEVEL, w.ROOT_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
    w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY
  FROM _Level1 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level3 AS (
  SELECT
    3 AS CHAIN_LEVEL, w.ROOT_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
    w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY
  FROM _Level2 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level4 AS (
  SELECT
    4 AS CHAIN_LEVEL, w.ROOT_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
    w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY
  FROM _Level3 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_Level5 AS (
  SELECT
    5 AS CHAIN_LEVEL, w.ROOT_LOG_ID, s.CHAIN_ID, s.LOG_ID, w.CHAIN_PATH || ' > ' || s.CHAIN_ID AS CHAIN_PATH,
    w.FLOW_KEY || '|' || s.FLOW_STEP AS FLOW_KEY
  FROM _Level4 w INNER JOIN _SubChainRun s ON s.PARENT_LOG_ID = w.LOG_ID),
_ChainRun AS (
  SELECT * FROM _Level0 UNION ALL SELECT * FROM _Level1 UNION ALL SELECT * FROM _Level2
  UNION ALL SELECT * FROM _Level3 UNION ALL SELECT * FROM _Level4 UNION ALL SELECT * FROM _Level5),
_TreeRow AS (
  -- the chain itself (top row of the tree)
  SELECT
    g.LOG_ID AS ROOT_LOG_ID, 0 AS TREE_LEVEL, CAST(g.CHAIN_ID AS NVARCHAR(1000)) AS CHAIN_PATH, g.CHAIN_ID,
    CAST('CHAIN' AS NVARCHAR(10)) AS TYPE, CAST(g.CHAIN_ID AS NVARCHAR(30)) AS VARIANTE, CAST(g.LOG_ID AS NVARCHAR(30)) AS INSTANCE,
    g.ANALYZED_STATUS AS STATE, CAST('' AS NVARCHAR(1000)) AS FLOW_KEY
  FROM _RootRun g
  UNION ALL
  -- every process of the chain run and of its sub-chain runs (a CHAIN row is followed by the processes of its run)
  SELECT
    t.ROOT_LOG_ID, t.CHAIN_LEVEL + 1, t.CHAIN_PATH, t.CHAIN_ID, p.TYPE, p.VARIANTE, p.INSTANCE, p.STATE,
    t.FLOW_KEY || '|' || LPAD(TO_VARCHAR(TO_DECIMAL(p.STARTTIMESTAMP, 21, 7)), 22, '0') || '|' || p.VARIANTE
  FROM _ChainRun t
  INNER JOIN SAPHANADB.RSPCPROCESSLOG p ON p.LOG_ID = t.LOG_ID)
SELECT 
	ROW_NUMBER() OVER (PARTITION BY r.ROOT_LOG_ID ORDER BY r.FLOW_KEY) AS D_EXECUTION_ORDER,
  LPAD('', 4 * r.TREE_LEVEL, ' ') || CASE WHEN r.TYPE = 'CHAIN' THEN r.VARIANTE ELSE r.TYPE END AS D_TREE,  -- as in the log tree
  r.STATE AS D_STATE, --q.RECORDS_READ AS M_RECORDS_READ, q.RECORDS_UPDATED AS M_RECORDS_UPDATED,
  d.TGTTP AS D_TARGET_TLOGO, d.TGT AS D_TARGET, r.VARIANTE AS D_PROCESS, --r.INSTANCE AS D_INSTANCE,
  SUBSTRING_REGEXPR('^[^ ]+' IN d.SRC) AS D_SOURCE,
  CASE WHEN LOCATE(d.SRC, ' ') > 0 THEN SUBSTRING_REGEXPR('[^ ]+$' IN d.SRC) ELSE '' END AS D_SYS_SOURCE,  -- source system (data sources only)
  r.TYPE AS D_PROCESS_TYPE, r.TREE_LEVEL AS D_TREE_LEVEL, r.CHAIN_ID AS D_CHAIN_ID, r.CHAIN_PATH AS D_CHAIN_PATH
  --r.ROOT_LOG_ID AS D_RUN_LOG_ID
FROM _TreeRow r
LEFT JOIN SAPHANADB.RSBKDTP d ON d.DTP = r.VARIANTE AND d.OBJVERS = 'A' AND r.TYPE = 'DTP_LOAD'
LEFT JOIN (
  SELECT
    REQUEST_TSN, MAX(RECORDS_READ) AS RECORDS_READ, MAX(RECORDS_UPDATED) AS RECORDS_UPDATED
  FROM SAPHANADB.RSPMREQUEST WHERE STORAGE LIKE 'AQ%'                     -- load request (inbound: AQ, AQAT, AQTE, AQHI)
    AND REQUEST_TSN IN (SELECT SUBSTRING(INSTANCE, 7) FROM _TreeRow WHERE TYPE = 'DTP_LOAD')   -- requests of this run only
  GROUP BY REQUEST_TSN) q ON 'DTPR__' || q.REQUEST_TSN = r.INSTANCE AND r.TYPE = 'DTP_LOAD'
ORDER BY r.ROOT_LOG_ID, r.FLOW_KEY;

