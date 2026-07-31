-- =============================================================================
-- 0023_platform_support.sql
-- Adds platform admin role + RLS policies so the dentaloka-platform admin UI
-- can manage users across all apps.
--
-- Run AFTER 0022_multiapp_user_roles.sql.
-- =============================================================================

-- Helper: is the current user a platform admin?
create or replace function public.is_platform_admin()
returns boolean
language sql
security definer
stable
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.user_app_roles
    where user_id = auth.uid()
      and app = 'platform'
      and role = 'admin'
      and is_active = true
  )
$$;

revoke execute on function public.is_platform_admin() from public;
grant  execute on function public.is_platform_admin() to authenticated;

-- Allow platform admin to read ALL user_app_roles rows (across all apps)
create policy user_app_roles_platform_admin_select on user_app_roles
  for select to authenticated
  using (public.is_platform_admin());

-- Allow platform admin to insert / update / delete user_app_roles
create policy user_app_roles_platform_admin_write on user_app_roles
  for all to authenticated
  using (public.is_platform_admin())
  with check (public.is_platform_admin());

-- Allow platform admin to manage company scope for any user
create policy user_company_scope_platform_admin on user_company_scope
  for all to authenticated
  using (public.is_platform_admin())
  with check (public.is_platform_admin());

-- Allow platform admin to read all companies (existing policy covers own scope;
-- this covers the full list needed to populate the UI picker)
create policy companies_platform_admin_select on companies
  for select to authenticated
  using (public.is_platform_admin());
