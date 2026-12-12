begin;

create table if not exists public.central_client_workspaces (
  user_id uuid primary key references auth.users(id) on delete cascade,
  active boolean not null default true,
  data jsonb not null default '{}'::jsonb,
  revision integer not null default 0
);

create table if not exists public.central_client_usage (
  user_id uuid not null references public.central_client_workspaces(user_id) on delete cascade,
  day date not null,
  count integer not null default 0,
  primary key (user_id, day)
);

create table if not exists public.central_client_connections (
  user_id uuid not null references public.central_client_workspaces(user_id) on delete cascade,
  provider text not null check (provider = 'google'),
  encrypted_token text not null,
  primary key (user_id, provider)
);

create table if not exists public.central_client_operations (
  user_id uuid not null references public.central_client_workspaces(user_id) on delete cascade,
  id uuid not null,
  agent text not null,
  action text not null,
  status text not null check (status in ('processing','review','done')),
  result jsonb,
  created_at timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists central_client_operations_agent_idx
  on public.central_client_operations(user_id, agent, created_at desc);

alter table public.central_client_workspaces enable row level security;
alter table public.central_client_usage enable row level security;
alter table public.central_client_connections enable row level security;
alter table public.central_client_operations enable row level security;
revoke all on public.central_client_workspaces, public.central_client_usage,
  public.central_client_connections, public.central_client_operations from public, anon, authenticated;
grant select on public.central_client_workspaces to authenticated, service_role;
grant select, insert, update on public.central_client_connections, public.central_client_operations to service_role;

do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_policies where schemaname = 'public'
      and tablename = 'central_client_workspaces' and policyname = 'central_client_reads_own_workspace'
  ) then
    create policy central_client_reads_own_workspace on public.central_client_workspaces
      for select to authenticated using (active and user_id = (select auth.uid()));
  end if;
end;
$$;

create or replace function public.central_save_client_workspace(new_data jsonb, expected_revision integer)
returns integer
language plpgsql security definer set search_path = ''
as $$
declare next_revision integer;
begin
  if new_data is null or jsonb_typeof(new_data) <> 'object' or octet_length(new_data::text) > 2000000 then
    raise exception 'invalid workspace';
  end if;
  update public.central_client_workspaces
    set data = new_data, revision = revision + 1
    where user_id = (select auth.uid()) and active and revision = expected_revision
    returning revision into next_revision;
  return next_revision;
end;
$$;

create or replace function public.central_client_chat_quota()
returns boolean
language plpgsql security definer set search_path = ''
as $$
declare
  client_id uuid := auth.uid();
  today date := (now() at time zone 'UTC')::date;
  used integer;
begin
  if not exists (select 1 from public.central_client_workspaces where user_id = client_id and active) then
    return false;
  end if;
  insert into public.central_client_usage(user_id,day,count) values (client_id,today,1)
    on conflict (user_id,day) do update
      set count = central_client_usage.count + 1 where central_client_usage.count < 12
    returning count into used;
  if used is null then return false; end if;

  insert into public.central_usage(day,count) values (today,1)
    on conflict (day) do update set count = central_usage.count + 1 where central_usage.count < 30
    returning count into used;
  if used is not null then return true; end if;

  update public.central_client_usage set count = count - 1
    where user_id = client_id and day = today;
  return false;
end;
$$;

revoke all on function public.central_save_client_workspace(jsonb,integer), public.central_client_chat_quota()
  from public, anon, authenticated;
grant execute on function public.central_save_client_workspace(jsonb,integer), public.central_client_chat_quota()
  to authenticated;

commit;
