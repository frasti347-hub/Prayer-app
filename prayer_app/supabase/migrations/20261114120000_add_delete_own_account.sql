begin;

-- Lets a signed-in user delete their own account. Deleting the auth user
-- cascades to public.prayer_records through its user_id foreign key.
create function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  account uuid := auth.uid();
begin
  if account is null then
    raise exception 'A signed-in account is required.' using errcode = '42501';
  end if;
  delete from auth.users where id = account;
end;
$$;

revoke execute on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;

commit;
