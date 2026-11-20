-- Supabase gives anon and authenticated EXECUTE on every new public function,
-- and Postgres gives PUBLIC EXECUTE on every new function. A future function
-- that forgets its own revoke would then be callable without signing in.
-- Make new functions private, so each migration grants only what it needs,
-- as 20261114120000_add_delete_own_account.sql already does.
alter default privileges for role postgres in schema public
  revoke execute on functions from anon, authenticated;
alter default privileges for role postgres
  revoke execute on functions from public;
