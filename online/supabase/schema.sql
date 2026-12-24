-- Aurora online: storage for one locked copy per login.
--
-- The server never sees a passphrase, a key or a readable row. It keeps
-- opaque rows, an order to read them in, and who is signed in. Nothing can
-- touch the tables directly: every call goes through the functions below,
-- and each one first checks that the calling sign-in was not removed.
-- Safe to run again.

create schema if not exists aurora;
revoke all on schema aurora from public, anon, authenticated;

create table if not exists aurora.devices (
  session_id uuid primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  name       text not null check (length(name) between 1 and 60),
  kind       text not null check (kind in ('phone', 'browser')),
  created_at timestamptz not null default now(),
  seen_at    timestamptz not null default now(),
  -- Kept after removal, so the same sign-in cannot come back.
  removed_at timestamptz
);
create index if not exists devices_user on aurora.devices (user_id);

-- One row per locked copy. Setting a passphrase uploads into a new epoch
-- with live = false; commit_epoch makes it the only one.
create table if not exists aurora.epochs (
  user_id    uuid not null references auth.users (id) on delete cascade,
  epoch      integer not null,
  live       boolean not null default false,
  kdf        jsonb not null,
  wrapped    text not null check (length(wrapped) <= 400),
  head       bigint not null default 0,
  created_at timestamptz not null default now(),
  synced_at  timestamptz not null default now(),
  primary key (user_id, epoch)
);
create unique index if not exists epochs_one_live
  on aurora.epochs (user_id) where live;

create table if not exists aurora.items (
  user_id uuid not null,
  epoch   integer not null,
  k       text not null check (length(k) = 43),
  stamp   bigint not null,
  seq     bigint not null,
  body    text not null check (length(body) <= 400000),
  primary key (user_id, epoch, k),
  foreign key (user_id, epoch)
    references aurora.epochs (user_id, epoch) on delete cascade
);
create unique index if not exists items_order
  on aurora.items (user_id, epoch, seq);

alter table aurora.devices enable row level security;
alter table aurora.epochs  enable row level security;
alter table aurora.items   enable row level security;
revoke all on all tables in schema aurora from public, anon, authenticated;

-- The user behind this call, or an error when the sign-in was removed.
create or replace function aurora.me() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  s uuid := (auth.jwt() ->> 'session_id')::uuid;
  d aurora.devices;
begin
  if u is null or s is null then
    raise exception 'signed_out' using errcode = 'PT401';
  end if;
  select * into d from aurora.devices where session_id = s and user_id = u;
  if not found then
    raise exception 'say_hello' using errcode = 'PT403';
  end if;
  if d.removed_at is not null then
    raise exception 'removed' using errcode = 'PT410';
  end if;
  if d.seen_at < now() - interval '1 minute' then
    update aurora.devices set seen_at = now() where session_id = s;
  end if;
  return u;
end $$;

create or replace function aurora.now_ms() returns bigint
language sql stable set search_path = '' as
$$ select (extract(epoch from clock_timestamp()) * 1000)::bigint $$;

-- What a client needs to know to go on.
create or replace function aurora.state_of(u uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'now', aurora.now_ms(),
    'copy', (select jsonb_build_object(
        'epoch', e.epoch, 'kdf', e.kdf, 'wrapped', e.wrapped, 'head', e.head,
        'synced', (extract(epoch from e.synced_at) * 1000)::bigint)
      from aurora.epochs e where e.user_id = u and e.live))
$$;

