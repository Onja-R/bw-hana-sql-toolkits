create or replace procedure PROCEDURE0001 (
	in i__infoarea nvarchar(20),
    out o__result table (
        adso nvarchar(30), nb_rec bigint
    )
)
language sqlscript sql security invoker as begin
    declare l_v_query nclob;
    select STRING_AGG(
       'select ''' || adsonm ||
       ''' as ADSO, count(*) as NB_REC from "SAPHANADB"."/BIC/A' || adsonm || '7"',
       ' union all '
    )
    into l_v_query
    from SAPHANADB.RSOADSO
    where objvers = 'A' and infoarea = i__infoarea;

    if l_v_query is null then
        result = select '' as adso, cast(0 as bigint) as nb_rec from dummy where 1 = 0;
    else
        execute immediate :l_v_query into o__result;
    end if;
end;

call PROCEDURE0001('ZZ_TEST', ?);
