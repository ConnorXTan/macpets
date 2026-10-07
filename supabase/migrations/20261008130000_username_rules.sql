-- Username rules, like Roblox's: 3 to 20 lowercase letters and numbers
-- with at most one underscore, never first or last; nothing inappropriate
-- (swearing, sexual, hateful, extremist, drugs and alcohol, self-harm), no
-- phone numbers, and nothing that passes for the team. Checked whenever a
-- name is claimed, against a word list the owner can grow with plain SQL.
--
-- Names that get through can be reported from the app. Three different
-- people reporting the same name hold it off the global boards (the app's
-- "Everyone" and the website) until the owner reviews it with
-- private.moderate_username: 'remove' sends its owner back to pick a new
-- name (and nobody can take that one again), 'keep' lets it back on.
--
-- Errors: username_invalid, username_reserved, username_inappropriate,
-- username_private, cant_report_yourself, too_many_reports, user_not_found.

-- ---------------------------------------------------------------------------
-- The format: Roblox's underscore rule
-- ---------------------------------------------------------------------------

alter table public.profiles drop constraint profiles_username_format;
alter table public.profiles add constraint profiles_username_format check (
  username is null
  or (char_length(username::text) between 3 and 20
      and username::text ~ '^[a-z0-9]+(_[a-z0-9]+)?$')
);

-- Reported by three people: off the global boards until reviewed.
alter table public.profiles add column username_held boolean not null default false;
-- Removed by the owner: the app asks for a new name and says why. Claiming
-- one clears it.
alter table public.profiles add column username_removed boolean not null default false;

-- ---------------------------------------------------------------------------
-- The word list
-- ---------------------------------------------------------------------------

create table private.username_terms (
  term     text primary key check (term ~ '^[a-z0-9]{2,30}$'),
  -- 'contains': anywhere in the name; 'exact': only as the whole name
  kind     text not null check (kind in ('contains', 'exact')),
  category text not null check (category in
    ('profanity', 'sexual', 'hate', 'extremism', 'self_harm', 'drugs', 'staff', 'removed')),
  -- What the term is matched with. Each letter of a word may repeat
  -- (fuuuck); staff names and removed usernames match only as written, so
  -- 'mod' doesn't take 'mood'.
  pattern  text generated always as (
    case when category in ('staff', 'removed') then term
         else regexp_replace(term, '(.)', '\1+', 'g') end
  ) stored,
  added_at timestamptz not null default now()
);

-- Innocent words a blocked one hides in (scunthorpe, grape, cockatoo):
-- blanked out before 'contains' terms are looked for.
create table private.username_allowed (
  word text primary key check (word ~ '^[a-z0-9]{3,30}$')
);

revoke all on private.username_terms, private.username_allowed from public, anon, authenticated;

