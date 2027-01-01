-- The app is now called Retaly: only the text of this error changes.
-- Apply after several_leagues_v1.sql. Internal names stay as they are.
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
    raise exception 'Ya estás en una liga. Actualiza Retaly para estar en varias.'
      using errcode = 'RF001';
  end if;
  return new;
end;
$$;
revoke all on function rivalfit_push.limit_user_leagues() from public, anon, authenticated;
