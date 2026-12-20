
WITH _Parameters AS (
	SELECT
		--'_SYS_BIC' AS TARGET_SCHEMA, 'system-local.bw.bw2hana/RFI_R_B01' AS TARGET_OBJECT,
		'SAPHANADB' AS TARGET_SCHEMA, '/IMO/AD_PP102' AS TARGET_OBJECT,
		'd' AS PREFIX,  -- table alias used in the generated SELECT
		0 AS ALL_TEXT_LENGTHS  -- 0: only <IOBJ>___T; 1: also ___TXTSH / ___TXTMD / ___TXTLG
	FROM DUMMY
),
_ColumnList AS (
	-- Columns if the object is a view (external HANA view of the CompositeProvider)
	SELECT 
		c.SCHEMA_NAME, c.VIEW_NAME AS OBJECT_NAME, c.COLUMN_NAME,
		c.POSITION, c.DATA_TYPE_NAME
	FROM SYS.VIEW_COLUMNS c
	INNER JOIN _Parameters p
		ON c.SCHEMA_NAME = p.TARGET_SCHEMA
		AND c.VIEW_NAME  = p.TARGET_OBJECT
	UNION ALL
	-- Columns if the object is a table
	SELECT 
		c.SCHEMA_NAME, c.TABLE_NAME, c.COLUMN_NAME,
		c.POSITION, c.DATA_TYPE_NAME
	FROM SYS.TABLE_COLUMNS c
	INNER JOIN _Parameters p
		ON c.SCHEMA_NAME = p.TARGET_SCHEMA
		AND c.TABLE_NAME = p.TARGET_OBJECT
),
_ClassifiedColumn AS (
	SELECT 
		c.*, o.IOBJTP,
		CASE
			-- Column already prefixed (e.g. calculation view): keep its prefix
			WHEN c.COLUMN_NAME LIKE_REGEXPR '^[DM]_' THEN ''
			WHEN o.IOBJTP = 'KYF' THEN 'M_'  -- BW key figure
			WHEN o.IOBJTP = 'UNI' THEN 'D_'  -- unit / currency
			WHEN o.IOBJTP IN ('CHA', 'TIM') THEN 'D_'  -- characteristic / time
			-- Ad hoc field without an InfoObject: fall back to the data type
			WHEN c.DATA_TYPE_NAME IN ('DECIMAL', 'SMALLDECIMAL', 'DOUBLE', 'REAL',
			'INTEGER', 'BIGINT', 'SMALLINT', 'TINYINT') THEN 'M_' 
			ELSE 'D_'
		END AS ALIAS_PREFIX
	FROM _ColumnList c
	LEFT JOIN "SAPHANADB"."RSDIOBJ" o
	--ON o.IOBJNM  = REPLACE_REGEXPR('___T$' IN c.COLUMN_NAME WITH '') AND o.OBJVERS = 'A'
	ON o.IOBJNM  = REPLACE_REGEXPR('___T(XT(SH|MD|LG))?$' IN c.COLUMN_NAME WITH '') AND o.OBJVERS = 'A'
),
_AliasedColumn AS (
	SELECT 
		c.*,
		c.ALIAS_PREFIX ||
		REPLACE_REGEXPR('[^A-Z0-9_]' IN
			UPPER(
				REPLACE_REGEXPR('__0' IN
				REPLACE_REGEXPR('^0' IN
				REPLACE_REGEXPR('/BIC/' IN
				REPLACE_REGEXPR('___T$' IN
				REPLACE_REGEXPR('___(TXT(SH|MD|LG))$' IN c.COLUMN_NAME WITH '_\1')  -- ___TXTLG -> _TXTLG
				WITH '_TEXT')
				WITH '' OCCURRENCE ALL)
				WITH '')
				WITH '__' OCCURRENCE ALL)
			)
		WITH '_' OCCURRENCE ALL) AS ALIAS_NAME
	FROM _ClassifiedColumn AS c
),
_CheckedColumn AS (
	SELECT 
		a.*, COUNT(*) OVER (PARTITION BY a.ALIAS_NAME) AS NB_SAME_ALIAS
	FROM _AliasedColumn a
)
SELECT
	'SELECT' || CHAR(10) ||
	STRING_AGG(
		CASE
			WHEN COLUMN_NAME = ALIAS_NAME THEN '	' || p.PREFIX || '.' || COLUMN_NAME || ' AS ' || ALIAS_NAME  -- name already clean: no quotes
			ELSE '	' || p.PREFIX || '."' || COLUMN_NAME || '" AS ' || ALIAS_NAME
		END ||
		CASE WHEN NB_SAME_ALIAS > 1 THEN ' /* ALIAS DUPLICATED */' ELSE '' END,
		',' || CHAR(10)
		ORDER BY POSITION
	) || CHAR(10) ||
	'FROM "' || MAX(SCHEMA_NAME) || '"."' || MAX(OBJECT_NAME) || '" ' || MAX(p.PREFIX) AS GENERATED_SQL