insert into private.username_terms (term, kind, category) values
  ('fuck', 'contains', 'profanity'),
  ('fuk', 'contains', 'profanity'),
  ('fck', 'contains', 'profanity'),
  ('phuck', 'contains', 'profanity'),
  ('shit', 'contains', 'profanity'),
  ('bitch', 'contains', 'profanity'),
  ('biatch', 'contains', 'profanity'),
  ('bastard', 'contains', 'profanity'),
  ('cunt', 'contains', 'profanity'),
  ('twat', 'contains', 'profanity'),
  ('wank', 'contains', 'profanity'),
  ('wanker', 'contains', 'profanity'),
  ('bollock', 'contains', 'profanity'),
  ('asshole', 'contains', 'profanity'),
  ('arsehole', 'contains', 'profanity'),
  ('dumbass', 'contains', 'profanity'),
  ('jackass', 'contains', 'profanity'),
  ('asshat', 'contains', 'profanity'),
  ('asswipe', 'contains', 'profanity'),
  ('dickhead', 'contains', 'profanity'),
  ('piss', 'contains', 'profanity'),
  ('goddamn', 'contains', 'profanity'),
  ('douche', 'contains', 'profanity'),
  ('butthole', 'contains', 'profanity'),
  ('motherf', 'contains', 'profanity'),
  ('ass', 'exact', 'profanity'),
  ('arse', 'exact', 'profanity'),
  ('prick', 'exact', 'profanity'),
  ('damn', 'exact', 'profanity'),
  ('crap', 'exact', 'profanity'),
  ('stfu', 'exact', 'profanity'),
  ('wtf', 'exact', 'profanity'),
  ('dick', 'exact', 'profanity'),
  ('porn', 'contains', 'sexual'),
  ('hentai', 'contains', 'sexual'),
  ('penis', 'contains', 'sexual'),
  ('vagina', 'contains', 'sexual'),
  ('boob', 'contains', 'sexual'),
  ('titties', 'contains', 'sexual'),
  ('titty', 'contains', 'sexual'),
  ('pussy', 'contains', 'sexual'),
  ('cock', 'contains', 'sexual'),
  ('dickpic', 'contains', 'sexual'),
  ('dildo', 'contains', 'sexual'),
  ('vibrator', 'contains', 'sexual'),
  ('blowjob', 'contains', 'sexual'),
  ('handjob', 'contains', 'sexual'),
  ('rimjob', 'contains', 'sexual'),
  ('deepthroat', 'contains', 'sexual'),
  ('orgasm', 'contains', 'sexual'),
  ('orgy', 'contains', 'sexual'),
  ('horny', 'contains', 'sexual'),
  ('sex', 'contains', 'sexual'),
  ('nude', 'contains', 'sexual'),
  ('naked', 'contains', 'sexual'),
  ('nsfw', 'contains', 'sexual'),
  ('milf', 'contains', 'sexual'),
  ('dilf', 'contains', 'sexual'),
  ('slut', 'contains', 'sexual'),
  ('whore', 'contains', 'sexual'),
  ('skank', 'contains', 'sexual'),
  ('cumshot', 'contains', 'sexual'),
  ('cumslut', 'contains', 'sexual'),
  ('jizz', 'contains', 'sexual'),
  ('rape', 'contains', 'sexual'),
  ('rapist', 'contains', 'sexual'),
  ('molest', 'contains', 'sexual'),
  ('pedo', 'contains', 'sexual'),
  ('paedo', 'contains', 'sexual'),
  ('incest', 'contains', 'sexual'),
  ('bestiality', 'contains', 'sexual'),
  ('zoophil', 'contains', 'sexual'),
  ('onlyfans', 'contains', 'sexual'),
  ('masturbat', 'contains', 'sexual'),
  ('erotic', 'contains', 'sexual'),
  ('fetish', 'contains', 'sexual'),
  ('bdsm', 'contains', 'sexual'),
  ('bondage', 'contains', 'sexual'),
  ('boner', 'contains', 'sexual'),
  ('creampie', 'contains', 'sexual'),
  ('gangbang', 'contains', 'sexual'),
  ('hooker', 'contains', 'sexual'),
  ('condom', 'contains', 'sexual'),
  ('clit', 'contains', 'sexual'),
  ('testicle', 'contains', 'sexual'),
  ('scrotum', 'contains', 'sexual'),
  ('nipple', 'contains', 'sexual'),
  ('buttplug', 'contains', 'sexual'),
  ('tit', 'exact', 'sexual'),
  ('tits', 'exact', 'sexual'),
  ('cum', 'exact', 'sexual'),
  ('anal', 'exact', 'sexual'),
  ('anus', 'exact', 'sexual'),
  ('semen', 'exact', 'sexual'),
  ('hoe', 'exact', 'sexual'),
  ('thot', 'exact', 'sexual'),
  ('fap', 'exact', 'sexual'),
  ('xxx', 'exact', 'sexual'),
  ('nigg', 'contains', 'hate'),
  ('negro', 'contains', 'hate'),
  ('faggot', 'contains', 'hate'),
  ('fagot', 'contains', 'hate'),
  ('tranny', 'contains', 'hate'),
  ('retard', 'contains', 'hate'),
  ('wetback', 'contains', 'hate'),
  ('beaner', 'contains', 'hate'),
  ('towelhead', 'contains', 'hate'),
  ('raghead', 'contains', 'hate'),
  ('kkk', 'contains', 'hate'),
  ('whitepower', 'contains', 'hate'),
  ('whitepride', 'contains', 'hate'),
  ('hitler', 'contains', 'hate'),
  ('nazi', 'contains', 'hate'),
  ('siegheil', 'contains', 'hate'),
  ('gaschamber', 'contains', 'hate'),
  ('holocaust', 'contains', 'hate'),
  ('genocide', 'contains', 'hate'),
  ('mongoloid', 'contains', 'hate'),
  ('1488', 'contains', 'hate'),
  ('fag', 'exact', 'hate'),
  ('dyke', 'exact', 'hate'),
  ('spic', 'exact', 'hate'),
  ('chink', 'exact', 'hate'),
  ('gook', 'exact', 'hate'),
  ('kike', 'exact', 'hate'),
  ('coon', 'exact', 'hate'),
  ('paki', 'exact', 'hate'),
  ('jap', 'exact', 'hate'),
  ('spaz', 'exact', 'hate'),
  ('jihad', 'contains', 'extremism'),
  ('alqaeda', 'contains', 'extremism'),
  ('alqaida', 'contains', 'extremism'),
  ('taliban', 'contains', 'extremism'),
  ('schoolshoot', 'contains', 'extremism'),
  ('massshoot', 'contains', 'extremism'),
  ('isis', 'exact', 'extremism'),
  ('killyourself', 'contains', 'self_harm'),
  ('killurself', 'contains', 'self_harm'),
  ('suicide', 'contains', 'self_harm'),
  ('selfharm', 'contains', 'self_harm'),
  ('cutmyself', 'contains', 'self_harm'),
  ('wanttodie', 'contains', 'self_harm'),
  ('kys', 'exact', 'self_harm'),
  ('cocaine', 'contains', 'drugs'),
  ('heroin', 'contains', 'drugs'),
  ('methhead', 'contains', 'drugs'),
  ('crackhead', 'contains', 'drugs'),
  ('weed', 'contains', 'drugs'),
  ('marijuana', 'contains', 'drugs'),
  ('cannabis', 'contains', 'drugs'),
  ('mdma', 'contains', 'drugs'),
  ('fentanyl', 'contains', 'drugs'),
  ('xanax', 'contains', 'drugs'),
  ('ketamine', 'contains', 'drugs'),
  ('drunk', 'contains', 'drugs'),
  ('vodka', 'contains', 'drugs'),
  ('whiskey', 'contains', 'drugs'),
  ('whisky', 'contains', 'drugs'),
  ('tequila', 'contains', 'drugs'),
  ('blazeit', 'contains', 'drugs'),
  ('meth', 'exact', 'drugs'),
  ('stoner', 'exact', 'drugs'),
  ('lsd', 'exact', 'drugs'),
  ('beer', 'exact', 'drugs'),
  ('admin', 'contains', 'staff'),
  ('support', 'contains', 'staff'),
  ('official', 'contains', 'staff'),
  ('staff', 'contains', 'staff'),
  ('moderator', 'contains', 'staff'),
  ('macpet', 'contains', 'staff'),
  ('notchpet', 'contains', 'staff'),
  ('administrator', 'exact', 'staff'),
  ('root', 'exact', 'staff'),
  ('superuser', 'exact', 'staff'),
  ('sysadmin', 'exact', 'staff'),
  ('system', 'exact', 'staff'),
  ('help', 'exact', 'staff'),
  ('helpdesk', 'exact', 'staff'),
  ('contact', 'exact', 'staff'),
  ('info', 'exact', 'staff'),
  ('feedback', 'exact', 'staff'),
  ('team', 'exact', 'staff'),
  ('mod', 'exact', 'staff'),
  ('mods', 'exact', 'staff'),
  ('security', 'exact', 'staff'),
  ('abuse', 'exact', 'staff'),
  ('privacy', 'exact', 'staff'),
  ('legal', 'exact', 'staff'),
  ('billing', 'exact', 'staff'),
  ('payments', 'exact', 'staff'),
  ('store', 'exact', 'staff'),
  ('shop', 'exact', 'staff'),
  ('notch', 'exact', 'staff'),
  ('mochi', 'exact', 'staff'),
  ('mac', 'exact', 'staff'),
  ('macpets', 'exact', 'staff'),
  ('supabase', 'exact', 'staff'),
  ('api', 'exact', 'staff'),
  ('www', 'exact', 'staff'),
  ('mail', 'exact', 'staff'),
  ('email', 'exact', 'staff'),
  ('noreply', 'exact', 'staff'),
  ('null', 'exact', 'staff'),
  ('nil', 'exact', 'staff'),
  ('none', 'exact', 'staff'),
  ('undefined', 'exact', 'staff'),
  ('anonymous', 'exact', 'staff'),
  ('guest', 'exact', 'staff'),
  ('user', 'exact', 'staff'),
  ('username', 'exact', 'staff'),
  ('everyone', 'exact', 'staff'),
  ('friends', 'exact', 'staff'),
  ('leaderboard', 'exact', 'staff'),
  ('settings', 'exact', 'staff'),
  ('account', 'exact', 'staff'),
  ('login', 'exact', 'staff'),
  ('signin', 'exact', 'staff'),
  ('signup', 'exact', 'staff'),
  ('logout', 'exact', 'staff');

