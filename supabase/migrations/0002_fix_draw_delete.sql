-- Fix: Supabase (pg_safeupdate) rejects DELETE without WHERE inside run_draw().
-- Run once in Supabase → SQL Editor. Safe to re-run; grants are kept.

create or replace function public.run_draw()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  ids        uuid[];
  n          integer;
  waiting    integer;
  i          integer;
begin
  -- one draw at a time
  perform 1 from public.settings where id = 1 for update;

  if (select phase from public.settings where id = 1) <> 'open' then
    raise exception 'The draw has already happened.';
  end if;

  select count(*) into n from public.people;
  if n < 3 then
    raise exception 'Need at least 3 people to draw (have %).', n;
  end if;

  select count(*) into waiting
    from public.people p
    left join public.boxes b on b.person_id = p.id
   where b.posted_at is null;
  if waiting = 1 then
    raise exception '1 person is not under the tree yet.';
  elsif waiting > 1 then
    raise exception '% people are not under the tree yet.', waiting;
  end if;

  select array_agg(id order by extensions.gen_random_uuid()) into ids from public.people;

  -- Supabase blocks DELETE without a WHERE clause; "where true" clears all on purpose
  delete from public.pairings where true;
  for i in 1..n loop
    insert into public.pairings (santa_id, giftee_id)
    values (ids[i], ids[(i % n) + 1]);
  end loop;

  update public.settings
     set phase        = 'drawn',
         drawn_at     = now(),
         reveal_order = (select array_agg(id order by extensions.gen_random_uuid()) from public.people)
   where id = 1;

  return n;
end;
$$;
