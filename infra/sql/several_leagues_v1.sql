-- A person can be in up to 3 leagues, and each set counts in all of them.
-- The global ranking does not change: it counts each set once.
--
-- Apply after exercise_points_v1.sql, league_muscle_history_v1.sql and
-- league_standings_v4.sql. It changes no weekly score: it compares them before
-- and after, and undoes everything if one differs. If that happens because a
-- set arrived in between, apply it again.
--
-- Installed apps only know one league and stop opening it when there are two.
-- So what they call (join_league_by_code_v1 and direct inserts) still gives
-- one league, now with a clear error instead of a broken account. Several
-- leagues are only reached through the new functions at the end.
begin;

create temp table scores_before on commit drop as
  select w.league_id, w.user_id, w.weekly_points from public.leagues l
  cross join lateral rivalfit_push.weekly_scores(l.id, null) w;

-- The only place that knows which leagues a set counts in: every league the
-- person was already in when it started, if it arrived on time and in its own
-- week. Leaving a league takes the sets out, and joining again starts at 0.
create or replace view rivalfit_push.league_activities as
  select a.source_id, m.league_id, a.user_id, a.started_at, a.completed_at,
    a.received_at, a.points, a.reps
  from rivalfit_push.scored_activities a
  join public.league_members m on m.user_id = a.user_id
    and a.started_at >= m.scoring_since
  where a.completed_at <= a.received_at
    and date_trunc('week', a.started_at at time zone 'America/Mexico_City')
      = date_trunc('week', a.received_at at time zone 'America/Mexico_City');
revoke all on rivalfit_push.league_activities from public, anon, authenticated;

-- sessions.league_id and core_sessions.league_id keep one of those leagues, or
-- null when the set counts in none. Installed apps and the notice trigger use
-- it. With one league the result is the same as before.
create or replace function rivalfit_push.training_league(
  p_user uuid, p_started_at timestamptz, p_completed_at timestamptz
) returns uuid
language plpgsql set search_path = '' as $$
declare
  candidate record;
  selected_league uuid;
  received_at timestamptz := statement_timestamp();
begin
  if p_completed_at > received_at or
      date_trunc('week', p_started_at at time zone 'America/Mexico_City')
      is distinct from date_trunc('week', received_at at time zone 'America/Mexico_City') then
    return null;
  end if;

  -- Lock the membership rows so a concurrent departure cannot change the
  -- attribution between this check and insertion of the session.
  for candidate in
    select m.league_id, m.scoring_since
    from public.league_members m
    where m.user_id = p_user
    order by m.league_id
    for share
  loop
    if selected_league is null and candidate.scoring_since <= p_started_at then
      selected_league := candidate.league_id;
    end if;
  end loop;

  return selected_league;
end;
$$;

-- The arrival time now decides the leagues, so the server always sets it.
CREATE OR REPLACE FUNCTION public.assign_training_league_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.is_supported_training_result_v1(new.exercise_type, new.rules_version) then
    new.league_received_at := statement_timestamp();
    new.league_id := rivalfit_push.training_league(
      new.user_id, new.started_at, new.completed_at);
  end if;
  return new;
end;
$function$;

-- The functions below are the live ones with only their source of sets changed.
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
  left join rivalfit_push.league_activities s on s.user_id = m.user_id and s.league_id = m.league_id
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
    join rivalfit_push.league_activities s on s.league_id = m.league_id and s.user_id = m.user_id
      and s.completed_at >= (c.week_start::timestamp at time zone 'America/Mexico_City')
      and s.completed_at < ((c.week_start + 7)::timestamp at time zone 'America/Mexico_City')
      and s.received_at < ((c.week_start + 7)::timestamp at time zone 'America/Mexico_City')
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
      join rivalfit_push.league_activities s on s.league_id = m.league_id and s.user_id = m.user_id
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
  target uuid;
