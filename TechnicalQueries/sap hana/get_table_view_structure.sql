--**********************************************************************************************************************************
--* Structure of a HANA view or of a BW table, with its type on the first line                                                     *
--*                                                                                                                                *
--*   STRUCTURE_OF = 'HANA_VIEW': columns of VIEW_SCHEMA.VIEW_NAME from SYS.VIEW_COLUMNS, type = SYS.VIEWS.VIEW_TYPE.              *
--*   STRUCTURE_OF = 'BW_TABLE' : fields of TABLE_NAME from DD03L (format of the TableStructure/ files, F4), type from the name:   *
--*     /IMO/A<ADSO><n>          -> ADSO, type from RSOADSO (OBJVERS = 'A'), same tests as get_target_from_process_chain_.sql:     *
--*       DIRECT_UPDATE = 'X'                          -> DIRECT UPDATE                                                            *
--*       ACTIVATE_DATA = 'X' AND CUBEDELTAONLY = 'X'  -> DATAMART (every non quantity / amount field is a key, F10)               *
--*       ACTIVATE_DATA = ''  AND WRITE_CHANGELOG = '' -> STAGING                                                                  *
--*       else                                         -> STANDARD                                                                 *
--*       table suffix: 1 inbound, 2 active, 3 change log, 7 reporting view, other digits = technical table.                       *
--*     /IMO/<x><IOBJ>, /BI0/<x><IOBJ> -> IOBJ (checked in RSDIOBJ, OBJVERS = 'A'; /BI0/ adds the leading 0):                      *
--*       P, Q, M -> ATTR (P time-independent, Q time-dependent, M view of P + Q), T -> TEXT, H, K, I, J -> HIER, S, X, Y -> SID.  *
--*     anything else            -> OTHER (not an aDSO or InfoObject table).                                                       *
--*   The type line comes first: POSITION '0000', FIELDNAME = 'TYPE <ADSO|IOBJ|HANA VIEW|OTHER>: <type>', COMMENTS = detail.       *
--*                                                                                                                                *
--* Parameters: STRUCTURE_OF ('HANA_VIEW' or 'BW_TABLE'), VIEW_SCHEMA, VIEW_NAME, TABLE_NAME.                                      *
--**********************************************************************************************************************************

WITH _Parameters AS (
  SELECT 
    'BW_TABLE' AS STRUCTURE_OF, -- BW_TABLE or HANA_VIEW
    '_SYS_BIC' AS VIEW_SCHEMA, 
    'system-local.bw.bw2hana/D_PP10' AS VIEW_NAME,
    '/IMO/AD_PP102' AS TABLE_NAME
  FROM DUMMY),
_DatabaseObject AS (
  SELECT SCHEMA_NAME, TABLE_NAME AS OBJECT_NAME, 'TABLE' AS OBJECT_TYPE FROM SYS.TABLES WHERE SCHEMA_NAME = 'SAPHANADB'
  UNION ALL
  SELECT SCHEMA_NAME, VIEW_NAME, 'VIEW' FROM SYS.VIEWS WHERE SCHEMA_NAME = 'SAPHANADB'),
-- BW table: object name and table role read from the table name
_BwTable AS (
  SELECT
    p.TABLE_NAME, LEFT(p.TABLE_NAME, 5) AS NAMESPACE, SUBSTRING(p.TABLE_NAME, 6, 1) AS TABLE_LETTER,
    CASE WHEN LEFT(p.TABLE_NAME, 6) = '/IMO/A' THEN SUBSTRING(p.TABLE_NAME, 7, LENGTH(p.TABLE_NAME) - 7) END AS ADSO_NAME,
    RIGHT(p.TABLE_NAME, 1) AS ADSO_SUFFIX,
    CASE LEFT(p.TABLE_NAME, 5)
      WHEN '/IMO/' THEN SUBSTRING(p.TABLE_NAME, 7)
      WHEN '/BI0/' THEN '0' || SUBSTRING(p.TABLE_NAME, 7)
    END AS IOBJ_NAME
  FROM _Parameters p
  WHERE p.STRUCTURE_OF = 'BW_TABLE'),
