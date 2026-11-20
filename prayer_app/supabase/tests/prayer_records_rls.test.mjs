import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

const db = new PGlite();
const accountA = '11111111-1111-4111-8111-111111111111';
const accountB = '22222222-2222-4222-8222-222222222222';
let checks = 0;
async function reject(sql, code) {
  await assert.rejects(db.exec(sql), error => error.code === code);
  checks++;
}
async function rows(sql, count) {
  assert.equal((await db.query(sql)).rows.length, count);
  checks++;
}
async function become(id) {
  await db.exec(`reset role; select set_config('request.jwt.claim.sub', '${id}', false); set role authenticated;`);
}
try {
  // Minimal Supabase auth fixtures. The migration itself runs without alteration.
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    grant usage on schema public, auth to anon, authenticated;
    insert into auth.users values ('${accountA}'), ('${accountB}');
  `);
  await db.exec(await readFile(new URL('../migrations/20261018125850_create_prayer_records.sql', import.meta.url), 'utf8'));
  await become(accountA);
  await db.exec(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Fajr', 'red');`);
  await rows('select * from public.prayer_records', 1);
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountB}', '2026-10-18', 'Fajr', 'red')`, '42501');
  await reject(`update public.prayer_records set user_id = '${accountB}'`, '42501');

  await become(accountB);
  await rows('select * from public.prayer_records', 0);
  await db.exec(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountB}', '2026-10-18', 'Fajr', 'red');`);
  await rows('select * from public.prayer_records', 1);
  await db.exec(`update public.prayer_records set response_bucket = 'yellow', confirmed_at = now()
    where user_id = '${accountA}'`);
  await become(accountA);
  assert.equal((await db.query('select response_bucket from public.prayer_records')).rows[0].response_bucket, 'red');
  checks++;
  await db.exec(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket, confirmed_at)
    values ('${accountA}', '2026-10-18', 'Fajr', 'bright_green', '2026-10-18T00:30:00Z')
    on conflict (user_id, date, prayer_name) do update
      set response_bucket = excluded.response_bucket, confirmed_at = excluded.confirmed_at;`);
  await rows('select * from public.prayer_records', 1);
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Dhuhr', 'invalid')`, '23514');
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Dhuhr', 'green_yellow')`, '23514');
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket, confirmed_at)
    values ('${accountA}', '2026-10-18', 'Dhuhr', 'red', now())`, '23514');
  await reject(`delete from public.prayer_records`, '42501');

  // Alarm-off outcomes: unanswered and self-reported carry no confirmation time.
  await db.exec('reset role;');
  await db.exec(await readFile(new URL('../migrations/20261115160000_add_alarm_off_outcomes.sql', import.meta.url), 'utf8'));
  await become(accountA);
  await db.exec(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Asr', 'alarm_off');`);
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket, confirmed_at)
    values ('${accountA}', '2026-10-18', 'Maghrib', 'alarm_off', now())`, '23514');
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket, confirmed_at)
    values ('${accountA}', '2026-10-18', 'Maghrib', 'self_reported', now())`, '23514');
  await db.exec(`update public.prayer_records set response_bucket = 'self_reported'
    where prayer_name = 'Asr';`);
  // The client uploads alarm_off insert-only, so it never replaces an answer.
  await db.exec(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Asr', 'alarm_off')
    on conflict (user_id, date, prayer_name) do nothing;`);
  assert.equal((await db.query(`select response_bucket from public.prayer_records
    where prayer_name = 'Asr'`)).rows[0].response_bucket, 'self_reported');
  checks++;
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Isha', 'bright_green')`, '23514');
  await become('');
  await rows('select * from public.prayer_records', 0);
  await db.exec('reset role; set role anon;');
  await reject('select * from public.prayer_records', '42501');
  await reject(`insert into public.prayer_records (user_id, date, prayer_name, response_bucket)
    values ('${accountA}', '2026-10-18', 'Dhuhr', 'red')`, '42501');

  // Account deletion removes only the caller's account and prayer records.
  // Supabase grants execute on new public functions to anon by default, so
  // the anon check below proves the migration's revoke works.
  await db.exec(`reset role;
    alter default privileges in schema public grant execute on functions to anon, authenticated;`);
  await db.exec(await readFile(new URL('../migrations/20261114120000_add_delete_own_account.sql', import.meta.url), 'utf8'));
  await db.exec('set role anon;');
  await reject('select public.delete_own_account()', '42501');
  await become('');
  await reject('select public.delete_own_account()', '42501');
  await become(accountA);
  await db.exec('select public.delete_own_account()');
  await db.exec('reset role;');
  await rows(`select * from auth.users where id = '${accountA}'`, 0);
  await rows(`select * from public.prayer_records where user_id = '${accountA}'`, 0);
  await rows(`select * from auth.users where id = '${accountB}'`, 1);
  await rows(`select * from public.prayer_records where user_id = '${accountB}'`, 1);

  // New public functions stay private until a migration grants them.
  await db.exec(await readFile(new URL('../migrations/20261120160000_revoke_default_function_execute.sql', import.meta.url), 'utf8'));
  await db.exec(`create function public.default_privilege_probe() returns int
    language sql as $$select 1$$;`);
  await db.exec('set role anon;');
  await reject('select public.default_privilege_probe()', '42501');
  await become(accountB);
  await reject('select public.default_privilege_probe()', '42501');
  await db.exec('reset role;');
  console.log(`${checks} PostgreSQL policy and constraint checks passed.`);
} finally {
  await db.close();
}