begin
  -- Every league the set counts in, always in the same order so two sets
  -- cannot block each other. A rival shared by several gets one notice per
  -- set: a unique index on the recipient and the set drops the rest.
  for target in
    select a.league_id from rivalfit_push.league_activities a
    where a.source_id = new.id and a.user_id = new.user_id order by a.league_id
  loop
  -- A failed notice must never undo the saved set.
  begin
  -- Process crossings in commit order for a league. Read both snapshots in
  -- the same query after taking the lock, omitting this session for "before".
  perform pg_advisory_xact_lock(194920, hashtext(target::text));

  with previous as materialized (
    select user_id, weekly_points, rank() over (order by weekly_points desc) as place
    from rivalfit_push.weekly_scores(target, new.id)
  ), current as materialized (
    select user_id, weekly_points, rank() over (order by weekly_points desc) as place, users
    from rivalfit_push.weekly_scores(target, null)
  ), crossed as (
    select after_member.user_id, after_member.place,
      (select max(weekly_points) from current) - after_member.weekly_points as gap,
      coalesce(nullif(after_actor.users->>'display_name', ''), after_actor.users->>'alias', 'Un rival') as actor,
      (select name from public.leagues where id = target) as league_name,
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
    select user_id, target, 'overtaken', format(title, actor),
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
  end loop;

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
  ), daily_totals as (
    -- Points decide the day. The reps are only shown, so planks add none.
    select a.day, a.user_id, sum(a.points) as points, sum(a.reps) as reps
    from (
      select p.*, (p.completed_at at time zone 'America/Mexico_City')::date as day
      from rivalfit_push.league_activities p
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
    select s.* from rivalfit_push.league_activities l
    join public.sessions s on s.id = l.source_id
    where l.league_id = p_league and exists (select 1 from roster)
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

do $$
begin
  if exists (
    (select * from scores_before except
      select w.league_id, w.user_id, w.weekly_points from public.leagues l
      cross join lateral rivalfit_push.weekly_scores(l.id, null) w)
    union all
    (select w.league_id, w.user_id, w.weekly_points from public.leagues l
      cross join lateral rivalfit_push.weekly_scores(l.id, null) w
      except select * from scores_before)
  ) then
    raise exception 'Weekly scores changed: nothing was applied';
  end if;
end;
$$;

-- The limit. To change it, replace only this function.
create or replace function public.max_leagues_v1()
returns integer language sql immutable set search_path = '' as $$ select 3 $$;
revoke all on function public.max_leagues_v1() from public, anon, authenticated;
grant execute on function public.max_leagues_v1() to authenticated;

-- rivalfit.several_leagues is only set inside the functions below, for their
-- own transaction. Everything else is an app that knows one league.
create or replace function rivalfit_push.limit_user_leagues()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  several boolean := coalesce(current_setting('rivalfit.several_leagues', true), '') = 'on';
  current_count integer;
begin
  -- Two joins of one person at the same time must not both pass.
  perform pg_advisory_xact_lock(194922, hashtext(new.user_id::text));
  -- Joining the same league again keeps its own error (23505).
  if exists (select 1 from public.league_members m
      where m.user_id = new.user_id and m.league_id = new.league_id) then
    return new;
  end if;
  select count(*) into current_count from public.league_members m
    where m.user_id = new.user_id;
  if several and current_count >= public.max_leagues_v1() then
    raise exception 'Ya estás en % ligas, que es el máximo. Para entrar a otra, sal de una.',
      current_count using errcode = 'RF003';
  elsif not several and current_count >= 1 then
    raise exception 'Ya estás en una liga. Actualiza RivalFit para estar en varias.'
      using errcode = 'RF001';
  end if;
  return new;
end;
$$;
revoke all on function rivalfit_push.limit_user_leagues() from public, anon, authenticated;
-- Triggers run by name: this one goes after trg_members_set_user.
drop trigger if exists trg_members_user_limit on public.league_members;
create trigger trg_members_user_limit before insert on public.league_members
  for each row execute function rivalfit_push.limit_user_leagues();

-- Returns no rows when the code does not exist, like v1.
create or replace function public.join_league_by_code_v2(p_code text)
returns setof public.leagues language plpgsql security definer set search_path = '' as $$
begin
  perform set_config('rivalfit.several_leagues', 'on', true);
  return query select * from public.join_league_by_code_v1(p_code);
  perform set_config('rivalfit.several_leagues', '', true);
end;
$$;

-- The code, the owner's membership and the capacity come from the same
-- triggers as before.
create or replace function public.create_league_v1(
  p_name text, p_emoji text, p_social_bet text default null
)
returns setof public.leagues language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if nullif(btrim(p_name), '') is null then
    raise exception 'Escribe un nombre para tu liga' using errcode = '22023';
  end if;
  perform set_config('rivalfit.several_leagues', 'on', true);
  return query insert into public.leagues (name, emoji, icon_text, social_bet, owner_id)
    values (btrim(p_name), coalesce(p_emoji, '🏆'), 'podium', p_social_bet, auth.uid())
    returning *;
  perform set_config('rivalfit.several_leagues', '', true);
end;
$$;

-- The caller's leagues with their place this week, oldest first.
create or replace function public.my_leagues_v1()
returns table (
  league jsonb, member_count bigint, weekly_points bigint, "position" bigint
) language sql stable security definer set search_path = '' as $$
  select to_jsonb(l), r.members, r.points, r.place
  from public.league_members m
  join public.leagues l on l.id = m.league_id
  cross join lateral (
    select w.user_id, w.weekly_points as points, count(*) over () as members,
      rank() over (order by w.weekly_points desc) as place
    from rivalfit_push.weekly_scores(m.league_id, null) w
  ) r
  where m.user_id = auth.uid() and r.user_id = m.user_id
  order by m.joined_at, l.id;
$$;

revoke all on function public.join_league_by_code_v2(text) from public, anon, authenticated;
grant execute on function public.join_league_by_code_v2(text) to authenticated;
revoke all on function public.create_league_v1(text, text, text) from public, anon, authenticated;
grant execute on function public.create_league_v1(text, text, text) to authenticated;
revoke all on function public.my_leagues_v1() from public, anon, authenticated;
grant execute on function public.my_leagues_v1() to authenticated;

-- PostgREST must learn the new functions before apps can call them.
notify pgrst, 'reload schema';

commit;
