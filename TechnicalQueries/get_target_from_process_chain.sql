create or replace procedure PROCEDURE0001(
	in i__chain nvarchar(40), in i__type nvarchar(20)
)
language sqlscript sql security invoker as begin
	_ProcessChain = 
		select chain_id, variante
		from SAPHANADB.RSPCCHAIN
		where (chain_id = :i__chain or :i__chain = '') 	
		and   type = :i__type 
		and   objvers	= 'A';
	select '_ProcessChain', * from :_ProcessChain;
		
	_DataTransferProcess =
		select	dtp,
				substring_regexpr('^[^ ]+' in src) as source,
				substring_regexpr('[^ ]+$' in src) as systsource,
				srctp 	as srctp,
				tgt 	as target,
				tgttp	as tgttp
		from SAPHANADB.RSBKDTP
		where objvers = 'A';
    select '_DataTransferProcess', * from :_DataTransferProcess where dtp in (select distinct variante from :_ProcessChain);	
		
	_ADataStoreObject = 
		select 	adsonm			,
				activate_data	,
				write_changelog	,
				unique_records	,
				direct_update	,
				cubedeltaonly
		from SAPHANADB.RSOADSO
		where objvers 	= 'A';
	
	select '_ADataStoreObject', * from :_ADataStoreObject;
	
	var_out = 
		select 	a.chain_id  process_chain,
		        b.systsource,
		        a.variante	dtp	,
				b.target	target,
				case
				    when b.tgttp = 'ADSO' then 
        				case 
        					when (c.activate_data = 'X' and cubedeltaonly = 'X')	then 'Adso DataMart'
        					when (c.activate_data = ''	and c.write_changelog = '')	then 'Adso Staging'
        					when (c.direct_update = 'X')							then 'Adso DirectUpdate'
        					else 'Adso Standart'
        				end
        			when b.tgttp = 'IOBJT' then 'InfoObjet Text'
        			when b.tgttp = 'IOBJA' then 'InfoObjet Attr'
        			when b.tgttp = 'DTASRC' then 'Datasource'
        		end as target_type,
				coalesce(c.activate_data, '') 	as activate_data,	
				coalesce(c.write_changelog, '') as write_changelog,
				coalesce(c.unique_records, '') 	as unique_records,
				coalesce(c.direct_update, '') 	as direct_update,
				coalesce(c.cubedeltaonly, '') 	as cubedeltaonly
		from :_ProcessChain a
		left join :_DataTransferProcess b 	on a.variante = b.dtp
		left join :_ADataStoreObject c 		on b.target = c.adsonm;
	
	select * from :var_out where systsource = 'PIDY-PRD' order by process_chain;
end;
call PROCEDURE0001('', 'DTP_LOAD');
