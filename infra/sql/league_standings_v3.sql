-- Apply after league_standings_v2.sql and core_sessions_v1.sql.
-- Adds each member's core total to the standings: crunch reps plus whole
-- seconds of plank, over their whole history, like Mi progreso. Only the sum
-- is shared with the league. core_sessions stays private and never scores.
-- v2 is left as it is for apps already installed.
begin;

create or replace function public.league_standings_v3(p_league uuid)
returns table (
  user_id uuid, weekly_points bigint, joined_at timestamptz, users jsonb,
  "position" bigint, leg_reps bigint, chest_arm_reps bigint,
  last_session jsonb, daily_award jsonb, core_total bigint
)
language sql stable security definer set search_path = '' as $$
  -- v2 returns no rows unless the caller belongs to the league.
  select v.user_id, v.weekly_points, v.joined_at, v.users, v.position,
    v.leg_reps, v.chest_arm_reps, v.last_session, v.daily_award,
    coalesce((
      select sum(case when c.exercise_type = 'plancha'
        then c.hold_duration_us / 1000000 else c.reps end)
      from public.core_sessions c where c.user_id = v.user_id
    ), 0)::bigint
  from public.league_standings_v2(p_league) v
  order by v.weekly_points desc, v.joined_at, v.user_id;
$$;

revoke all on function public.league_standings_v3(uuid) from public, anon, authenticated;
grant execute on function public.league_standings_v3(uuid) to authenticated;

-- PostgREST must learn the new function before apps can call it.
notify pgrst, 'reload schema';

commit;
