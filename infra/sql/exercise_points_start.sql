-- Starts the values of exercise_points_v1.sql next Monday at 00:00, Mexico City.
-- Run it once the app version that explains them is published.
-- Running it again before that Monday changes nothing. To go back to 1 point
-- per squat and push-up: delete from rivalfit_push.points_start;
insert into rivalfit_push.points_start (starts_on)
values ((date_trunc('week', statement_timestamp() at time zone 'America/Mexico_City'))::date + 7)
on conflict do nothing
returning starts_on;