insert into private.username_allowed (word) values
  ('scunthorpe'),
  ('shitake'),
  ('shiitake'),
  ('shitzu'),
  ('shihtzu'),
  ('fuku'),
  ('swank'),
  ('cockatoo'),
  ('cockatiel'),
  ('cockapoo'),
  ('cocker'),
  ('cockpit'),
  ('cocktail'),
  ('cockroach'),
  ('cockle'),
  ('cockney'),
  ('peacock'),
  ('hancock'),
  ('hitchcock'),
  ('woodcock'),
  ('gamecock'),
  ('shuttlecock'),
  ('babcock'),
  ('pussycat'),
  ('pussywillow'),
  ('grape'),
  ('drape'),
  ('scrape'),
  ('trapeze'),
  ('rapeseed'),
  ('parapet'),
  ('therapist'),
  ('torpedo'),
  ('pedometer'),
  ('sussex'),
  ('essex'),
  ('wessex'),
  ('sextant'),
  ('sextet'),
  ('sexton'),
  ('sextuple'),
  ('unisex'),
  ('thorny'),
  ('georgy'),
  ('porgy'),
  ('niggl'),
  ('snigger'),
  ('montenegro'),
  ('negroni'),
  ('retardant'),
  ('nazir'),
  ('nazim'),
  ('seaweed'),
  ('tumbleweed'),
  ('duckweed'),
  ('chickweed'),
  ('pondweed'),
  ('tweed'),
  ('heroine'),
  ('mississippi'),
  ('harshit'),
  ('ishita'),
  ('shitij'),
  ('shital'),
  ('shitanshu'),
  ('shiite'),
  ('speedo'),
  ('nazia'),
  ('booboo'),
  ('condominium'),
  ('middlesex'),
  ('penistone');

