-- Friends: requests, accepting and declining (a decline stays private),
-- removing, blocking and unblocking, the 200 friend and 50 request limits,
-- the friends() lists and friend_pets().
begin;
\ir _helpers.psql
select plan(126);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.create_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@macpets.test');
select tests.create_user('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'd@macpets.test');
select tests.create_user('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'e@macpets.test');
select tests.create_user('ffffffff-ffff-4fff-8fff-ffffffffffff', 'f@macpets.test');
select tests.set_username('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ann');
select tests.set_username('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'bob');
select tests.set_username('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'cat');
select tests.set_username('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'dan');
-- eeeeeeee has no username
select tests.set_username('ffffffff-ffff-4fff-8fff-ffffffffffff', 'fay');

-- the caller's lists as (username, status)
create function tests.lists()
returns table (username text, status text)
language sql
set search_path = ''
as $$
  select f.username, f.status from public.friends() f;
$$;

-- ---------------------------------------------------------------- errors
select tests.login_as('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
select throws_ok($$select public.send_friend_request('ann')$$,
  'P0001', 'username_needed', 'the caller needs a username to ask');

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select throws_ok($$select public.send_friend_request('nobody')$$,
  'P0001', 'user_not_found', 'an unknown username');
select throws_ok($$select public.send_friend_request(null)$$,
  'P0001', 'user_not_found', 'a null username');
select throws_ok($$select public.send_friend_request('b')$$,
  'P0001', 'user_not_found', 'a name that can''t be a username');
select throws_ok($$select public.send_friend_request('ANN')$$,
  'P0001', 'cant_friend_yourself', 'asking yourself (any case)');

-- ---------------------------------------------------------------- asking and accepting
select is(public.send_friend_request('BoB'), 'pending', 'a request by username, any case, is waiting');
select results_eq(
  $$select requester, addressee, status, accepted_at
      from tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid,
            'pending', null::timestamptz)$$,
  'one pending row from the asker');
select results_eq($$select * from tests.lists()$$, $$values ('bob', 'outgoing')$$,
  'the asker sees it as outgoing');
select is(public.send_friend_request('bob'), 'pending', 'asking again is still waiting...');
select is(
  (select count(*)::int from tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')),
  1, '...and changes nothing');

select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'incoming')$$,
  'the one asked sees it as incoming');
select is(public.send_friend_request('ann'), 'accepted',
  'asking someone who asked you accepts their request');
select results_eq(
  $$select requester, status, accepted_at is not null
      from tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'accepted', true)$$,
  'still one row, now accepted with accepted_at');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'friend')$$,
  'they are friends for the one who accepted...');
select throws_ok($$select public.send_friend_request('ann')$$,
  'P0001', 'already_friends', 'asking a friend: already_friends');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq($$select * from tests.lists()$$, $$values ('bob', 'friend')$$,
  '...and for the one who asked');
select throws_ok($$select public.send_friend_request('bob')$$,
  'P0001', 'already_friends', 'either way round');

-- the second of two people asking each other at once lands here; the
-- reverse row can't exist alongside the first
select throws_ok(
  $$select tests.request('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '23505', null, 'one row per pair either way round');
select throws_ok(
  $$select tests.request('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '23514', null, 'no requests to yourself');
select ok(
  (select count(*) = 2 from pg_locks l
    where l.locktype = 'advisory' and l.pid = pg_backend_pid()
      and ((l.classid::bigint << 32) | l.objid::bigint) in (
            hashtextextended('friendships:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 0),
            hashtextextended('friendships:bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 0))),
  'a request locks both people (so racing requests queue)');

-- ---------------------------------------------------------------- declining stays private
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select is(public.send_friend_request('ann'), 'pending', 'C asks A');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq($$select * from tests.lists()$$, $$values ('bob', 'friend'), ('cat', 'incoming')$$,
  'A sees C''s request');
select lives_ok($$select public.respond_friend_request('cccccccc-cccc-4ccc-8ccc-cccccccccccc', false)$$,
  'A declines it');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'declined', 'the request is declined');
select results_eq($$select * from tests.lists()$$, $$values ('bob', 'friend')$$,
  'A no longer sees it');
select throws_ok($$select public.respond_friend_request('cccccccc-cccc-4ccc-8ccc-cccccccccccc', true)$$,
  'P0001', 'no_request', 'a declined request can''t be answered again');
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'outgoing')$$,
  'C still sees their request as waiting');
select is(public.send_friend_request('ann'), 'pending', 'asking again still says waiting...');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'declined', '...and doesn''t re-send it');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is(public.send_friend_request('cat'), 'accepted',
  'asking someone whose request you declined accepts it');

-- ---------------------------------------------------------------- respond_friend_request
select throws_ok($$select public.respond_friend_request('dddddddd-dddd-4ddd-8ddd-dddddddddddd', true)$$,
  'P0001', 'no_request', 'no request from them');
select throws_ok($$select public.respond_friend_request(null, true)$$,
  'P0001', 'no_request', 'a null requester');
select is(public.send_friend_request('dan'), 'pending', 'A asks D');
select throws_ok($$select public.respond_friend_request('dddddddd-dddd-4ddd-8ddd-dddddddddddd', true)$$,
  'P0001', 'no_request', 'A can''t answer their own request');
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select lives_ok($$select public.respond_friend_request('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true)$$,
  'D accepts');
select results_eq(
  $$select status, accepted_at is not null
      from tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$,
  $$values ('accepted', true)$$,
  'they are friends');
select throws_ok($$select public.respond_friend_request('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', true)$$,
  'P0001', 'no_request', 'an accepted request can''t be answered again');
select tests.login_as('ffffffff-ffff-4fff-8fff-ffffffffffff');
select is(public.send_friend_request('dan'), 'pending', 'F asks D');
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select lives_ok($$select public.respond_friend_request('ffffffff-ffff-4fff-8fff-ffffffffffff', null)$$,
  'answering with null...');
select is((tests.friendship('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'ffffffff-ffff-4fff-8fff-ffffffffffff')).status,
  'declined', '...declines');

-- ---------------------------------------------------------------- remove_friend
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select lives_ok($$select public.remove_friend('dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$,
  'A removes D (A asked)');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd')).status,
  null, 'the friendship is gone');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select lives_ok($$select public.remove_friend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'B removes A (A asked)');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')).status,
  null, 'either side can end it');
select results_eq($$select * from tests.lists()$$, $$select null::text, null::text where false$$,
  'B''s lists are empty again');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is(public.send_friend_request('fay'), 'pending', 'A asks F');
select lives_ok($$select public.remove_friend('ffffffff-ffff-4fff-8fff-ffffffffffff')$$,
  'A takes it back');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff')).status,
  null, 'a waiting request can be taken back');
select tests.request('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff', 'declined');
select lives_ok($$select public.remove_friend('ffffffff-ffff-4fff-8fff-ffffffffffff')$$,
  'A takes back a request F declined');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff')).status,
  'withdrawn', 'a declined request can be taken back too (kept, withdrawn: the decline stands)');
select tests.forget('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff');
select tests.request('ffffffff-ffff-4fff-8fff-ffffffffffff', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select tests.request('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'declined');
select lives_ok($$select public.remove_friend('ffffffff-ffff-4fff-8fff-ffffffffffff')$$,
  'removing someone whose request A received runs...');
select lives_ok($$select public.remove_friend('dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$,
  '...for a declined one too...');
select results_eq(
  $$select (tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff')).status,
           (tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd')).status$$,
  $$values ('pending', 'declined')$$,
  '...but leaves requests A received alone');
select lives_ok($$select public.remove_friend('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee')$$,
  'nothing to remove is fine');
select lives_ok($$select public.remove_friend(null)$$, 'a null id is fine');

-- ---------------------------------------------------------------- block_user
-- A and C are friends; F has a waiting request to A
select lives_ok($$select public.block_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$, 'A blocks C');
select ok(tests.is_blocked('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  'the block is there');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  null, 'blocking ends the friendship');
select lives_ok($$select public.block_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$,
  'blocking someone already blocked is fine');
select throws_ok($$select public.block_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'P0001', 'cant_friend_yourself', 'blocking yourself');
select lives_ok($$select public.block_user(gen_random_uuid())$$,
  'blocking an id with no account does nothing (and doesn''t say so)');
select lives_ok($$select public.block_user(null)$$,
  'blocking null does nothing');
select lives_ok($$select public.block_user('ffffffff-ffff-4fff-8fff-ffffffffffff')$$,
  'A blocks F, who asked A');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff')).status,
  'declined', 'blocking declines their request (not deletes it)');
select is(public.send_friend_request('dan'), 'accepted', 'A accepts D''s declined request by asking');
select lives_ok($$select public.remove_friend('dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$, 'and removes D again');
select is(public.send_friend_request('dan'), 'pending', 'A asks D');
select lives_ok($$select public.block_user('dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$, 'A blocks D');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd')).status,
  null, 'blocking takes back the caller''s own request');
select results_eq($$select * from tests.lists()$$,
  $$values ('cat', 'blocked'), ('dan', 'blocked'), ('fay', 'blocked')$$,
  'A lists the three as blocked, and F''s request not at all');

-- ---------------------------------------------------------------- blocked people asking
select tests.login_as('ffffffff-ffff-4fff-8fff-ffffffffffff');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'outgoing'), ('dan', 'outgoing')$$,
  'F still sees their requests to A (declined by the block) and D (declined) as waiting');
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select results_eq($$select * from tests.lists()$$, $$select null::text, null::text where false$$,
  'C sees nothing of A: no friend, no block shown');
select is(public.send_friend_request('ann'), 'pending', 'C, blocked by A, asks A: pending');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'declined', '...but it is stored declined');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'outgoing')$$,
  'C sees it as waiting');
select is(public.send_friend_request('ann'), 'pending', 'and asking again says the same');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq($$select * from tests.lists()$$,
  $$values ('cat', 'blocked'), ('dan', 'blocked'), ('fay', 'blocked')$$,
  'it never reaches A');
select throws_ok($$select public.respond_friend_request('cccccccc-cccc-4ccc-8ccc-cccccccccccc', true)$$,
  'P0001', 'no_request', 'and A has nothing to answer');

-- ---------------------------------------------------------------- unblock_user
select lives_ok($$select public.unblock_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$, 'A unblocks C');
select ok(not tests.is_blocked('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  'the block is gone');
select results_eq($$select * from tests.lists()$$,
  $$values ('dan', 'blocked'), ('fay', 'blocked')$$,
  'nothing comes back: no friendship, C''s request stays declined');
select lives_ok($$select public.unblock_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$,
  'unblocking someone not blocked is fine');
select is(public.send_friend_request('fay'), 'accepted',
  'A asks F, whom A blocked: that accepts F''s request, which the block declined...');
select ok(not tests.is_blocked('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff'),
  '...and lifts the block');

-- blocking each other
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select lives_ok($$select public.block_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'D blocks A back');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is(public.send_friend_request('dan'), 'pending', 'A asks D: A''s block goes, D''s stays');
select results_eq(
  $$select tests.is_blocked('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'),
           tests.is_blocked('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
           (tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd')).status$$,
  $$values (false, true, 'declined')$$,
  'so the request is stored declined');
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select results_eq($$select * from tests.lists()$$, $$values ('ann', 'blocked')$$,
  'D sees A only as blocked');

-- ---------------------------------------------------------------- friends() order
select tests.logout();
select tests.create_named_user(n) from unnest(array[
  'quinn', 'zed', 'abe', 'yan', 'bea', 'xia', 'cal', 'wes', 'dee', 'gil']) n;
select tests.befriend(tests.uid('zed'), tests.uid('quinn'));
select tests.befriend(tests.uid('quinn'), tests.uid('abe'));
select tests.request(tests.uid('yan'), tests.uid('quinn'));
select tests.request(tests.uid('bea'), tests.uid('quinn'));
select tests.request(tests.uid('gil'), tests.uid('quinn'), 'declined');
select tests.request(tests.uid('quinn'), tests.uid('xia'));
select tests.request(tests.uid('quinn'), tests.uid('cal'), 'declined');
select tests.request(tests.uid('wes'), tests.uid('quinn'));
insert into public.blocks (blocker, blocked, created_at) values
  (tests.uid('quinn'), tests.uid('wes'), now() - interval '1 day'),
  (tests.uid('quinn'), tests.uid('dee'), now() - interval '2 days');
update public.friendships set accepted_at = now() - interval '3 days'
 where requester = tests.uid('zed');
select tests.login_as(tests.uid('quinn'));
select results_eq(
  $$select * from tests.lists()$$,
  $$values ('abe', 'friend'), ('zed', 'friend'),
           ('bea', 'incoming'), ('yan', 'incoming'),
           ('cal', 'outgoing'), ('xia', 'outgoing'),
           ('dee', 'blocked'), ('wes', 'blocked')$$,
  'friends, incoming, outgoing, blocked; each by username. A declined request '
  'to you and a request from someone you blocked aren''t listed');
select results_eq(
  $$select user_id, since from public.friends() where username in ('zed', 'dee')$$,
  $$values (tests.uid('zed'), now() - interval '3 days'),
           (tests.uid('dee'), now() - interval '2 days')$$,
  'user_id, and since: accepted_at for friends, the block''s time for blocked');
select results_eq(
  $$select since from public.friends() where username in ('bea', 'cal')$$,
  $$values (now()), (now())$$,
  'since is the request''s time for requests');

-- ---------------------------------------------------------------- 200 friends
select tests.logout();
select tests.create_named_user('kim');
select tests.create_named_user('lee');
select tests.create_named_user('ned');
select tests.create_named_user('pat');
select tests.create_named_user('crowd' || i) from generate_series(1, 200) i;
select tests.befriend(tests.uid('kim'), tests.uid('crowd' || i)) from generate_series(1, 200) i;

select tests.login_as(tests.uid('lee'));
select is(public.send_friend_request('kim'), 'pending', 'asking someone with 200 friends is fine...');
select tests.login_as(tests.uid('kim'));
select throws_ok(format($$select public.respond_friend_request('%s', true)$$, tests.uid('lee')),
  'P0001', 'too_many_friends', '...but they can''t accept a 201st');
select throws_ok($$select public.send_friend_request('lee')$$,
  'P0001', 'too_many_friends', 'not by asking back either');
select is((tests.friendship(tests.uid('kim'), tests.uid('lee'))).status, 'pending',
  'the request is still waiting');
select is(public.send_friend_request('ned'), 'pending', 'they can still ask someone...');
select tests.login_as(tests.uid('ned'));
select throws_ok(format($$select public.respond_friend_request('%s', true)$$, tests.uid('kim')),
  'P0001', 'too_many_friends', '...who can''t accept while the asker has 200 (both are checked)');
select throws_ok($$select public.send_friend_request('kim')$$,
  'P0001', 'too_many_friends', 'nor by asking back');
select tests.login_as(tests.uid('kim'));
select lives_ok(format($$select public.remove_friend('%s')$$, tests.uid('crowd1')), 'removing one friend...');
select lives_ok(format($$select public.respond_friend_request('%s', true)$$, tests.uid('lee')),
  '...makes room for another');
select is((select count(*)::int from public.friends() where status = 'friend'), 200,
  'kim has 200 friends');

-- ---------------------------------------------------------------- 50 waiting requests
select tests.logout();
select tests.request(tests.uid('pat'), tests.uid('crowd' || i)) from generate_series(1, 48) i;
select tests.request(tests.uid('pat'), tests.uid('crowd49'), 'declined');
select tests.befriend(tests.uid('pat'), tests.uid('crowd60'));
select tests.request(tests.uid('crowd61'), tests.uid('pat'));
select tests.login_as(tests.uid('pat'));
select is(public.send_friend_request('crowd50'), 'pending',
  'the 50th waiting request is fine (friends and requests received don''t count)');
select throws_ok($$select public.send_friend_request('crowd51')$$,
  'P0001', 'too_many_requests', 'the 51st is refused; a declined one counts');
select is(public.send_friend_request('crowd61'), 'accepted',
  'accepting a request by asking back still works at the limit');
select lives_ok(format($$select public.remove_friend('%s')$$, tests.uid('crowd1')), 'taking one back...');
select is(public.send_friend_request('crowd51'), 'pending', '...makes room');
select tests.logout();
insert into public.blocks (blocker, blocked) values (tests.uid('crowd52'), tests.uid('pat'));
select tests.login_as(tests.uid('pat'));
select lives_ok(format($$select public.remove_friend('%s')$$, tests.uid('crowd2')), 'taking another back...');
select is(public.send_friend_request('crowd52'), 'pending', '...and asking someone who blocked pat');
select throws_ok($$select public.send_friend_request('crowd53')$$,
  'P0001', 'too_many_requests', 'that request counts too');

-- ---------------------------------------------------------------- friend_pets
select tests.logout();
select tests.befriend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
insert into public.pets (id, owner_id, kind, name, species, is_cutout, image_path, xp, created_at) values
  ('b0000000-0000-4000-8000-000000000001', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'photo', 'Rex', 'dog', false,
   'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 500, now() - interval '1 day'),
  ('b0000000-0000-4000-8000-000000000002', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'photo', 'Ace', 'cat', true,
   null, 500, now()),
  ('b0000000-0000-4000-8000-000000000003', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'photo', 'Zoe', 'unknown', true,
   null, 10, now() - interval '2 days');
select tests.set_pet_xp(tests.mochi('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'), 100);

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq(
  $$select * from public.friend_pets('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  format($$values
    ('b0000000-0000-4000-8000-000000000001'::uuid, 'photo', 'Rex', 'dog', false,
     'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 500::bigint, 3, null::text),
    ('b0000000-0000-4000-8000-000000000002'::uuid, 'photo', 'Ace', 'cat', true, null, 500::bigint, 3, null),
    ('%s'::uuid, 'default', 'Mochi', 'cat', true, null, 100::bigint, 2, null),
    ('b0000000-0000-4000-8000-000000000003'::uuid, 'photo', 'Zoe', 'unknown', true, null, 10::bigint, 1, null)$$,
    tests.mochi('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')),
  'a friend''s pets, most XP first (oldest first on a tie), with level');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select is((select count(*)::int from public.friend_pets('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')), 1,
  'and the other way round (A has only Mochi)');
select throws_ok($$select * from public.friend_pets('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  'P0001', 'not_friends', 'your own id: not_friends (your pets are in pets)');
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select throws_ok($$select * from public.friend_pets('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  'P0001', 'not_friends', 'a stranger''s pets: not_friends');
select throws_ok($$select * from public.friend_pets('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'P0001', 'not_friends', 'someone with a declined request: not_friends');
select throws_ok($$select * from public.friend_pets(null)$$,
  'P0001', 'not_friends', 'null: not_friends');
select tests.login_as(tests.uid('ned'));
select throws_ok(format($$select * from public.friend_pets('%s')$$, tests.uid('kim')),
  'P0001', 'not_friends', 'someone whose request is waiting: not_friends');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select public.block_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select throws_ok($$select * from public.friend_pets('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  'P0001', 'not_friends', 'after a block: not_friends');

-- ---------------------------------------------------------------- who may call
select tests.logout();
set local role authenticated;
select throws_ok($$select public.send_friend_request('ann')$$, 'P0001', 'not_authenticated',
  'no JWT sub: not_authenticated');
select throws_ok($$select * from public.friends()$$, 'P0001', 'not_authenticated',
  'friends() too');
select throws_ok($$select public.block_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, 'P0001', 'not_authenticated',
  'block_user too');
reset role;
select tests.login_anon();
select throws_ok($$select public.send_friend_request('ann')$$, '42501', null, 'anon cannot ask');
select throws_ok($$select * from public.friends()$$, '42501', null, 'anon cannot list');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select throws_ok($$select * from public.friendships$$, '42501', null, 'clients cannot read friendships');
select throws_ok($$select * from public.blocks$$, '42501', null, 'clients cannot read blocks');
select throws_ok(
  $$insert into public.friendships (requester, addressee, status)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'accepted')$$,
  '42501', null, 'clients cannot write friendships');
select throws_ok(
  $$delete from public.blocks$$,
  '42501', null, 'clients cannot remove blocks directly');

select * from finish();
rollback;