FROM _CheckedColumn c
CROSS JOIN _Parameters p
-- texts: keep only <IOBJ>___T (present for every characteristic with texts), drop ___TXTSH / ___TXTMD / ___TXTLG
WHERE p.ALL_TEXT_LENGTHS = 1 OR NOT (c.COLUMN_NAME LIKE_REGEXPR '___TXT(SH|MD|LG)$');


WITH _Parameters AS (
	SELECT
		--'_SYS_BIC' AS TARGET_SCHEMA, 'system-local.bw.bw2hana/R_MO' AS TARGET_OBJECT
		'SAPHANADB' AS TARGET_SCHEMA, '/IMO/AD_PP102' AS TARGET_OBJECT,
		'c' AS PREFIX  -- table alias used in the generated SELECT
	FROM DUMMY
),
_ColumnList AS (
	SELECT c.SCHEMA_NAME, c.VIEW_NAME AS OBJECT_NAME, c.COLUMN_NAME, c.POSITION
	FROM SYS.VIEW_COLUMNS c
	INNER JOIN _Parameters p
		ON c.SCHEMA_NAME = p.TARGET_SCHEMA
		AND c.VIEW_NAME  = p.TARGET_OBJECT
	UNION ALL
	SELECT c.SCHEMA_NAME, c.TABLE_NAME, c.COLUMN_NAME, c.POSITION
	FROM SYS.TABLE_COLUMNS c
	INNER JOIN _Parameters p
		ON c.SCHEMA_NAME = p.TARGET_SCHEMA
		AND c.TABLE_NAME = p.TARGET_OBJECT
),
_QuotedColumn AS (
	SELECT
		c.*,
		CASE
			WHEN c.COLUMN_NAME LIKE_REGEXPR '^[A-Z_][A-Z0-9_#$]*$' THEN c.COLUMN_NAME
			ELSE '"' || REPLACE(c.COLUMN_NAME, '"', '""') || '"'
		END AS SQL_NAME
	FROM _ColumnList c
)
SELECT
	COALESCE(
		'SELECT' || CHAR(10) ||
		STRING_AGG(
			'	' || p.PREFIX || '.' || SQL_NAME || ' AS ' || SQL_NAME,
			',' || CHAR(10)
			ORDER BY POSITION
		) || ',' || CHAR(10) ||
		'	' || MAX(p.PREFIX) || '.RECORD,' || CHAR(10) ||
		'	' || MAX(p.PREFIX) || '.SQL__PROCEDURE__SOURCE__RECORD' || CHAR(10) ||
		'FROM "' || MAX(SCHEMA_NAME) || '"."' || MAX(OBJECT_NAME) || '" ' || MAX(p.PREFIX),
		'/* Object not found : check TARGET_SCHEMA and TARGET_OBJECT */'
	) AS GENERATED_SQL
FROM _QuotedColumn c
CROSS JOIN _Parameters p;