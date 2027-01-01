-- Apply after league_standings_v3.sql. It also works with the v3 that
-- league_muscle_history_v1.sql redefines, before or after it.
-- Adds the muscle map figure each member chose, so the whole league sees it.
-- The figure is null until the person chooses one. Nothing else from the
-- account is shared. v3 is left as it is for apps already installed.
-- Undo: drop function public.league_standings_v4(uuid);
begin;

create or replace function public.league_standings_v4(p_league uuid)
returns table (
  user_id uuid, weekly_points bigint, joined_at timestamptz, users jsonb,
  "position" bigint, leg_reps bigint, chest_arm_reps bigint,
  last_session jsonb, daily_award jsonb, core_total bigint, body_figure text
)
language sql stable security definer set search_path = '' as $$
  -- v3 returns no rows unless the caller belongs to the league.
  select v.user_id, v.weekly_points, v.joined_at, v.users, v.position,
    v.leg_reps, v.chest_arm_reps, v.last_session, v.daily_award, v.core_total,
    -- People can write any text in their own metadata: share only known values.
    case when account.raw_user_meta_data->>'body_figure' in ('male', 'female')
      then account.raw_user_meta_data->>'body_figure' end
  from public.league_standings_v3(p_league) v
  left join auth.users account on account.id = v.user_id
  order by v.weekly_points desc, v.joined_at, v.user_id;
$$;

revoke all on function public.league_standings_v4(uuid) from public, anon, authenticated;
grant execute on function public.league_standings_v4(uuid) to authenticated;

-- PostgREST must learn the new function before apps can call it.
notify pgrst, 'reload schema';

commit;