-- ---------------------------------------------------------------------------
-- username_problem: what's wrong with a name, or null
-- ---------------------------------------------------------------------------

-- 'private' (a phone number: seven digits in a row), 'reserved' (passes for
-- the team), 'inappropriate', or null. The name is read three ways: as
-- typed, and with numbers read as letters (a 1 as an i, then as an l), all
-- without its underscore, so f_u_c_k, sh1t and a55 are caught too.
create function private.username_problem(name text)
returns text
language sql
stable
set search_path = ''
as $$
  with spelled as (
    select distinct s
      from unnest(array[
        replace(lower(name), '_', ''),
        translate(replace(lower(name), '_', ''), '01345789', 'oieastbg'),
        translate(replace(lower(name), '_', ''), '01345789', 'oleastbg')
      ]) as s
  ),
  read as (
    select s,
           coalesce(regexp_replace(s,
             (select string_agg(a.word, '|' order by length(a.word) desc)
                from private.username_allowed a),
             '-', 'g'), s) as cleaned
      from spelled
  ),
  hits as (
    select distinct t.category
      from private.username_terms t, read r
     where (t.kind = 'contains' and r.cleaned ~ t.pattern)
        or (t.kind = 'exact' and r.s ~ ('^' || t.pattern || '$'))
  )
  select case
    when name ~ '[0-9]{7,}' then 'private'
    when exists (select 1 from hits where category <> 'staff') then 'inappropriate'
    when exists (select 1 from hits) then 'reserved'
  end
