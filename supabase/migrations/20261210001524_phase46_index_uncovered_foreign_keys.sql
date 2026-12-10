do $$
declare
  fk record;
  v_columns text;
  v_index_name text;
begin
  for fk in
    select c.oid,c.conrelid,c.conname,c.conkey,
           ns.nspname as schema_name,rel.relname as table_name
    from pg_constraint c
    join pg_class rel on rel.oid=c.conrelid
    join pg_namespace ns on ns.oid=rel.relnamespace
    where c.contype='f'
      and ns.nspname='public'
      and rel.relname<>'support_tickets'
      and not exists (
        select 1
        from pg_index i
        where i.indrelid=c.conrelid
          and i.indisvalid
          and i.indpred is null
          and (i.indkey::smallint[])[0:cardinality(c.conkey)-1]=c.conkey
      )
  loop
    select string_agg(format('%I',a.attname),', ' order by k.ord)
      into v_columns
    from unnest(fk.conkey) with ordinality k(attnum,ord)
    join pg_attribute a on a.attrelid=fk.conrelid and a.attnum=k.attnum;

    v_index_name := 'idx_' || left(fk.table_name,30) || '_' || substr(md5(fk.conname),1,8) || '_fk';
    execute format('create index if not exists %I on %I.%I (%s)',
      v_index_name,fk.schema_name,fk.table_name,v_columns);
  end loop;
end;
$$;
