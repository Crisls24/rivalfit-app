-- Personal history of crunches and planks. It only needs auth.users.
-- They live outside public.sessions on purpose: they never score in a league,
-- and no trigger, ranking or read policy of that table applies to them.
begin;

create table if not exists public.core_sessions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  exercise_type text not null,
  rules_version text not null,
  started_at timestamptz not null,
  completed_at timestamptz not null,
  active_duration_us bigint not null,
  reps integer not null,
  hold_duration_us bigint not null,
  constraint core_sessions_valid_result check (
    (
      (exercise_type = 'abdominales' and rules_version = 'abdominales-v1' and reps > 0)
      or (exercise_type = 'plancha' and rules_version = 'plancha-v1'
          and hold_duration_us >= 1000000)
    )
    and reps >= 0
    and hold_duration_us >= 0
    and hold_duration_us <= active_duration_us
    and completed_at >= started_at
    and active_duration_us <= extract(epoch from (completed_at - started_at)) * 1000000
  )
);
create index if not exists core_sessions_owner on public.core_sessions (user_id, id);

-- Clients only reach the table through the functions below.
alter table public.core_sessions enable row level security;
revoke all on public.core_sessions from public, anon, authenticated;
drop policy if exists core_sessions_own on public.core_sessions;
create policy core_sessions_own on public.core_sessions
for all to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

-- Safe to retry: the same id with the same result is stored once.
create or replace function public.submit_core_session_v1(
  p_id uuid, p_owner uuid, p_exercise text, p_rules text, p_source text,
  p_started_at timestamptz, p_ended_at timestamptz,
  p_active_us bigint, p_reps integer, p_hold_us bigint
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  caller uuid := auth.uid();
  saved public.core_sessions%rowtype;
begin
  if caller is null or p_owner is distinct from caller then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  -- The table constraint checks the result itself.
  if p_id is null or p_exercise is null or p_rules is null
      or p_source is distinct from 'camera'
      or p_started_at is null or p_ended_at is null
      or not pg_catalog.isfinite(p_started_at) or not pg_catalog.isfinite(p_ended_at)
      or p_ended_at > pg_catalog.now() + interval '5 minutes'
      or p_active_us is null or p_reps is null or p_hold_us is null then
    raise exception 'Invalid session' using errcode = '22023';
  end if;

  insert into public.core_sessions
      (id, user_id, exercise_type, rules_version, started_at, completed_at,
       active_duration_us, reps, hold_duration_us)
    values (p_id, caller, p_exercise, p_rules, p_started_at, p_ended_at,
       p_active_us, p_reps, p_hold_us)
    on conflict (id) do nothing;

  select * into saved from public.core_sessions where id = p_id;
  if saved.user_id is distinct from caller
      or saved.exercise_type is distinct from p_exercise
      or saved.rules_version is distinct from p_rules
      or saved.started_at is distinct from p_started_at
      or saved.completed_at is distinct from p_ended_at
      or saved.active_duration_us is distinct from p_active_us
      or saved.reps is distinct from p_reps
      or saved.hold_duration_us is distinct from p_hold_us then
    raise exception 'Session identity conflict' using errcode = '22023';
  end if;
  return pg_catalog.jsonb_build_object('session_id', saved.id, 'status', 'stored');
end;
$$;

-- Pages of 200 ordered by id: pass the last id received to get the next one.
create or replace function public.my_core_sessions_v1(p_after uuid default null)
returns table (
  id uuid, exercise_type text, rules_version text,
  started_at timestamptz, completed_at timestamptz,
  active_duration_us bigint, reps integer, hold_duration_us bigint
)
language sql stable security definer set search_path = '' as $$
  select s.id, s.exercise_type, s.rules_version, s.started_at, s.completed_at,
    s.active_duration_us, s.reps, s.hold_duration_us
  from public.core_sessions s
  where s.user_id = auth.uid() and (p_after is null or s.id > p_after)
  order by s.id
  limit 200;
$$;

revoke all on function public.submit_core_session_v1(
  uuid, uuid, text, text, text, timestamptz, timestamptz, bigint, integer, bigint)
  from public, anon, authenticated;
grant execute on function public.submit_core_session_v1(
  uuid, uuid, text, text, text, timestamptz, timestamptz, bigint, integer, bigint)
  to authenticated;
revoke all on function public.my_core_sessions_v1(uuid) from public, anon, authenticated;
grant execute on function public.my_core_sessions_v1(uuid) to authenticated;

commit;
