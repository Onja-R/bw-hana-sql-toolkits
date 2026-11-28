CREATE OR REPLACE PROCEDURE get_query_element_from_transport_requests_1_0(
	IN v___trkorr	NVARCHAR(10),
	IN v___matnr	NVARCHAR(40)
)
LANGUAGE sqlscript sql security invoker AS
BEGIN
	query_element =
		SELECT 	eltuid		,
				langu       ,
				line_count  ,
				objvers     ,
				txtlg       ,
				txtsh
		FROM saphanadb.rszelttxt
		WHERE 	objvers = 'A';
	
	transport_request_element =
		SELECT 	as4pos		,
				trkorr      ,
				activity    ,
				gennum      ,
				lang        ,
				lockflag    ,
				object      ,
				objfunc     ,
				obj_name    ,
				pgmid
		FROM saphanadb.e071
		WHERE trkorr = v___trkorr;
		
	SELECT 	a.trkorr		,
			a.as4pos        ,
			a.lockflag      ,
			a.lang          ,
			a.obj_name      ,
			a.object        ,
			a.objfunc       ,
			b.eltuid        ,
			b.langu         ,
			b.txtlg         ,
			b.txtsh
	FROM :transport_request_element a 
	INNER JOIN :query_element b ON a.obj_name = b.eltuid;
END;

CALL get_query_element_from_transport_requests_1_0('HBDK909217', '');
