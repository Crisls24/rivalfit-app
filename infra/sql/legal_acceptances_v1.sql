-- Keeps a record of who agreed to what, in which version of the legal texts,
-- and when by the server's clock: the Terms and the Privacy Notice (legal), and
-- keeping weight and height (health). The app saves the versions in the account
-- (raw_user_meta_data.legal_version and health_version); this copies each
-- change to a table that no account can read or edit. The app also works without it.
-- It does not depend on other files and can be applied more than once.
-- The record goes away with the account.
-- Undo: drop trigger rivalfit_legal_accepted on auth.users;
--       drop function public.record_legal_acceptance();
--       drop table public.legal_acceptances;
begin;

create table if not exists public.legal_acceptances (
  user_id uuid not null references auth.users(id) on delete cascade,
  permission text not null check (permission in ('legal', 'health')),
  version text not null,
  accepted_at timestamptz not null default statement_timestamp(),
  primary key (user_id, permission, version)
);
alter table public.legal_acceptances enable row level security;
revoke all on public.legal_acceptances from public, anon, authenticated;

create or replace function public.record_legal_acceptance()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.legal_acceptances (user_id, permission, version)
    select new.id, kind, new.raw_user_meta_data->>(kind || '_version')
    from unnest(array['legal', 'health']) as kind
    -- People can write any text in their own metadata.
    where new.raw_user_meta_data->>(kind || '_version') ~ '^[A-Za-z0-9.-]{1,30}$'
    on conflict do nothing;
  return new;
end;
$$;
revoke all on function public.record_legal_acceptance() from public, anon, authenticated;

drop trigger if exists rivalfit_legal_accepted on auth.users;
create trigger rivalfit_legal_accepted
after insert or update of raw_user_meta_data on auth.users
for each row execute function public.record_legal_acceptance();

commit;
