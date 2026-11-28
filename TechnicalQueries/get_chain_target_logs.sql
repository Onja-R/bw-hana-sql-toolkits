create or replace procedure PROCEDURE0001(
	in i__processchain nvarchar(40), in i__calday1 nvarchar(8), in i__calday2 nvarchar(8)
)
language sqlscript sql security invoker as begin
	_ProcessChainLogs = 
		select 	chain_id,
				log_id,
				datum,
				analyzed_status,
				reported_status
		from SAPHANADB.RSPCLOGCHAIN
		where datum between i__calday1 and case when i__calday2 = '' then i__calday1 else i__calday2 end
		and   chain_id = i__processchain;

	_DataTransfertAttributes = 
		select 	dtp,
				--src source,
				trim(substring_regexpr('[^ ]+' in src)) source,
				tgt target,
				case 
					when trim(substring_regexpr('[^ ]+$' in src)) = (substring_regexpr('[^ ]+' in src)) then 'HBPCLNT100'
					else trim(substring_regexpr('[^ ]+$' in src))
				end env,
				srctp,
				case tgttp when 'IOBJA' then 'IOBJ' else tgttp end tgttp
		from SAPHANADB.RSBKDTP
		where objvers = 'A';

	_HCPRAttributes = 
		select 	distinct
				tlogo,
				objectname,
				dependenttlogo,
				dependentobject,
				version,
				--asssociationtype,
				infoarea
		from SAPHANADB.RVIOBJXREFHCPR
		where version = 'A'	;

	var_out =
		select 	b.chain_id,
				a.log_id,
				a.type, 
				a.batchdate,
				a.batchtime,
				a.variante,
				coalesce(d.target, '') target,
				coalesce(d.tgttp, '')  target_type,
				coalesce(h.objectname, '') hcpr,
				coalesce(d.env, '') env,
				-- Extraire HH:MM:SS du starttimestamp
				substring(cast(a.starttimestamp as varchar(20)), 9, 2) || ':' ||
					substring(cast(a.starttimestamp as varchar(20)), 11, 2) || ':' ||
					substring(cast(a.starttimestamp as varchar(20)), 13, 2) start_time,
				-- Extraire HH:MM:SS du endtimestamp
				substring(cast(a.endtimestamp as varchar(20)), 9, 2) || ':' ||
					substring(cast(a.endtimestamp as varchar(20)), 11, 2) || ':' ||
					substring(cast(a.endtimestamp as varchar(20)), 13, 2) end_time,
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
				) / 60.0, 2) duration
		from SAPHANADB.RSPCPROCESSLOG a
		inner join :_ProcessChainLogs b on a.log_id = b.log_id	   
		left join :_DataTransfertAttributes d on a.variante = d.dtp	
		left join :_HCPRAttributes h on d.target = h.dependentobject
		where a.type in ('DTP_LOAD', 'ADSOACT')
		order by batchdate, batchtime;
				
	select distinct
			chain_id,
			--target,
			hcpr
			--env
	from :var_out where hcpr is not null and hcpr != '';
	
end; /********* End Procedure Script ************/

--	call PROCEDURE0001('BVD_PRD_SITUATION_STOCK', '20260311', '20260311');
	call PROCEDURE0001('BV_TR_FI', '20260914', '');
