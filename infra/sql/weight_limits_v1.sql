-- Apply after profile_and_weight_v1.sql.
-- Same range the app accepts (lib/features/profile/domain/body_limits.dart).
-- NOT VALID: weights already saved outside the range are kept and still shown;
-- only new or edited ones are checked.
begin;

alter table public.weight_entries
  drop constraint if exists weight_entries_app_range;
alter table public.weight_entries
  add constraint weight_entries_app_range
  check (weight_kg between 30 and 300) not valid;

commit;
