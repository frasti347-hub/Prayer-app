begin;
alter table public.prayer_records
  drop constraint prayer_records_response_bucket_check;
alter table public.prayer_records
  add constraint prayer_records_response_bucket_check check (response_bucket in (
    'bright_green', 'green_yellow', 'yellow_green', 'lime_yellow', 'yellow', 'red'
  ));
commit;