_BwType AS (
  SELECT
    b.TABLE_NAME,
    CASE
      WHEN o.ADSONM IS NOT NULL THEN
        'TYPE ADSO: ' ||
        CASE
          WHEN o.DIRECT_UPDATE = 'X' THEN 'DIRECT UPDATE'
          WHEN o.ACTIVATE_DATA = 'X' AND o.CUBEDELTAONLY = 'X' THEN 'DATAMART'
          WHEN o.ACTIVATE_DATA = '' AND o.WRITE_CHANGELOG = '' THEN 'STAGING'
          ELSE 'STANDARD'
        END
      WHEN i.IOBJNM IS NOT NULL THEN
        'TYPE IOBJ: ' ||
        CASE
          WHEN b.TABLE_LETTER IN ('P', 'Q', 'M') THEN 'ATTR'
          WHEN b.TABLE_LETTER = 'T' THEN 'TEXT'
          WHEN b.TABLE_LETTER IN ('H', 'K', 'I', 'J') THEN 'HIER'
          WHEN b.TABLE_LETTER IN ('S', 'X', 'Y') THEN 'SID'
        END
      ELSE 'TYPE OTHER: not an aDSO or InfoObject table'
    END AS TYPE_LINE,
    CASE
      WHEN o.ADSONM IS NOT NULL THEN
        CASE b.ADSO_SUFFIX
          WHEN '1' THEN 'inbound table' WHEN '2' THEN 'active table' WHEN '3' THEN 'change log'
          WHEN '7' THEN 'reporting view' ELSE 'technical table ' || b.ADSO_SUFFIX
        END || ' of ADSO ' || o.ADSONM || ' (ACTIVATE_DATA ''' || o.ACTIVATE_DATA || ''', WRITE_CHANGELOG ''' ||
        o.WRITE_CHANGELOG || ''', CUBEDELTAONLY ''' || o.CUBEDELTAONLY || ''', DIRECT_UPDATE ''' || o.DIRECT_UPDATE || ''')'
      WHEN i.IOBJNM IS NOT NULL THEN
        CASE b.TABLE_LETTER
          WHEN 'P' THEN 'P table (time-independent attributes)' WHEN 'Q' THEN 'Q table (time-dependent attributes)'
          WHEN 'M' THEN 'M view (P + Q attributes)' WHEN 'T' THEN 'T table (texts)' WHEN 'H' THEN 'H table (hierarchy)'
          WHEN 'K' THEN 'K table (hierarchy SIDs)' WHEN 'I' THEN 'I table (hierarchy SID structure)'
          WHEN 'J' THEN 'J table (hierarchy intervals)' WHEN 'S' THEN 'S table (SIDs)'
          WHEN 'X' THEN 'X table (time-independent attribute SIDs)' WHEN 'Y' THEN 'Y table (time-dependent attribute SIDs)'
        END || ' of IOBJ ' || i.IOBJNM || ' (' || i.IOBJTP || ')'
      ELSE ''
    END AS TYPE_DETAIL
  FROM _BwTable b
  LEFT JOIN "SAPHANADB".RSOADSO o ON o.ADSONM = b.ADSO_NAME AND o.OBJVERS = 'A'
  LEFT JOIN "SAPHANADB".RSDIOBJ i ON i.IOBJNM = b.IOBJ_NAME AND i.OBJVERS = 'A'
    AND b.NAMESPACE IN ('/IMO/', '/BI0/') AND b.TABLE_LETTER IN ('P', 'Q', 'M', 'T', 'H', 'K', 'I', 'J', 'S', 'X', 'Y')),
_Structure AS (
  -- BW table: type line
  SELECT
    0 AS ROW_ORDER, d.SCHEMA_NAME, d.OBJECT_TYPE, t.TABLE_NAME AS TABNAME, t.TYPE_LINE AS FIELDNAME, '0000' AS POSITION,
    '' AS KEYFLAG, '' AS DATATYPE, '' AS LENG, '' AS DECIMALS, '' AS DOMNAME, t.TYPE_DETAIL AS COMMENTS
  FROM _BwType t
  LEFT JOIN _DatabaseObject d ON d.OBJECT_NAME = t.TABLE_NAME
  UNION ALL
  -- BW table: fields (DD03L)
  SELECT
    1, d.SCHEMA_NAME, d.OBJECT_TYPE, a.TABNAME, a.FIELDNAME, a.POSITION, a.KEYFLAG, a.DATATYPE, a.LENG, a.DECIMALS, a.DOMNAME,
    '' AS COMMENTS
  FROM "SAPHANADB".DD03L a
  INNER JOIN _Parameters p ON a.TABNAME = p.TABLE_NAME AND p.STRUCTURE_OF = 'BW_TABLE'
  LEFT JOIN _DatabaseObject d ON d.OBJECT_NAME = a.TABNAME
  UNION ALL
  -- HANA view: type line
  SELECT
    0, v.SCHEMA_NAME, 'VIEW', v.VIEW_NAME, 'TYPE HANA VIEW: ' || v.VIEW_TYPE, '0000', '', '', '', '', '', ''
  FROM SYS.VIEWS v
  INNER JOIN _Parameters p ON v.SCHEMA_NAME = p.VIEW_SCHEMA AND v.VIEW_NAME = p.VIEW_NAME AND p.STRUCTURE_OF = 'HANA_VIEW'
  UNION ALL
  -- HANA view: columns
  SELECT
    1, c.SCHEMA_NAME, 'VIEW', c.VIEW_NAME, c.COLUMN_NAME, LPAD(TO_VARCHAR(c.POSITION), 4, '0'), '', c.DATA_TYPE_NAME,
    LPAD(TO_VARCHAR(c.LENGTH), 6, '0'), LPAD(TO_VARCHAR(COALESCE(c.SCALE, 0)), 6, '0'), '', COALESCE(c.COMMENTS, '')
  FROM SYS.VIEW_COLUMNS c
  INNER JOIN _Parameters p ON c.SCHEMA_NAME = p.VIEW_SCHEMA AND c.VIEW_NAME = p.VIEW_NAME AND p.STRUCTURE_OF = 'HANA_VIEW')
SELECT
  s.SCHEMA_NAME, s.OBJECT_TYPE, s.TABNAME, s.FIELDNAME, s.POSITION, s.KEYFLAG, s.DATATYPE, s.LENG, s.DECIMALS, s.DOMNAME, s.COMMENTS
FROM _Structure s
INNER JOIN _Parameters p ON 1 = 1
-- BW table: keys first, then characteristics before figures (DECIMALS), as before; HANA view: column position
ORDER BY s.ROW_ORDER, s.KEYFLAG DESC, CASE WHEN p.STRUCTURE_OF = 'BW_TABLE' THEN s.DECIMALS END, s.POSITION, s.DECIMALS, s.DATATYPE;
