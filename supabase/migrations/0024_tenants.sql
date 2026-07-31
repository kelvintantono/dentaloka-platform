-- =============================================================================
-- 0024_tenants.sql
-- Multi-tenant platform schema: tenants, modules, tenant_modules,
-- tenant_users, tenant_user_module_roles.
--
-- Run BEFORE finance migration 0023_tenant_refactor.sql, because finance
-- tables will gain a tenant_id FK that references public.tenants here.
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- Tenants (branches / client dental labs)
-- slug  = URL-safe identifier: '8lab', 'zirmon', 'airlab'
-- domain = full subdomain: '8lab.dentaloka.com'
-- ---------------------------------------------------------------------------

create table if not exists tenants (
  id         uuid        primary key default gen_random_uuid(),
  slug       text        not null unique,
  name       text        not null,
  domain     text        unique,
  is_active  boolean     not null default true,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Modules (purchasable feature sets)
-- ---------------------------------------------------------------------------

create table if not exists modules (
  code       text        primary key,
  name       text        not null,
  is_active  boolean     not null default true,
  created_at timestamptz not null default now()
);

-- Seed canonical module list
insert into modules (code, name) values
  ('finance',    'Finance & Accounting'),
  ('operations', 'Operations Management'),
  ('screening',  'Patient Screening')
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------
-- Modules activated per tenant (platform admin toggles these)
-- ---------------------------------------------------------------------------

create table if not exists tenant_modules (
  tenant_id   uuid        not null references tenants(id)  on delete cascade,
  module_code text        not null references modules(code) on delete cascade,
  enabled_at  timestamptz not null default now(),
  enabled_by  uuid        references auth.users(id),
  primary key (tenant_id, module_code)
);

-- ---------------------------------------------------------------------------
-- Users within a tenant
-- auth_user_id is GLOBALLY unique: one Supabase auth account = one tenant.
-- Email is encoded as username@tenant-slug.dentaloka.com.
-- ---------------------------------------------------------------------------

create table if not exists tenant_users (
  id           uuid        primary key default gen_random_uuid(),
  tenant_id    uuid        not null references tenants(id) on delete cascade,
  auth_user_id uuid        not null references auth.users(id) on delete cascade,
  username     text        not null,
  display_name text,
  tenant_role  text        not null default 'member', -- 'admin' | 'member'
  is_active    boolean     not null default true,
  created_at   timestamptz not null default now(),
  unique (tenant_id, username),     -- username unique within tenant
  unique (auth_user_id)             -- one auth account = one tenant
);

-- ---------------------------------------------------------------------------
-- Module-specific roles per tenant user
-- role values are module-defined (e.g. finance: admin / admin_senior / ceo)
-- ---------------------------------------------------------------------------

create table if not exists tenant_user_module_roles (
  tenant_user_id uuid not null references tenant_users(id) on delete cascade,
  module_code    text not null references modules(code),
  role           text not null,
  primary key (tenant_user_id, module_code)
);

-- ---------------------------------------------------------------------------
-- Helper functions (platform-side)
-- ---------------------------------------------------------------------------

-- Already defined in 0023_platform_support.sql:
--   is_platform_admin() → checks user_app_roles where app='platform', role='admin'
-- Used below in RLS.

-- Current user's tenant (null if they are a platform admin with no tenant)
create or replace function public.current_tenant_id()
returns uuid
language sql security definer stable
set search_path = public, pg_temp
as $$
  select tenant_id from public.tenant_users
  where auth_user_id = auth.uid() and is_active = true
  limit 1
$$;

-- Is the current user an admin within their own tenant?
create or replace function public.is_tenant_admin()
returns boolean
language sql security definer stable
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.tenant_users
    where auth_user_id = auth.uid()
      and tenant_role = 'admin'
      and is_active = true
  )
$$;

revoke execute on function public.current_tenant_id() from public;
revoke execute on function public.is_tenant_admin()   from public;
grant  execute on function public.current_tenant_id() to authenticated;
grant  execute on function public.is_tenant_admin()   to authenticated;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------

alter table tenants                  enable row level security;
alter table tenant_modules           enable row level security;
alter table tenant_users             enable row level security;
alter table tenant_user_module_roles enable row level security;
-- modules: no RLS needed (public reference table, read-only for clients)

-- ---- tenants ----
-- Platform admin: full access. Authenticated users: read own tenant only.
create policy tenants_select on tenants
  for select to authenticated
  using (
    public.is_platform_admin()
    or id = public.current_tenant_id()
  );

create policy tenants_insert on tenants
  for insert to authenticated
  with check (public.is_platform_admin());

create policy tenants_update on tenants
  for update to authenticated
  using  (public.is_platform_admin())
  with check (public.is_platform_admin());

-- ---- tenant_modules ----
create policy tenant_modules_select on tenant_modules
  for select to authenticated
  using (
    public.is_platform_admin()
    or tenant_id = public.current_tenant_id()
  );

create policy tenant_modules_manage on tenant_modules
  for all to authenticated
  using  (public.is_platform_admin())
  with check (public.is_platform_admin());

-- ---- tenant_users ----
-- Platform admin: full access.
-- Tenant admin: read/write own tenant.
-- Regular member: read own row only.
create policy tenant_users_select on tenant_users
  for select to authenticated
  using (
    public.is_platform_admin()
    or auth_user_id = auth.uid()
    or (public.is_tenant_admin() and tenant_id = public.current_tenant_id())
  );

create policy tenant_users_insert on tenant_users
  for insert to authenticated
  with check (
    public.is_platform_admin()
    or (public.is_tenant_admin() and tenant_id = public.current_tenant_id())
  );

create policy tenant_users_update on tenant_users
  for update to authenticated
  using (
    public.is_platform_admin()
    or (public.is_tenant_admin() and tenant_id = public.current_tenant_id())
  )
  with check (
    public.is_platform_admin()
    or (public.is_tenant_admin() and tenant_id = public.current_tenant_id())
  );

-- ---- tenant_user_module_roles ----
create policy tumr_select on tenant_user_module_roles
  for select to authenticated
  using (
    public.is_platform_admin()
    or tenant_user_id in (
      select id from public.tenant_users
      where auth_user_id = auth.uid()
         or (public.is_tenant_admin() and tenant_id = public.current_tenant_id())
    )
  );

create policy tumr_manage on tenant_user_module_roles
  for all to authenticated
  using (
    public.is_platform_admin()
    or (
      public.is_tenant_admin()
      and tenant_user_id in (
        select id from public.tenant_users
        where tenant_id = public.current_tenant_id()
      )
    )
  )
  with check (
    public.is_platform_admin()
    or (
      public.is_tenant_admin()
      and tenant_user_id in (
        select id from public.tenant_users
        where tenant_id = public.current_tenant_id()
      )
    )
  );

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------

grant select, insert, update on tenants                  to authenticated;
grant select, insert, update, delete on tenant_modules   to authenticated;
grant select, insert, update on tenant_users             to authenticated;
grant select, insert, update, delete on tenant_user_module_roles to authenticated;
grant select on modules                                  to authenticated;

commit;
