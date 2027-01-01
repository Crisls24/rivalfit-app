-- Apply after league_standings_v3.sql and after the file that creates
-- rivalfit_push.scored_activities. That view is the only place that knows how
-- many points each activity gives, so the league and this ranking agree.
begin;

do $$
begin
  if to_regclass('rivalfit_push.scored_activities') is null then
    raise exception 'Missing rivalfit_push.scored_activities: apply the scoring migration first';
  end if;
end;
$$;

-- Strangers see this ranking, so nobody appears until they say yes. No row
-- means the person has not answered yet.
create table if not exists public.global_ranking_choices (
  user_id uuid primary key references public.users(id) on delete cascade,
  visible boolean not null,
  updated_at timestamptz not null default statement_timestamp()
);
-- Clients only reach the table through the functions below.
alter table public.global_ranking_choices enable row level security;
revoke all on public.global_ranking_choices from public, anon, authenticated;

create or replace function public.set_global_ranking_visible_v1(p_visible boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_visible is null then
    raise exception 'Invalid choice' using errcode = '22023';
  end if;
  insert into public.global_ranking_choices as c (user_id, visible)
    values (auth.uid(), p_visible)
    on conflict (user_id) do update
      set visible = excluded.visible, updated_at = statement_timestamp();
end;
$$;

-- Returns the caller's choice, the top 100, the caller's own place and the
-- person right above. Others are only an alias, a photo, a rank and points:
-- never an id, a name or an exact lifetime total.
create or replace function public.global_weekly_ranking_v1()
returns jsonb language sql stable security definer set search_path = '' as $$
  with week as (
    select date_trunc('week', statement_timestamp() at time zone 'America/Mexico_City') as local_start
  ), bounds as (
    select local_start, local_start at time zone 'America/Mexico_City' as start_at,
      (local_start + interval '1 week') at time zone 'America/Mexico_City' as end_at
    from week
  ), people as (
    select u.id, btrim(u.alias) as alias, u.photo_url
    from public.global_ranking_choices c join public.users u on u.id = c.user_id
    where auth.uid() is not null and c.visible and btrim(u.alias) <> ''
  ), scores as (
    -- The same conditions the league asks for before counting a set.
    select p.id, sum(a.points)::bigint as points
    from people p
    join rivalfit_push.scored_activities a on a.user_id = p.id
    cross join bounds b
    where a.completed_at >= b.start_at and a.completed_at < b.end_at
      and a.received_at >= b.start_at and a.received_at < b.end_at
      and a.completed_at <= a.received_at
      and a.started_at >= b.start_at
    group by p.id
    having sum(a.points) > 0
  ), ranked as materialized (
    select s.id, s.points, rank() over (order by s.points desc) as place,
      row_number() over (order by s.points desc, p.alias, s.id) as line,
      p.alias, p.photo_url
    from scores s join people p using (id)
  ), me as (
    select * from ranked where id = auth.uid()
  ), above as (
    select r.* from ranked r join me on r.points > me.points
    order by r.points, r.line limit 1
  ), listed as (
    select r.*, (
      -- Where each global rank starts, as in rank_tiers.dart.
      select max(t.reps) from unnest(array[
        0, 50, 200, 500, 1000, 2000, 5000, 10000, 20000, 35000, 60000, 100000
      ]) as t(reps)
      where t.reps <= coalesce((
        select sum(s.verified_reps) from public.sessions s
        where s.user_id = r.id
          and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
      ), 0)
    ) as rank_from
    from ranked r
    where r.line <= 100 or r.id = auth.uid()
  )
  select case when auth.uid() is null then null else jsonb_build_object(
    'visible', (select c.visible from public.global_ranking_choices c where c.user_id = auth.uid()),
    'alias', (select nullif(btrim(u.alias), '') from public.users u where u.id = auth.uid()),
    'top', coalesce((
      select jsonb_agg(jsonb_build_object(
        'place', l.place, 'alias', l.alias, 'photo_url', l.photo_url,
        'rank_from', l.rank_from, 'points', l.points, 'me', l.id = auth.uid()
      ) order by l.line)
      from listed l where l.line <= 100
    ), '[]'::jsonb),
    'me', (
      select jsonb_build_object(
        'place', l.place, 'alias', l.alias, 'photo_url', l.photo_url,
        'rank_from', l.rank_from, 'points', l.points, 'me', true)
      from listed l where l.id = auth.uid()
    ),
    'above', (select jsonb_build_object('alias', a.alias, 'points', a.points) from above a)
  ) end;
$$;

revoke all on function public.set_global_ranking_visible_v1(boolean) from public, anon, authenticated;
grant execute on function public.set_global_ranking_visible_v1(boolean) to authenticated;
revoke all on function public.global_weekly_ranking_v1() from public, anon, authenticated;
grant execute on function public.global_weekly_ranking_v1() to authenticated;

-- PostgREST must learn the new functions before apps can call them.
notify pgrst, 'reload schema';

commit;
