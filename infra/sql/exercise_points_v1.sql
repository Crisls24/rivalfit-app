-- Points per exercise for the league: squat 2, push-up 2, crunch 1 and plank 1
-- every 3 seconds. Crunches and planks give at most 100 points a day together.
--
-- Apply after league_standings_v3.sql, core_sessions_v1.sql and the backend's
-- rivalfit_push migrations. Applying it changes no score: until
-- exercise_points_start.sql sets a start, every rep of squat and push-up is
-- still worth 1 point and crunches and planks none.
--
-- The functions replaced here are the live ones of 2026-12-31 with only their
-- source of points changed, so apps already installed keep working.
begin;

-- One row at most: the Monday the new values begin. Deleting it goes back.
create table if not exists rivalfit_push.points_start (
  only_row boolean primary key default true check (only_row),
  starts_on date not null check (extract(isodow from starts_on) = 1)
);
revoke all on rivalfit_push.points_start from public, anon, authenticated;
alter table rivalfit_push.points_start enable row level security;

-- Which league a set counted for, and when it arrived, like public.sessions.
alter table public.core_sessions
  add column if not exists league_id uuid references public.leagues(id) on delete set null,
  add column if not exists league_received_at timestamptz not null default statement_timestamp();
create index if not exists core_sessions_league_time
  on public.core_sessions (league_id, completed_at desc);

-- The only place that knows the values and the cap. One row per scored set,
-- also for people in no league (league_id is null).
create or replace view rivalfit_push.scored_activities as
  with starts as (
    select coalesce(
      (select starts_on::timestamp at time zone 'America/Mexico_City'
       from rivalfit_push.points_start), 'infinity'::timestamptz) as at
  ), core as (
    select c.*,
      (c.completed_at at time zone 'America/Mexico_City')::date as day,
      case when c.exercise_type = 'abdominales' then c.reps else 0 end as crunches,
      case when c.exercise_type = 'plancha' then c.hold_duration_us else 0 end as hold_us
    from public.core_sessions c cross join starts
    where c.completed_at >= starts.at
      -- The same limits that decide a league: on time and in its own week.
      and c.completed_at <= c.league_received_at
      and date_trunc('week', c.started_at at time zone 'America/Mexico_City')
        = date_trunc('week', c.league_received_at at time zone 'America/Mexico_City')
      -- The counter needs 0.4 s for a crunch.
      and (c.exercise_type <> 'abdominales'
        or c.active_duration_us >= c.reps::bigint * 400000)
  ), through as (
    -- Points of the day up to and including each set, in order of arrival: the
    -- cap holds and seconds left over from one plank count with the next.
    select core.*, least(100, sum(crunches) over so_far
      + floor(sum(hold_us) over so_far / 3000000))::bigint as total
    from core
    window so_far as (partition by user_id, day
      order by league_received_at, id rows unbounded preceding)
  )
  select s.id as source_id, s.user_id, s.league_id, s.started_at, s.completed_at,
    s.league_received_at as received_at,
    s.verified_reps::bigint * case when s.completed_at >= starts.at then 2 else 1 end as points,
    s.verified_reps::bigint as reps
  from public.sessions s cross join starts
  where s.verified_reps > 0
    and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
  union all
  select t.id, t.user_id, t.league_id, t.started_at, t.completed_at,
    t.league_received_at,
    t.total - lag(t.total, 1, 0::bigint) over (
      partition by t.user_id, t.day order by t.league_received_at, t.id),
    t.crunches::bigint
  from through t;
revoke all on rivalfit_push.scored_activities from public, anon, authenticated;

-- The league rule, shared by both tables. It was inside the trigger below.
create or replace function rivalfit_push.training_league(
  p_user uuid, p_started_at timestamptz, p_completed_at timestamptz
) returns uuid
language plpgsql set search_path = '' as $$
declare
  candidate record;
  selected_league uuid;
  matches integer := 0;
  received_at timestamptz := statement_timestamp();
begin
  if p_completed_at > received_at or
      date_trunc('week', p_started_at at time zone 'America/Mexico_City')
      is distinct from date_trunc('week', received_at at time zone 'America/Mexico_City') then
    return null;
  end if;

  -- Lock eligible membership rows so a concurrent departure cannot change
  -- the attribution between this check and insertion of the session.
  for candidate in
    select m.league_id, m.scoring_since
    from public.league_members m
    where m.user_id = p_user
    order by m.league_id
    for share
  loop
    matches := matches + 1;
    if candidate.scoring_since <= p_started_at then
      selected_league := candidate.league_id;
    end if;
  end loop;

  return case when matches = 1 then selected_league end;
