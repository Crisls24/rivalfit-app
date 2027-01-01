-- Apply after league_standings_v3.sql and exercise_points_v1.sql.
-- Legs and chest now add up the member's whole history, like the core total
-- and Mi progreso, instead of only the sets sent to this league. Points,
-- positions and the daily award do not change. v2 is left as it is.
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
    coalesce(t.legs, 0)::bigint, coalesce(t.arms, 0)::bigint,
    v.last_session, v.daily_award,
    coalesce((
      select sum(case when c.exercise_type = 'plancha'
        then c.hold_duration_us / 1000000 else c.reps end)
      from public.core_sessions c where c.user_id = v.user_id
    ), 0)::bigint
  from public.league_standings_v2(p_league) v
  left join lateral (
    select sum(s.verified_reps) filter (where s.exercise_type = 'sentadillas') as legs,
      sum(s.verified_reps) filter (where s.exercise_type = 'lagartijas') as arms
    from public.sessions s
    where s.user_id = v.user_id
      and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
  ) t on true
  order by v.weekly_points desc, v.joined_at, v.user_id;
$$;

revoke all on function public.league_standings_v3(uuid) from public, anon, authenticated;
grant execute on function public.league_standings_v3(uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
