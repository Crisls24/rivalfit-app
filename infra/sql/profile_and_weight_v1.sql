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

commit;
