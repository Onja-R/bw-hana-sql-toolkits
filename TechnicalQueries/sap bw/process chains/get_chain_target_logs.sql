create or replace procedure procedure_(
	in process_chain nvarchar(40), in start_day nvarchar(8), in end_day nvarchar(8)
)
language sqlscript sql security invoker as begin
	_ProcessChainLogs = 
		select 	
			chain_id, log_id, datum, analyzed_status, reported_status
		from SAPHANADB.RSPCLOGCHAIN
		where datum between start_day and case when end_day = '' then start_day else end_day end
		and chain_id = process_chain;

	_DataTransfertAttributes = 
		select 	
			dtp, src as source, trim(substring_regexpr('[^ ]+' in src)) source, tgt as target,
			case 
				when trim(substring_regexpr('[^ ]+$' in src)) = (substring_regexpr('[^ ]+' in src)) then 'HBPCLNT100'
				else trim(substring_regexpr('[^ ]+$' in src))
			end env,
			srctp,
			case tgttp when 'IOBJA' then 'IOBJ' else tgttp end tgttp
		from SAPHANADB.RSBKDTP
		where objvers = 'A';

	_HCPRAttributes = 
		select distinct
			tlogo, objectname, dependenttlogo, dependentobject, version, asssociationtype, infoarea
		from SAPHANADB.RVIOBJXREFHCPR
		where version = 'A'	;

	var_out =
		select 	
			b.chain_id as chain_id,
			a.log_id as log_id,
			a.type as type, 
			a.batchdate as batchdate,
			a.batchtime as batchtime,
			a.variante as variante,
			coalesce(d.target, '') as target,
			coalesce(d.tgttp, '') as target_type,
			coalesce(h.objectname, '') as hcpr,
			coalesce(d.env, '') as env,
			-- Extraire HH:MM:SS du starttimestamp
			substring(cast(a.starttimestamp as varchar(20)), 9, 2) || ':' ||
				substring(cast(a.starttimestamp as varchar(20)), 11, 2) || ':' ||
				substring(cast(a.starttimestamp as varchar(20)), 13, 2) as start_time,
			-- Extraire HH:MM:SS du endtimestamp
			substring(cast(a.endtimestamp as varchar(20)), 9, 2) || ':' ||
				substring(cast(a.endtimestamp as varchar(20)), 11, 2) || ':' ||
				substring(cast(a.endtimestamp as varchar(20)), 13, 2) as end_time,
			b.analyzed_status,
			b.reported_status,
			-- Extraction des heures, minutes, secondes
			round(
			(
				(cast(substring(cast(a.endtimestamp as varchar(20)), 9, 2) as integer) - 
					cast(substring(cast(a.starttimestamp as varchar(20)), 9, 2) as integer)) * 3600 + -- heures
				(cast(substring(cast(a.endtimestamp as varchar(20)), 11, 2) as integer) - 
					cast(substring(cast(a.starttimestamp as varchar(20)), 11, 2) as integer)) * 60 +  -- minutes
				(cast(substring(cast(a.endtimestamp as varchar(20)), 13, 2) as integer) - 
					cast(substring(cast(a.starttimestamp as varchar(20)), 13, 2) as integer))         -- secondes
			) / 60.0, 2) as duration
		from SAPHANADB.RSPCPROCESSLOG a
		inner join :_ProcessChainLogs b on a.log_id = b.log_id	   
		left join :_DataTransfertAttributes d on a.variante = d.dtp	
		left join :_HCPRAttributes h on d.target = h.dependentobject
		where a.type in ('DTP_LOAD', 'ADSOACT')
		order by batchdate, batchtime;
				
	select distinct
		chain_id, target, hcpr, env
	from :var_out where hcpr is not null and hcpr != '';
	
end; /********* End Procedure Script ************/

call procedure_(<Process Chain>, '20260914', '');