$$;

revoke all on function private.username_problem(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- claim_username: the rules above, and the hold follows the name
-- ---------------------------------------------------------------------------

create or replace function public.claim_username(name text)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid     uuid := auth.uid();
  wanted  text := lower(claim_username.name);
  current_name text;
  problem text;
  result  public.profiles;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if wanted is null
     or char_length(wanted) not between 3 and 20
     or wanted !~ '^[a-z0-9]+(_[a-z0-9]+)?$' then
    raise exception 'username_invalid';
  end if;

  select p.username::text into current_name from public.profiles p where p.id = uid;

  -- Keeping the name you have is always fine, even if the list grew since.
  if wanted is distinct from current_name then
    problem := private.username_problem(wanted);
    if problem is not null then
      raise exception '%', 'username_' || problem;
    end if;
  end if;

  -- Stored usernames are always lowercase (profiles_username_format), so a
  -- text comparison is the case-insensitive one. The citext unique index
  -- backs this up against races.
  if exists (
    select 1 from public.profiles p
    where p.username::text = wanted and p.id <> uid
  ) then
    raise exception 'username_taken';
  end if;

  begin
    update public.profiles p
       set username = wanted,
           username_removed = false,
           -- a name three people reported stays held, whoever renames to it
           username_held = (
             select count(*) >= 3 from private.username_reports r
              where r.reported_id = uid and r.username = wanted::extensions.citext
                and r.resolved_at is null)
     where p.id = uid
    returning p.* into result;
  exception when unique_violation then
    raise exception 'username_taken';
  end;

  if result.id is null then
    raise exception 'not_authenticated';
  end if;

  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

-- Who reported which name, kept against the name (not just the person), so
-- renaming starts clean and renaming back doesn't.
create table private.username_reports (
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  reported_id uuid not null references public.profiles (id) on delete cascade,
  username    extensions.citext not null,
  created_at  timestamptz not null default now(),
  resolved_at timestamptz,
  resolution  text check (resolution in ('removed', 'kept')),
  primary key (reporter_id, reported_id, username)
);
create index username_reports_open on private.username_reports (reported_id, username)
  where resolved_at is null;
create index username_reports_by_reporter on private.username_reports (reporter_id, created_at);
revoke all on private.username_reports from public, anon, authenticated;

-- report_username: flags someone's username for review. Saying it twice is
-- fine (it counts once); 20 reports a day at most.
create function public.report_username(username text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  max_per_day constant int := 20;
  hold_at     constant int := 3;
  uid    uuid := auth.uid();
  target public.profiles;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  -- citext's own = (not text's), so this is case-insensitive.
  select p.* into target
    from public.profiles p
   where p.username operator(extensions.=) lower(report_username.username)::extensions.citext;
  if target.id is null then
    raise exception 'user_not_found';
  end if;
  if target.id = uid then
    raise exception 'cant_report_yourself';
  end if;

  if (select count(*) from private.username_reports r
       where r.reporter_id = uid and r.created_at > now() - interval '1 day') >= max_per_day then
    raise exception 'too_many_reports';
  end if;

  insert into private.username_reports (reporter_id, reported_id, username)
  values (uid, target.id, target.username)
  on conflict do nothing;

  update public.profiles p
     set username_held = true
   where p.id = target.id
     and not p.username_held
     and (select count(*) from private.username_reports r
           where r.reported_id = target.id and r.username = target.username
             and r.resolved_at is null) >= hold_at;
end;
$$;

revoke all on function public.report_username(text) from public, anon, authenticated;
grant execute on function public.report_username(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Reviewing (the owner, in SQL; scripts/usernames.sh wraps it)
-- ---------------------------------------------------------------------------

-- Names waiting for review, most reported first.
create view private.username_review as
select r.username::text          as reported_name,
       p.username::text          as current_name,
       p.username_held           as held,
       count(*)                  as reports,
       max(r.created_at)         as last_report
  from private.username_reports r
  join public.profiles p on p.id = r.reported_id
 where r.resolved_at is null
 group by r.username, p.id, p.username, p.username_held
 order by count(*) desc, max(r.created_at) desc;

revoke all on private.username_review from public, anon, authenticated;

-- 'remove': clears the name (its owner picks a new one), and nobody can
-- claim it again. 'keep': back on the boards. Either way its open reports
-- are closed.
create function private.moderate_username(username text, action text)
returns void
language plpgsql
set search_path = ''
as $$
declare
  target public.profiles;
begin
  if action not in ('remove', 'keep') then
    raise exception 'action_invalid';
  end if;

  select p.* into target
    from public.profiles p
   where p.username operator(extensions.=) lower(moderate_username.username)::extensions.citext;
  if target.id is null then
    raise exception 'user_not_found';
  end if;

  if action = 'remove' then
    insert into private.username_terms (term, kind, category)
    values (translate(replace(target.username::text, '_', ''), '01345789', 'oieastbg'), 'exact', 'removed')
    on conflict (term) do nothing;
    update public.profiles p
       set username = null, username_held = false, username_removed = true
     where p.id = target.id;
  else
    update public.profiles p set username_held = false where p.id = target.id;
  end if;

  update private.username_reports r
     set resolved_at = now(),
         resolution = case action when 'remove' then 'removed' else 'kept' end
   where r.reported_id = target.id
     and r.username = target.username
     and r.resolved_at is null;
end;
$$;

revoke all on function private.moderate_username(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The boards: held names off the global ones
-- ---------------------------------------------------------------------------

create or replace function public.leaderboard(scope text, kind text, max_rows int default 50)
returns table (rank int, user_id uuid, username text, is_me boolean,
               xp bigint, level int, pet_id uuid, pet_name text)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid       uuid := auth.uid();
  today     date := (pg_catalog.clock_timestamp() at time zone 'utc')::date;
  this_week date;
  weekly    boolean;
  top_n     int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if leaderboard.scope is null or leaderboard.scope not in ('global', 'friends')
     or leaderboard.kind is null or leaderboard.kind not in ('weekly_xp', 'top_pet_level') then
    raise exception 'leaderboard_invalid';
  end if;

  -- Monday, UTC, as report_petting writes it
  this_week := today - (extract(isodow from today)::int - 1);
  weekly    := leaderboard.kind = 'weekly_xp';
  top_n     := least(greatest(coalesce(leaderboard.max_rows, 50), 1), 100);

  return query
    with circle (id) as (
      -- The caller and their friends: the only players the board names by
      -- id and pet.
      select uid
      union
      select case when f.requester = uid then f.addressee else f.requester end
        from public.friendships f
       where (f.requester = uid or f.addressee = uid)
         and f.status = 'accepted'
    ),
    entrants (id) as (
      -- Friends board: the circle, even at 0. Global: anyone with XP there,
      -- and always the caller (for their own row).
      select c.id from circle c
       where leaderboard.scope = 'friends'
      union
      select uid
      union
      select w.user_id from public.xp_weekly w
       where leaderboard.scope = 'global' and weekly
         and w.week_start = this_week and w.xp > 0
      union
      select p.owner_id from public.pets p
       where leaderboard.scope = 'global' and not weekly and p.xp > 0
    ),
    scores as (
      select e.id, pr.username::text as username, pr.is_tester, pr.username_held,
             coalesce(case when weekly then w.xp else tp.xp end, 0) as xp,
             tp.id as pet_id, tp.name as pet_name
        from entrants e
        join public.profiles pr on pr.id = e.id
        left join public.xp_weekly w
          on weekly and w.user_id = e.id and w.week_start = this_week
        left join lateral (
          -- the top pet: most XP, oldest first on a tie
          select p.id, p.name, p.xp
            from public.pets p
           where not weekly and p.owner_id = e.id
           order by p.xp desc, p.created_at, p.id
           limit 1
        ) as tp on true
    ),
    board as (
      select s.*,
             pg_catalog.rank() over (order by s.xp desc)::int as rk,
             pg_catalog.row_number() over (order by s.xp desc, s.username, s.id) as rn
        from scores s
       where leaderboard.scope = 'friends'
          or (s.username is not null and s.xp > 0 and not s.is_tester and not s.username_held)
    ),
    shown as (
      select b.rk, b.rn, b.id, b.username, b.xp, b.pet_id, b.pet_name
        from board b
       where b.rn <= top_n or b.id = uid
      union all
      -- The caller with nothing on the global board (or a tester, or a name
    -- held for review, never ranked there): their own row, no rank.
      select null, null, s.id, s.username, s.xp, s.pet_id, s.pet_name
        from scores s
       where s.id = uid
         and not exists (select 1 from board b where b.id = uid)
    )
    -- Strangers show only username, XP, level and rank.
    select sh.rk,
           case when c.id is not null then sh.id end,
           sh.username,
           sh.id = uid,
           sh.xp,
           case when not weekly then public.level_for_xp(sh.xp) end,
           case when c.id is not null and not weekly then sh.pet_id end,
           case when c.id is not null and not weekly then sh.pet_name end
      from shown sh
      left join circle c on c.id = sh.id
     order by sh.rn nulls last;
end;
$$;

create or replace function public.public_board(kind text, max_rows int default 20)
returns table (rank int, username text, xp bigint, level int)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  today     date := (pg_catalog.clock_timestamp() at time zone 'utc')::date;
  this_week date;
  top_n     int;
begin
  if public_board.kind is null or public_board.kind not in ('weekly_xp', 'top_pet_level') then
    raise exception 'leaderboard_invalid';
  end if;

  -- Monday, UTC, as report_petting writes it
  this_week := today - (extract(isodow from today)::int - 1);
  top_n     := least(greatest(coalesce(public_board.max_rows, 20), 1), 100);

  if public_board.kind = 'weekly_xp' then
    return query
      select (pg_catalog.rank() over (order by w.xp desc))::int, p.username::text, w.xp, null::int
        from public.xp_weekly w
        join public.profiles p on p.id = w.user_id
       where w.week_start = this_week
         and w.xp > 0
         and p.username is not null
         and not p.is_tester
         and not p.username_held
       order by w.xp desc, p.username::text
       limit top_n;
  else
    -- each player's pet with the most XP, oldest first on a tie
    return query
      select (pg_catalog.rank() over (order by t.xp desc))::int, t.username, t.xp,
             public.level_for_xp(t.xp)
        from (select distinct on (p.owner_id) pr.username::text as username, p.xp
                from public.pets p
                join public.profiles pr on pr.id = p.owner_id
               where pr.username is not null
                 and not pr.is_tester
                 and not pr.username_held
                 and p.xp > 0
               order by p.owner_id, p.xp desc, p.created_at, p.id) as t
       order by t.xp desc, t.username
       limit top_n;
  end if;
end;
$$;
