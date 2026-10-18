begin;

create table public.prayer_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  date date not null check (date between date '0001-01-01' and date '9999-12-31'),
  prayer_name text not null check (prayer_name in ('Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha')),
  confirmed_at timestamptz,
  response_bucket text not null check (response_bucket in (
    'bright_green', 'green_yellow', 'yellow_green', 'yellow', 'red'
  )),
  created_at timestamptz not null default now(),
  constraint prayer_records_user_date_prayer_key unique (user_id, date, prayer_name),
  constraint prayer_records_outcome_timestamp_check check (
    (response_bucket = 'red' and confirmed_at is null)
    or (response_bucket <> 'red' and confirmed_at is not null)
  )
);

alter table public.prayer_records enable row level security;

revoke all on public.prayer_records from anon, authenticated;
grant select, insert, update on public.prayer_records to authenticated;

create policy prayer_records_select_own on public.prayer_records
  for select to authenticated using ((select auth.uid()) = user_id);
create policy prayer_records_insert_own on public.prayer_records
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy prayer_records_update_own on public.prayer_records
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create index prayer_records_missed_counts_idx
  on public.prayer_records (user_id, prayer_name) where response_bucket = 'red';

commit;
