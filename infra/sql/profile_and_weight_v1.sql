begin;

create or replace function public.sync_rivalfit_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.users
  set display_name = case
        when new.raw_user_meta_data->>'display_name' is distinct from old.raw_user_meta_data->>'display_name'
        then left(nullif(trim(new.raw_user_meta_data->>'display_name'), ''), 50)
        else display_name end,
      alias = case
        when new.raw_user_meta_data->>'alias' is distinct from old.raw_user_meta_data->>'alias'
         and new.raw_user_meta_data->>'alias' ~ '^[a-z0-9_]{3,30}$'
        then new.raw_user_meta_data->>'alias' else alias end,
      photo_url = case
        when new.raw_user_meta_data->>'avatar_url' is distinct from old.raw_user_meta_data->>'avatar_url'
        then nullif(new.raw_user_meta_data->>'avatar_url', '') else photo_url end
  where id = new.id;
  return new;
end;
$$;
revoke all on function public.sync_rivalfit_profile() from public, anon, authenticated;

drop trigger if exists rivalfit_profile_updated on auth.users;
create trigger rivalfit_profile_updated
after update of raw_user_meta_data on auth.users
for each row
when (old.raw_user_meta_data is distinct from new.raw_user_meta_data)
execute function public.sync_rivalfit_profile();

-- Bring identity changes saved by existing app installs into the league.
update public.users as profile
set photo_url = coalesce(nullif(account.raw_user_meta_data->>'avatar_url', ''), profile.photo_url),
    alias = case when account.raw_user_meta_data->>'alias' ~ '^[a-z0-9_]{3,30}$'
      then account.raw_user_meta_data->>'alias' else profile.alias end
from auth.users as account
where profile.id = account.id
  and ((nullif(account.raw_user_meta_data->>'avatar_url', '') is not null
        and profile.photo_url is distinct from account.raw_user_meta_data->>'avatar_url')
       or (account.raw_user_meta_data->>'alias' ~ '^[a-z0-9_]{3,30}$'
           and profile.alias is distinct from account.raw_user_meta_data->>'alias'));

create table if not exists public.weight_entries (
  user_id uuid not null references auth.users(id) on delete cascade,
  measured_on date not null,
  weight_kg numeric(6, 2) not null check (weight_kg > 0 and weight_kg <= 999),
  primary key (user_id, measured_on)
);
alter table public.weight_entries enable row level security;
revoke all on public.weight_entries from public, anon, authenticated;
drop policy if exists weight_entries_own on public.weight_entries;
create policy weight_entries_own on public.weight_entries
for all to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create or replace function public.my_weight_entries(p_before date default null)
returns table(measured_on date, weight_kg numeric)
language sql stable security definer set search_path = ''
as $$
  select entry.measured_on, entry.weight_kg
  from public.weight_entries entry
  where entry.user_id = auth.uid()
    and (p_before is null or entry.measured_on < p_before)
  order by entry.measured_on desc
  limit 200;
$$;

create or replace function public.save_my_weight(p_day date, p_kg numeric)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  owner_id uuid := auth.uid();
begin
  if owner_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  insert into public.weight_entries(user_id, measured_on, weight_kg)
  values (owner_id, p_day, p_kg)
  on conflict (user_id, measured_on) do update set weight_kg = excluded.weight_kg;
end;
$$;

revoke all on function public.my_weight_entries(date) from public, anon, authenticated;
revoke all on function public.save_my_weight(date, numeric) from public, anon, authenticated;
grant execute on function public.my_weight_entries(date) to authenticated;
grant execute on function public.save_my_weight(date, numeric) to authenticated;

create or replace function public.rivalfit_account_objects(p_user_id uuid)
returns table(bucket text, name text)
language sql stable security definer set search_path = ''
as $$
  select object.bucket_id, object.name
  from storage.objects object
  where coalesce(to_jsonb(object)->>'owner_id', to_jsonb(object)->>'owner') = p_user_id::text
     or (object.bucket_id = 'avatars'
         and split_part(object.name, '/', 1) = 'public'
         and split_part(object.name, '/', 2) = p_user_id::text)
  order by object.bucket_id, object.name
  limit 100;
$$;

create or replace function public.rivalfit_delete_account(p_user_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if exists(select 1 from public.rivalfit_account_objects(p_user_id)) then
    raise exception 'Account still owns storage objects';
  end if;

  -- Keep shared leagues; a league without another member is removed by FK cascade.
  with successor as (
    select distinct on (member.league_id) member.league_id, member.user_id
    from public.league_members member
    join public.leagues league on league.id = member.league_id
    where league.owner_id = p_user_id and member.user_id <> p_user_id
    order by member.league_id, member.joined_at, member.user_id
  )
  update public.leagues league set owner_id = successor.user_id
  from successor where league.id = successor.league_id and league.owner_id = p_user_id;

  delete from auth.users where id = p_user_id;
end;
$$;

revoke all on function public.rivalfit_account_objects(uuid) from public, anon, authenticated;
revoke all on function public.rivalfit_delete_account(uuid) from public, anon, authenticated;
grant execute on function public.rivalfit_account_objects(uuid) to service_role;
grant execute on function public.rivalfit_delete_account(uuid) to service_role;

commit;
