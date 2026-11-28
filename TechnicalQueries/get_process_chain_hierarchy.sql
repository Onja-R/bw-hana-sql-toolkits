select *
from SAPHANADB.RSPCLOGCHAIN
where chain_id = 'BV_META_QUOT' and datum = '20260915';

select  _MetaChain.chain_id as "Meta chain",
        L1.chain_id as "L1 Chain",
        L1.variante as "L2 Chain",
        L1.type as "L2 Type",
        L2.variante as "L3 Chain",
        L2.type as "L3 Type",
        L3.variante as "L4 Chain",
        L3.type as "L4 Type"
from SAPHANADB.RSPCCHAIN _MetaChain
left join SAPHANADB.RSPCCHAIN L1 on _MetaChain.variante = L1.chain_id
left join SAPHANADB.RSPCCHAIN L2 on L1.variante = L2.chain_id
left join SAPHANADB.RSPCCHAIN L3 on L2.variante = L3.chain_id

where _MetaChain.chain_id = 'BV_META_QUOT'
and   _MetaChain.type = 'CHAIN'
and   _MetaChain.objvers = 'A'
and   L1.objvers = 'A'
and   L2.objvers = 'A'
and   L3.objvers = 'A';

select * from SAPHANADB.RSPCCHAIN _MetaChain where chain_id = 'BV_META_QUOT';