-- This optional helper is installed by Supabase, not by the app schema.
-- Keep its internal event trigger while removing client execution grants.
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable()
      from public, anon, authenticated;
  end if;
end;
$$;
