/// The app's own server.
const serverUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://fit-api.iscx.site',
);
