begin;

-- A prayer that passed with its alarm turned off is recorded as alarm_off
-- until the user answers it in History, as self_reported (prayed) or red
-- (missed). Only an answered alarm carries a confirmation time.
alter table public.prayer_records
  drop constraint prayer_records_response_bucket_check,
  add constraint prayer_records_response_bucket_check check (response_bucket in (
    'bright_green', 'green_yellow', 'yellow_green', 'yellow', 'red',
    'alarm_off', 'self_reported'
  )),
  drop constraint prayer_records_outcome_timestamp_check,
  add constraint prayer_records_outcome_timestamp_check check (
    (response_bucket in ('red', 'alarm_off', 'self_reported') and confirmed_at is null)
    or (response_bucket in ('bright_green', 'green_yellow', 'yellow_green', 'yellow')
      and confirmed_at is not null)
  );

commit;
