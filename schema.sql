begin;
create table if not exists public.central_members (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.central_workspace (
  id smallint primary key check (id = 1),
  data jsonb not null default '{}'::jsonb,
  revision integer not null default 0
);
create table if not exists public.central_usage (
  day date primary key,
  count integer not null default 0
);
insert into public.central_workspace(id) values (1) on conflict do nothing;
alter table public.central_members enable row level security;
alter table public.central_workspace enable row level security;
alter table public.central_usage enable row level security;
revoke all on public.central_members, public.central_workspace, public.central_usage from anon, authenticated;
grant select on public.central_members, public.central_workspace to authenticated;
drop policy if exists central_view_membership on public.central_members;
create policy central_view_membership on public.central_members for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists central_read_workspace on public.central_workspace;
create policy central_read_workspace on public.central_workspace for select to authenticated
  using (exists (select 1 from public.central_members where user_id = (select auth.uid())));

create or replace function public.central_save_workspace(new_data jsonb, expected_revision integer)
returns integer
language plpgsql security definer set search_path = ''
as $$
declare next_revision integer;
begin
  if not exists (select 1 from public.central_members where user_id = (select auth.uid())) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if new_data is null or jsonb_typeof(new_data) <> 'object' or octet_length(new_data::text) > 2000000 then
    raise exception 'invalid workspace';
  end if;
  update public.central_workspace set data = new_data, revision = revision + 1
    where id = 1 and revision = expected_revision returning revision into next_revision;
  return next_revision;
end;
$$;

create or replace function public.central_chat_quota()
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare used integer;
begin
  if not exists (select 1 from public.central_members where user_id = (select auth.uid())) then
    return false;
  end if;
  insert into public.central_usage(day,count) values ((now() at time zone 'UTC')::date,1)
    on conflict (day) do update set count = central_usage.count + 1 where central_usage.count < 30
    returning count into used;
  return used is not null;
end;
$$;
revoke all on function public.central_save_workspace(jsonb,integer), public.central_chat_quota() from public, anon;
grant execute on function public.central_save_workspace(jsonb,integer), public.central_chat_quota() to authenticated;
commit;

begin;
create table if not exists public.central_whatsapp (
  id text primary key,
  sender text not null,
  body text not null,
  kind text not null check (kind in ('text','media')),
  received_at timestamptz not null,
  status text not null check (status in ('pending','review','sending','sent','verify')),
  reply text,
  provider_id text
);
create table if not exists public.central_operations (
  id uuid primary key,
  agent text not null,
  action text not null,
  status text not null check (status in ('processing','review','done')),
  result jsonb,
  created_at timestamptz not null default now()
);
create index if not exists central_whatsapp_received_idx on public.central_whatsapp(received_at desc);
create index if not exists central_operations_agent_idx on public.central_operations(agent,created_at desc);
alter table public.central_whatsapp enable row level security;
alter table public.central_operations enable row level security;
revoke all on public.central_whatsapp, public.central_operations from anon, authenticated;
grant select,insert,update on public.central_whatsapp, public.central_operations to service_role;
grant select on public.central_workspace to service_role;

create or replace function public.central_channel_quota()
returns boolean
language plpgsql security definer set search_path=''
as $$
declare used integer;
begin
  insert into public.central_usage(day,count) values ((now() at time zone 'UTC')::date,1)
    on conflict (day) do update set count=central_usage.count+1 where central_usage.count<30
    returning count into used;
  return used is not null;
end;
$$;
revoke all on function public.central_channel_quota() from public,anon,authenticated;
grant execute on function public.central_channel_quota() to service_role;
commit;

begin;
create table if not exists public.central_connections (
  provider text primary key check (provider = 'google'),
  encrypted_token text not null
);
alter table public.central_connections enable row level security;
revoke all on public.central_connections from anon, authenticated;
grant select,insert,update on public.central_connections to service_role;
commit;

begin;
create table if not exists public.central_telegram_chat (
  id integer primary key check (id = 1),
  chat_id text not null check (chat_id ~ '^[1-9][0-9]{0,15}$')
);
create table if not exists public.central_telegram (
  id text primary key,
  sender text not null,
  body text not null,
  received_at timestamptz not null,
  status text not null check (status in ('pending','review','sending','sent','verify')),
  reply text,
  provider_id text
);
create index if not exists central_telegram_received_idx on public.central_telegram(received_at desc);
alter table public.central_telegram_chat enable row level security;
alter table public.central_telegram enable row level security;
revoke all on public.central_telegram_chat, public.central_telegram from anon, authenticated;
grant select,insert on public.central_telegram_chat to service_role;
grant select,insert,update on public.central_telegram to service_role;
commit;
