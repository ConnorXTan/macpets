-- Sign-in is email + 6-digit code only. The app never shows a password, but
-- Supabase Auth still has them: anyone could sign up someone else's address
-- with a password before they ever used the app, or plant one with a stolen
-- token, and sign in with it forever.
--   * A Custom Access Token hook refuses every token from a password sign-in
--     (config.toml: [auth.hook.custom_access_token]). Auth gives code users a
--     random password, so passwords can't be blocked at the table.
--   * The profile and Mochi are made once the email is confirmed (the code
--     was typed in), not when Auth first writes the user: asking for a code,
--     or a password sign-up, no longer makes an account
--     (config.toml: enable_confirmations = true).

-- ---------------------------------------------------------------------------
-- block_password_sessions: the Custom Access Token hook. Runs as
-- supabase_auth_admin before Auth issues any token, refreshes included (amr
-- keeps the session's original sign-in method).
-- ---------------------------------------------------------------------------

create function public.block_password_sessions(event jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  amr jsonb := event -> 'claims' -> 'amr';
begin
  if event ->> 'authentication_method' = 'password'
     or (jsonb_typeof(amr) = 'array'
         and exists (select 1 from jsonb_array_elements(amr) as a (entry)
                      where a.entry ->> 'method' = 'password')) then
    return jsonb_build_object('error', jsonb_build_object(
      'http_code', 403,
      'message', 'Sign in with the code from your email.'));
  end if;
  return event;
end;
$$;

-- Only Auth runs the hook; nobody can call it through the API.
grant usage on schema public to supabase_auth_admin;
revoke all on function public.block_password_sessions(jsonb) from public, anon, authenticated;
grant execute on function public.block_password_sessions(jsonb) to supabase_auth_admin;

-- ---------------------------------------------------------------------------
-- New account: profile (no username) + the default pet, Mochi, once the
-- email is confirmed. Users confirmed before this keep what they have.
-- ---------------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Confirming again (an email change) finds them already there.
  insert into public.profiles (id) values (new.id)
  on conflict (id) do nothing;
  insert into public.pets (owner_id, kind, name, species)
  values (new.id, 'default', 'Mochi', 'cat')
  on conflict (owner_id) where kind = 'default' do nothing;
  return new;
end;
$$;

drop trigger on_auth_user_created on auth.users;

create trigger on_auth_user_confirmed
  after insert or update of email_confirmed_at on auth.users
  for each row
  when (new.email_confirmed_at is not null)
  execute function public.handle_new_user();
