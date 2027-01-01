-- Apply after global_profile_v1.sql.
-- Profiles in the global ranking now show what the person has done in each
-- exercise, over their whole history. The app asks for permission with a text
-- that says so. Before applying, check that no real account has
-- shows_body = true: they would have agreed before the reps were included.
-- No published app calls global_profile_v1, so it goes away.
-- Undo: drop function public.global_profile_v2(text), and run
--   global_profile_v1.sql again.
begin;

-- Null when nobody with that alias agreed to show it. It never gives an id, a
-- name or anything else from the account.
create or replace function public.global_profile_v2(p_alias text)
returns jsonb language sql stable security definer set search_path = '' as $$
  with person as (
    select u.id from public.users u
    join public.global_ranking_choices c on c.user_id = u.id
    where auth.uid() is not null and lower(u.alias) = lower(btrim(p_alias))
      and c.visible and c.shows_body
  )
  select jsonb_build_object(
    -- People can write any text in their own metadata: share only known values.
    'figure', (
      select a.raw_user_meta_data->>'body_figure' from auth.users a
      where a.id = p.id and a.raw_user_meta_data->>'body_figure' in ('male', 'female')
    ),
    'squats', r.squats, 'push_ups', r.push_ups,
    'crunches', k.crunches, 'plank_seconds', k.plank_seconds
  )
  from person p
  cross join lateral (
    select
      coalesce(sum(s.verified_reps) filter (where s.exercise_type = 'sentadillas'), 0) as squats,
      coalesce(sum(s.verified_reps) filter (where s.exercise_type = 'lagartijas'), 0) as push_ups
    from public.sessions s
    where s.user_id = p.id
      and public.is_supported_training_result_v1(s.exercise_type, s.rules_version)
  ) r
  cross join lateral (
    -- Whole seconds of each plank, as in league_standings_v3.
    select
      coalesce(sum(c.reps) filter (where c.exercise_type = 'abdominales'), 0) as crunches,
      coalesce(sum(c.hold_duration_us / 1000000)
        filter (where c.exercise_type = 'plancha'), 0) as plank_seconds
    from public.core_sessions c where c.user_id = p.id
  ) k;
$$;

revoke all on function public.global_profile_v2(text) from public, anon, authenticated;
grant execute on function public.global_profile_v2(text) to authenticated;

drop function if exists public.global_profile_v1(text);

-- PostgREST must learn the new function before apps can call it.
notify pgrst, 'reload schema';

commit;
