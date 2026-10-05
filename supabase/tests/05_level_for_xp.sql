-- level_for_xp: floor(sqrt(xp / 100.0)) + 1; level L starts at 100 * (L - 1)^2.
begin;
\ir _helpers.psql
select plan(14);

select is(public.level_for_xp(0), 1, '0 XP is level 1');
select is(public.level_for_xp(99), 1, '99 XP is level 1');
select is(public.level_for_xp(100), 2, '100 XP is level 2');
select is(public.level_for_xp(399), 2, '399 XP is level 2');
select is(public.level_for_xp(400), 3, '400 XP is level 3');
select is(public.level_for_xp(8099), 9, '8099 XP is level 9');
select is(public.level_for_xp(8100), 10, '8100 XP is level 10');
select is(public.level_for_xp(-5), 1, 'negative XP is level 1');
select is(public.level_for_xp(null), null, 'null XP is null');
select is(public.level_for_xp(9223372036854775807), 303700050, 'max bigint does not overflow');

-- exact at every boundary (no float drift), small and large levels
select is(
  (select count(*)::int
     from generate_series(2, 20000) as l
    where public.level_for_xp(100::bigint * (l - 1) * (l - 1)) <> l
       or public.level_for_xp(100::bigint * (l - 1) * (l - 1) - 1) <> l - 1),
  0,
  'every boundary 100 * (L - 1)^2 for L = 2..20000 is exact'
);
select is(
  (select count(*)::int
     from generate_series(300000000::bigint, 303700049, 123457) as l
    where public.level_for_xp(100::bigint * (l - 1) * (l - 1)) <> l
       or public.level_for_xp(100::bigint * (l - 1) * (l - 1) - 1) <> l - 1),
  0,
  'boundaries stay exact near the bigint limit'
);

select is(
  (select provolatile from pg_proc where oid = 'public.level_for_xp(bigint)'::regprocedure),
  'i'::"char",
  'level_for_xp is immutable'
);

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is(public.level_for_xp(400), 3, 'signed-in clients can call level_for_xp');

select * from finish();
rollback;
