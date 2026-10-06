-- Fixes from the phase 2 security review: a declined request can't be
-- re-sent by taking it back (or blocking) and asking again; blocking an id
-- with no account does nothing; the friend picture read only works for a
-- signed-in download (see 12_friends_storage for that).
begin;
\ir _helpers.psql
select plan(21);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@macpets.test');
select tests.create_user('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'd@macpets.test');
select tests.set_username('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ann');
select tests.set_username('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'cal');
select tests.set_username('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'dot');

-- the caller's lists, as (username, status)
create function tests.my_lists()
returns table (username text, status text)
language sql
set search_path = ''
as $$
  select f.username, f.status from public.friends() f;
$$;
grant execute on function tests.my_lists() to authenticated;

-- ---------------------------------------------------------------- declined, taken back, asked again
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select is(public.send_friend_request('ann'), 'pending', 'C asks A');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select lives_ok($$select public.respond_friend_request('cccccccc-cccc-4ccc-8ccc-cccccccccccc', false)$$,
  'A declines');

select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select lives_ok($$select public.remove_friend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, 'C takes it back');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'withdrawn', 'kept, withdrawn');
select is_empty($$select * from tests.my_lists()$$, 'gone from C''s lists');
select is(public.send_friend_request('ann'), 'pending', 'C asks again: pending, as far as C can tell');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'declined', 'but it''s the declined request again');
select results_eq($$select * from tests.my_lists()$$, $$values ('ann', 'outgoing')$$,
  'C sees it waiting');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is_empty($$select * from tests.my_lists()$$, 'and it never reaches A');

-- The same through a block: C blocks A (taking the request back), unblocks, asks.
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select lives_ok($$select public.block_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, 'C blocks A');
select is((tests.friendship('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')).status,
  'withdrawn', 'blocking withdraws C''s declined request, doesn''t delete it');
select lives_ok($$select public.unblock_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, 'C unblocks A');
select is(public.send_friend_request('ann'), 'pending', 'C asks again');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is_empty($$select * from tests.my_lists()$$, 'A still sees nothing');

-- A changes their mind after C took it back: a new request of A's own, not
-- a friendship C didn't agree to.
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select lives_ok($$select public.remove_friend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$, 'C takes it back again');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is(public.send_friend_request('cal'), 'pending', 'A asks C: pending, not friends');
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select results_eq($$select * from tests.my_lists()$$, $$values ('ann', 'incoming')$$,
  'C has a request from A to answer');

-- ---------------------------------------------------------------- withdrawn requests and the limit
select tests.logout();
select tests.request('dddddddd-dddd-4ddd-8ddd-dddddddddddd', tests.uid('ann'), 'withdrawn');
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select is((select count(*)::int from public.friends()), 0, 'a withdrawn request isn''t listed');
select tests.logout();
select tests.create_named_user('crowd' || i) from generate_series(1, 50) i;
select tests.request('dddddddd-dddd-4ddd-8ddd-dddddddddddd', tests.uid('crowd' || i)) from generate_series(1, 50) i;
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select throws_ok($$select public.send_friend_request('ann')$$,
  'P0001', 'too_many_requests', 'bringing a withdrawn request back counts against the 50 too');

-- ---------------------------------------------------------------- blocking nobody
select lives_ok($$select public.block_user('99999999-9999-4999-8999-999999999999')$$,
  'blocking an id with no account does nothing...');
select is((select count(*)::int from public.friends() where status = 'blocked'), 0, '...and blocks nothing');

select * from finish();
rollback;