-- First call after signing in. Names this device.
create or replace function public.aurora_hello(p_name text, p_kind text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  s uuid := (auth.jwt() ->> 'session_id')::uuid;
begin
  if u is null or s is null then
    raise exception 'signed_out' using errcode = 'PT401';
  end if;
  insert into aurora.devices (session_id, user_id, name, kind)
  values (s, u, left(coalesce(nullif(trim(p_name), ''), 'A device'), 60), p_kind)
  on conflict (session_id) do nothing;
  return aurora.state_of(aurora.me());
end $$;

create or replace function public.aurora_state() returns jsonb
language plpgsql security definer set search_path = '' as
$$ begin return aurora.state_of(aurora.me()); end $$;

-- Starts a new locked copy. Not visible to anyone until it is committed.
create or replace function public.aurora_begin_epoch(p_kdf jsonb, p_wrapped text)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  u uuid := aurora.me();
  n integer;
begin
  perform pg_advisory_xact_lock(hashtextextended(u::text, 7));
  if octet_length(p_kdf::text) > 400 then
    raise exception 'too_big' using errcode = 'PT413';
  end if;
  delete from aurora.epochs where user_id = u and not live;
  select coalesce(max(epoch), 0) + 1 into n from aurora.epochs where user_id = u;
  -- Never reuse a number, also after the copy was deleted.
  n := greatest(n, (extract(epoch from clock_timestamp()) - 1750000000)::integer);
  insert into aurora.epochs (user_id, epoch, kdf, wrapped)
  values (u, n, p_kdf, p_wrapped);
  return n;
end $$;

-- Makes the new copy the only one. p_seen is the head of the old copy the
-- caller had read: when somebody wrote since, it must catch up first.
create or replace function public.aurora_commit_epoch(p_epoch integer, p_seen bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := aurora.me();
  old aurora.epochs;
begin
  perform pg_advisory_xact_lock(hashtextextended(u::text, 7));
  if not exists (select 1 from aurora.epochs
                 where user_id = u and epoch = p_epoch and not live) then
    raise exception 'epoch' using errcode = 'PT409';
  end if;
  select * into old from aurora.epochs where user_id = u and live;
  if found and old.head > p_seen then
    raise exception 'behind' using errcode = 'PT409';
  end if;
  delete from aurora.epochs where user_id = u and live;
  update aurora.epochs set live = true, synced_at = now()
  where user_id = u and epoch = p_epoch;
  return aurora.state_of(u);
end $$;

-- Writes rows: [{"k": name, "s": stamp, "b": body}]. The highest stamp wins.
create or replace function public.aurora_push(p_epoch integer, p_rows jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := aurora.me();
  h bigint;
  r record;
  wrote integer := 0;
  hit integer;
begin
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 500 then
    raise exception 'too_big' using errcode = 'PT413';
  end if;
  -- One writer at a time per copy, so a reader never skips a number.
  select head into h from aurora.epochs
  where user_id = u and epoch = p_epoch for update;
  if not found then
    raise exception 'epoch' using errcode = 'PT409';
  end if;
  for r in select x ->> 'k' as k, (x ->> 's')::bigint as s, x ->> 'b' as b
           from jsonb_array_elements(p_rows) x
  loop
    -- A clock far ahead would win every later change.
    if r.s > aurora.now_ms() + 600000 then
      raise exception 'clock' using errcode = 'PT422';
    end if;
    insert into aurora.items as i (user_id, epoch, k, stamp, seq, body)
    values (u, p_epoch, r.k, r.s, h + 1, r.b)
    on conflict (user_id, epoch, k) do update
      set stamp = excluded.stamp, seq = excluded.seq, body = excluded.body
      where excluded.stamp > i.stamp;
    get diagnostics hit = row_count;
    if hit > 0 then
      h := h + 1;
      wrote := wrote + 1;
    end if;
  end loop;
  update aurora.epochs set head = h, synced_at = now()
  where user_id = u and epoch = p_epoch;
  return jsonb_build_object('head', h, 'wrote', wrote, 'now', aurora.now_ms());
end $$;

-- Reads what changed after p_after, oldest first, at most about 2 MB.
create or replace function public.aurora_pull(p_epoch integer, p_after bigint)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := aurora.me();
  h bigint;
  out_rows jsonb;
begin
  select head into h from aurora.epochs
  where user_id = u and epoch = p_epoch and live;
  if not found then
    raise exception 'epoch' using errcode = 'PT409';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'k', t.k, 's', t.stamp, 'n', t.seq, 'b', t.body) order by t.seq), '[]')
  into out_rows
  from (
    select i.*, sum(length(i.body)) over (order by i.seq) - length(i.body) as before
    from (select * from aurora.items
          where user_id = u and epoch = p_epoch and seq > p_after
          order by seq limit 1000) i
  ) t where t.before < 2000000;
  return jsonb_build_object('head', h, 'rows', out_rows, 'now', aurora.now_ms());
end $$;

create or replace function public.aurora_devices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare u uuid := aurora.me();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', session_id, 'name', name, 'kind', kind,
      'seen', (extract(epoch from seen_at) * 1000)::bigint,
      'me', session_id = (auth.jwt() ->> 'session_id')::uuid)
    order by seen_at desc), '[]')
    from aurora.devices where user_id = u and removed_at is null);
end $$;

-- Signs one device out, or with null every device but this one.
create or replace function public.aurora_remove(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := aurora.me();
  s uuid := (auth.jwt() ->> 'session_id')::uuid;
begin
  update aurora.devices set removed_at = now()
  where user_id = u and removed_at is null
    and case when p_id is null then session_id <> s else session_id = p_id end;
  -- End the sign-in itself too, also one that never said hello.
  delete from auth.sessions
  where user_id = u
    and case when p_id is null then id <> s else id = p_id end;
end $$;

create or replace function public.aurora_delete_copy() returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := aurora.me();
begin
  perform pg_advisory_xact_lock(hashtextextended(u::text, 7));
  delete from aurora.epochs where user_id = u;
end $$;

revoke all on all functions in schema aurora from public, anon, authenticated;
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p
           join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like 'aurora\_%'
  loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