end;
$$;
revoke all on function rivalfit_push.training_league(uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.assign_training_league_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.is_supported_training_result_v1(new.exercise_type, new.rules_version) then
    new.league_id := rivalfit_push.training_league(
      new.user_id, new.started_at, new.completed_at);
  end if;
  return new;
end;
$function$;
create or replace function rivalfit_push.assign_core_league()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.league_received_at := statement_timestamp();
  new.league_id := rivalfit_push.training_league(
    new.user_id, new.started_at, new.completed_at);
  return new;
end;
$$;
revoke all on function rivalfit_push.assign_core_league() from public, anon, authenticated;
drop trigger if exists assign_core_league on public.core_sessions;
create trigger assign_core_league before insert on public.core_sessions
  for each row execute function rivalfit_push.assign_core_league();

CREATE OR REPLACE FUNCTION rivalfit_push.weekly_scores(p_league uuid, p_excluded_session uuid)
 RETURNS TABLE(league_id uuid, user_id uuid, weekly_points bigint, joined_at timestamp with time zone, users jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with week as (
    select date_trunc('week', statement_timestamp() at time zone 'America/Mexico_City') as start_at
  )
  select m.league_id, m.user_id, coalesce(sum(s.points), 0)::bigint, m.joined_at,
    jsonb_build_object('display_name', u.display_name, 'alias', u.alias, 'photo_url', u.photo_url)
  from public.league_members m
  join public.users u on u.id = m.user_id
  cross join week w
  left join rivalfit_push.scored_activities s on s.user_id = m.user_id and s.league_id = m.league_id
    and s.started_at >= m.scoring_since
    and s.completed_at >= (w.start_at at time zone 'America/Mexico_City')
    and s.completed_at < ((w.start_at + interval '1 week') at time zone 'America/Mexico_City')
    and s.source_id is distinct from p_excluded_session
  where m.league_id = p_league
  group by m.league_id, m.user_id, m.joined_at, u.display_name, u.alias, u.photo_url;
$function$;
CREATE OR REPLACE FUNCTION rivalfit_push.close_week(p_week date)
 RETURNS void
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  with closed as (
    insert into rivalfit_push.weekly_closures values (p_week)
    on conflict do nothing returning week_start
  ), scores as (
    select c.week_start, m.league_id, m.user_id, l.name, sum(s.points) as points
    from closed c
    join public.leagues l on true
    join public.league_members m on m.league_id = l.id
    join rivalfit_push.scored_activities s on s.league_id = m.league_id and s.user_id = m.user_id
      and s.completed_at >= (c.week_start::timestamp at time zone 'America/Mexico_City')
      and s.completed_at < ((c.week_start + 7)::timestamp at time zone 'America/Mexico_City')
      and s.received_at < ((c.week_start + 7)::timestamp at time zone 'America/Mexico_City')
      and s.started_at >= m.scoring_since
    group by c.week_start, m.league_id, m.user_id, l.name
    having sum(s.points) > 0
  )
  insert into rivalfit_push.weekly_results (week_start, league_id, user_id, league_name, position, points)
  select week_start, league_id, user_id, name, rank() over (partition by league_id order by points desc), points
  from scores;
$function$;
CREATE OR REPLACE FUNCTION rivalfit_push.run_scheduled(p_now timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  local_now timestamp := p_now at time zone 'America/Mexico_City';
  today date := local_now::date;
  current_week date := date_trunc('week', local_now)::date;
  notice record;
begin
  if not pg_try_advisory_xact_lock(194921, 0) then return; end if;

  if today = current_week then
    perform rivalfit_push.close_week(current_week - 7);
    if local_now::time >= time '09:00' then
      perform rivalfit_push.enqueue_notice(
        r.user_id, r.league_id, 'weekly_result', '🏆 Así cerraste la semana',
        format('Terminaste %s.º con %s puntos en %s.', r.position, r.points, r.league_name),
        today, ((today + 1)::timestamp at time zone 'America/Mexico_City'),
        format('weekly_result/%s/%s/%s', r.week_start, r.league_id, r.user_id))
      from rivalfit_push.weekly_results r
      where r.week_start = current_week - 7;
    end if;
  end if;

  if local_now::time >= time '16:30' and local_now::time < time '20:00' then
    perform rivalfit_push.enqueue_notice(
      d.user_id, null, 'routine', '⏱️ ¿A qué hora empiezas tu rutina de hoy?',
      'Tu próxima sesión te espera en Entrenar.', today,
      ((today + time '20:00') at time zone 'America/Mexico_City'),
      format('routine/%s/%s', today, d.user_id))
    from (select distinct user_id from rivalfit_push.devices) d
    where not rivalfit_push.trained_on(d.user_id, today);
  end if;

  if not (
    extract(isodow from local_now) = 7 and local_now::time >= time '17:00'
  ) then return; end if;

  for notice in
    with scores as (
      select m.league_id, m.user_id, l.name, sum(s.points) as points
      from public.league_members m join public.leagues l on l.id = m.league_id
      join rivalfit_push.scored_activities s on s.league_id = m.league_id and s.user_id = m.user_id
        and s.started_at >= m.scoring_since
        and s.completed_at >= (current_week::timestamp at time zone 'America/Mexico_City')
        and s.completed_at <= p_now and s.received_at <= p_now
      group by m.league_id, m.user_id, l.name
      having sum(s.points) > 0
    ), ranked as (
      select *, rank() over (partition by league_id order by points desc) as place
      from scores
    ), groups as (
      select distinct league_id, points, place from ranked
    ), gaps as (
      select *, lag(points) over ordering - points as gap,
        lag(place) over ordering as target_place
      from groups
      window ordering as (partition by league_id order by points desc)
    )
    select r.*, g.gap, g.target_place
    from ranked r join gaps g using (league_id, points)
    where g.gap between 1 and 15 and not exists (
      select 1 from rivalfit_push.notifications n
      where n.event = 'overtaken' and n.league_id = r.league_id
        and n.recipient_user_id = r.user_id and n.local_day = today
        and exists (
          select 1 from rivalfit_push.deliveries d
          where d.notification_id = n.id and d.status = 'sent'
        )
    )
  loop
    perform rivalfit_push.enqueue_notice(
      notice.user_id, notice.league_id,
      'near_close',
      case when notice.target_place <= 3 then '⚡ Tienes el podio cerca' else '⚡ El siguiente puesto está cerca' end,
      format('Te faltan %s puntos para empatar el %s.º lugar en %s.', notice.gap, notice.target_place, notice.name),
      today,
      ((current_week + 7)::timestamp at time zone 'America/Mexico_City'),
      format('near_close/%s/%s/%s', current_week, notice.league_id, notice.user_id)
    );
  end loop;
end;
$function$;
CREATE OR REPLACE FUNCTION rivalfit_push.notify_overtaken()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  today date := (statement_timestamp() at time zone 'America/Mexico_City')::date;
begin
  -- A failed notice must never undo the saved set.
  begin
  -- Process crossings in commit order for a league. Read both snapshots in
  -- the same query after taking the lock, omitting this session for "before".
  perform pg_advisory_xact_lock(194920, hashtext(new.league_id::text));

  with previous as materialized (
    select user_id, weekly_points, rank() over (order by weekly_points desc) as place
    from rivalfit_push.weekly_scores(new.league_id, new.id)
  ), current as materialized (
    select user_id, weekly_points, rank() over (order by weekly_points desc) as place, users
    from rivalfit_push.weekly_scores(new.league_id, null)
  ), crossed as (
    select after_member.user_id, after_member.place,
      (select max(weekly_points) from current) - after_member.weekly_points as gap,
      coalesce(nullif(after_actor.users->>'display_name', ''), after_actor.users->>'alias', 'Un rival') as actor,
      (select name from public.leagues where id = new.league_id) as league_name,
      case
        when before_member.place = 1 then '👑 %s te quitó el liderato'
        when before_member.place <= 3 and after_member.place > 3 then '⚡ %s te dejó fuera del podio'
        else '⚡ %s te superó'
      end as title
    from previous before_member
    join current after_member using (user_id)
    join previous before_actor on before_actor.user_id = new.user_id
    join current after_actor on after_actor.user_id = new.user_id
    where before_member.weekly_points >= before_actor.weekly_points
      and after_member.weekly_points < after_actor.weekly_points
      and after_member.place > before_member.place
      and exists (select 1 from rivalfit_push.devices d where d.user_id = after_member.user_id)
  ), queued as (
    insert into rivalfit_push.notifications (
      recipient_user_id, league_id, event, title, body, expires_at, source_session_id, local_day
    )
    select user_id, new.league_id, 'overtaken', format(title, actor),
      format('Quedaste %s.º en %s, a %s puntos de la cima.', place, league_name, gap),
      least(clock_timestamp() + interval '1 hour',
        (today + 1)::timestamp at time zone 'America/Mexico_City'),
      new.id, today
    from crossed
    on conflict do nothing
    returning id, recipient_user_id
  )
  insert into rivalfit_push.deliveries (notification_id, installation_id, binding_id)
  select q.id, d.installation_id, d.binding_id
  from queued q join rivalfit_push.devices d on d.user_id = q.recipient_user_id;

  exception when others then
    raise warning 'overtaken notice failed: % %', sqlstate, sqlerrm;
  end;

  return null;
end;
$function$;
CREATE OR REPLACE FUNCTION public.league_standings_v2(p_league uuid)
 RETURNS TABLE(user_id uuid, weekly_points bigint, joined_at timestamp with time zone, users jsonb, "position" bigint, leg_reps bigint, chest_arm_reps bigint, last_session jsonb, daily_award jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with roster as materialized (
    select r.*, rank() over (order by r.weekly_points desc) as position
    from public.league_weekly_ranking_v1(p_league) r
    where public.is_league_member(p_league)
  ), clock as (
    select (statement_timestamp() at time zone 'America/Mexico_City')::date as today
  ), accepted as (
    select s.*, (s.completed_at at time zone 'America/Mexico_City')::date as day
    from public.sessions s
    where s.league_id = p_league and exists (select 1 from roster)
      and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
      and s.verified_reps > 0
  ), daily_totals as (
    -- Points decide the day. The reps are only shown, so planks add none.
    select a.day, a.user_id, sum(a.points) as points, sum(a.reps) as reps
    from (
      select p.*, (p.completed_at at time zone 'America/Mexico_City')::date as day
      from rivalfit_push.scored_activities p
      where p.league_id = p_league and p.points > 0 and exists (select 1 from roster)
    ) a cross join clock c
    where a.day between c.today - 1 and c.today
      and a.received_at < ((a.day + 1)::timestamp at time zone 'America/Mexico_City')
    group by a.day, a.user_id
  ), contenders as (
    select d.*, rank() over (partition by day order by points desc) as place,
      count(*) over (partition by day, points) as tied
    from daily_totals d
  ), award as (
    select w.user_id, jsonb_build_object('day', w.day, 'reps', w.reps, 'points', w.points,
      'closed', w.day < c.today) as result
    from contenders w join roster r using (user_id) cross join clock c
    where w.place = 1 and w.tied = 1
    order by w.day desc limit 1
  ), shared as (
    select a.* from accepted a join public.league_members m
      on m.league_id = p_league and m.user_id = a.user_id
      and a.started_at >= m.scoring_since
  ), totals as (
    select s.user_id, sum(s.verified_reps) filter (where s.exercise_type = 'sentadillas') as legs,
      sum(s.verified_reps) filter (where s.exercise_type = 'lagartijas') as arms
    from shared s group by s.user_id
  ), latest as (
    select distinct on (s.user_id) s.user_id, jsonb_build_object(
      'exercise', s.exercise_type, 'reps', s.verified_reps, 'ended_at', s.completed_at
    ) as session from shared s order by s.user_id, s.completed_at desc, s.id
  )
  select r.user_id, r.weekly_points, r.joined_at, r.users, r.position,
    coalesce(t.legs, 0), coalesce(t.arms, 0), l.session, a.result
  from roster r left join totals t using (user_id)
  left join latest l using (user_id) left join award a using (user_id)
  order by r.weekly_points desc, r.joined_at, r.user_id;
$function$;

drop trigger if exists rivalfit_push_overtaken on public.core_sessions;
create trigger rivalfit_push_overtaken after insert on public.core_sessions
  for each row when (new.league_id is not null)
  execute function rivalfit_push.notify_overtaken();

-- What the app shows after a set: its points in the league, or 0.
create or replace function public.my_session_points_v1(p_id uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce((
    select sum(a.points)::bigint from rivalfit_push.scored_activities a
    where a.source_id = p_id and a.user_id = auth.uid() and a.league_id is not null
  ), 0);
$$;
revoke all on function public.my_session_points_v1(uuid) from public, anon, authenticated;
grant execute on function public.my_session_points_v1(uuid) to authenticated;

-- Whether the new values are in force, so the app never announces them early.
create or replace function public.exercise_points_active_v1()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from rivalfit_push.points_start
    where statement_timestamp() >= starts_on::timestamp at time zone 'America/Mexico_City'
  );
$$;
revoke all on function public.exercise_points_active_v1() from public, anon, authenticated;
grant execute on function public.exercise_points_active_v1() to authenticated;

notify pgrst, 'reload schema';

commit;
