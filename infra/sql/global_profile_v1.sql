-- Apply after global_weekly_ranking_v1.sql, core_sessions_v1.sql and
-- profile_and_weight_v1.sql.
-- Lets people open the profile of someone in the global ranking: the figure
-- they chose and the rank of each muscle group. Whoever agreed to appear before
-- this file agreed to less, so nobody shows a body until they say yes to it.
-- Undo: drop function public.global_profile_v1(text),
--   public.global_weekly_ranking_v2(),
--   public.set_global_ranking_visible_v2(boolean, boolean);
-- The column and set_global_ranking_visible_v1 can stay: they work without them.
begin;

-- Null until the person answers.
alter table public.global_ranking_choices add column if not exists shows_body boolean;

create or replace function public.set_global_ranking_visible_v2(
  p_visible boolean, p_shows_body boolean
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_visible is null or p_shows_body is null then
    raise exception 'Invalid choice' using errcode = '22023';
  end if;
  insert into public.global_ranking_choices as c (user_id, visible, shows_body)
    values (auth.uid(), p_visible, p_visible and p_shows_body)
    on conflict (user_id) do update set visible = excluded.visible,
      shows_body = excluded.shows_body, updated_at = statement_timestamp();
end;
$$;

-- Installed apps still call this one, whose text promises that nobody sees
-- more than the ranking. Their answer takes back any earlier yes to the body.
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
    on conflict (user_id) do update set visible = excluded.visible,
      shows_body = null, updated_at = statement_timestamp();
end;
$$;

-- The same ranking plus the caller's own answer about the body.
create or replace function public.global_weekly_ranking_v2()
returns jsonb language sql stable security definer set search_path = '' as $$
  select public.global_weekly_ranking_v1() || jsonb_build_object('shows_body', (
    select c.shows_body from public.global_ranking_choices c where c.user_id = auth.uid()
  ));
$$;

-- Null when nobody with that alias agreed to show it. Like the ranking, it
-- never gives an id, a name or an exact lifetime total: only where each muscle
-- rank starts, as in rank_tiers.dart.
create or replace function public.global_profile_v1(p_alias text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with person as (
    select u.id from public.users u
    join public.global_ranking_choices c on c.user_id = u.id
    where auth.uid() is not null and lower(u.alias) = lower(btrim(p_alias))
      and c.visible and c.shows_body
  ), totals as (
    select p.id,
      coalesce((
        select sum(s.verified_reps) from public.sessions s
        where s.user_id = p.id and s.exercise_type = 'sentadillas'
          and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
      ), 0) as legs,
      coalesce((
        select sum(s.verified_reps) from public.sessions s
        where s.user_id = p.id and s.exercise_type = 'lagartijas'
          and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
      ), 0) as chest_arms,
      -- Crunch reps plus whole seconds of plank, as in league_standings_v3.
      coalesce((
        select sum(case when k.exercise_type = 'plancha'
          then k.hold_duration_us / 1000000 else k.reps end)
        from public.core_sessions k where k.user_id = p.id
      ), 0) as core
    from person p
  ), ladder as (
    select t.reps from unnest(array[
      0, 1, 50, 200, 500, 1200, 2500, 5000, 10000, 20000, 40000
    ]) as t(reps)
  )
  select jsonb_build_object(
    -- People can write any text in their own metadata: share only known values.
    'figure', (
      select a.raw_user_meta_data->>'body_figure' from auth.users a
      where a.id = t.id and a.raw_user_meta_data->>'body_figure' in ('male', 'female')
    ),
    'legs_from', (select max(l.reps) from ladder l where l.reps <= t.legs),
    'chest_arms_from', (select max(l.reps) from ladder l where l.reps <= t.chest_arms),
    'core_from', (select max(l.reps) from ladder l where l.reps <= t.core)
  ) from totals t;
$$;

revoke all on function public.set_global_ranking_visible_v2(boolean, boolean) from public, anon, authenticated;
grant execute on function public.set_global_ranking_visible_v2(boolean, boolean) to authenticated;
revoke all on function public.set_global_ranking_visible_v1(boolean) from public, anon, authenticated;
grant execute on function public.set_global_ranking_visible_v1(boolean) to authenticated;
revoke all on function public.global_weekly_ranking_v2() from public, anon, authenticated;
grant execute on function public.global_weekly_ranking_v2() to authenticated;
revoke all on function public.global_profile_v1(text) from public, anon, authenticated;
grant execute on function public.global_profile_v1(text) to authenticated;

-- PostgREST must learn the new functions before apps can call them.
notify pgrst, 'reload schema';

commit;
