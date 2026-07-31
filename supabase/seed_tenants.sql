-- =============================================================================
-- seed_tenants.sql
-- Initial tenant + user data for the dentaloka-platform project.
-- Run AFTER all migrations (0001–0024) in Supabase SQL Editor.
--
-- Creates:
--   • Zirmon tenant (slug: zirmon) with finance module enabled
--   • Platform admin accounts: kelvin + superadmin (login at platform.dentaloka.com)
--   • Zirmon tenant admin: zirmonadmin (login at zirmon.dentaloka.com)
--
-- All passwords are TEMPORARY (1234). Change via Supabase Dashboard after
-- first login: Authentication → Users → [user] → Reset password.
-- =============================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. Zirmon tenant
-- ---------------------------------------------------------------------------

insert into tenants (slug, name, domain)
values ('zirmon', 'Zirmon Dental Atelier', 'zirmon.dentaloka.com')
on conflict (slug) do nothing;

-- Activate finance module for Zirmon
insert into tenant_modules (tenant_id, module_code)
select t.id, 'finance' from tenants t where t.slug = 'zirmon'
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- 2. Platform admin accounts (login at platform.dentaloka.com)
--    Email format: username@dentaloka.com (no tenant subdomain)
-- ---------------------------------------------------------------------------

-- kelvin — CEO + Platform Admin
do $$
declare v_uid uuid := gen_random_uuid();
begin
  if exists (select 1 from auth.users where email = 'kelvin@dentaloka.com') then
    raise notice 'kelvin already exists — skipped.'; return;
  end if;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data, is_super_admin,
    confirmation_token, recovery_token, email_change_token_new, email_change
  ) values (
    '00000000-0000-0000-0000-000000000000', v_uid,
    'authenticated', 'authenticated', 'kelvin@dentaloka.com',
    crypt('1234', gen_salt('bf')), now(), now(), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'Kelvin Tantono'),
    false, '', '', '', ''
  );
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_uid::text, v_uid,
    jsonb_build_object('sub', v_uid::text, 'email', 'kelvin@dentaloka.com'),
    'email', now(), now(), now());

  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'platform', 'admin', true, 'Kelvin Tantono', true);

  raise notice 'Created: kelvin@dentaloka.com (platform admin / CEO)';
end $$;

-- superadmin — Platform Admin
do $$
declare v_uid uuid := gen_random_uuid();
begin
  if exists (select 1 from auth.users where email = 'superadmin@dentaloka.com') then
    raise notice 'superadmin already exists — skipped.'; return;
  end if;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data, is_super_admin,
    confirmation_token, recovery_token, email_change_token_new, email_change
  ) values (
    '00000000-0000-0000-0000-000000000000', v_uid,
    'authenticated', 'authenticated', 'superadmin@dentaloka.com',
    crypt('1234', gen_salt('bf')), now(), now(), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'Super Admin'),
    false, '', '', '', ''
  );
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_uid::text, v_uid,
    jsonb_build_object('sub', v_uid::text, 'email', 'superadmin@dentaloka.com'),
    'email', now(), now(), now());

  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'platform', 'admin', true, 'Super Admin', true);

  raise notice 'Created: superadmin@dentaloka.com (platform admin)';
end $$;

-- ---------------------------------------------------------------------------
-- 3. Zirmon tenant admin (login at zirmon.dentaloka.com)
--    Email format: username@zirmon.dentaloka.com
-- ---------------------------------------------------------------------------

do $$
declare
  v_uid    uuid := gen_random_uuid();
  v_tid    uuid;
  v_tu_id  uuid;
begin
  select id into v_tid from tenants where slug = 'zirmon';

  if exists (select 1 from auth.users where email = 'admin@zirmon.dentaloka.com') then
    raise notice 'zirmon admin already exists — skipped.'; return;
  end if;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data, is_super_admin,
    confirmation_token, recovery_token, email_change_token_new, email_change
  ) values (
    '00000000-0000-0000-0000-000000000000', v_uid,
    'authenticated', 'authenticated', 'admin@zirmon.dentaloka.com',
    crypt('1234', gen_salt('bf')), now(), now(), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'Zirmon Admin'),
    false, '', '', '', ''
  );
  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_uid::text, v_uid,
    jsonb_build_object('sub', v_uid::text, 'email', 'admin@zirmon.dentaloka.com'),
    'email', now(), now(), now());

  insert into tenant_users (tenant_id, auth_user_id, username, display_name, tenant_role, is_active)
  values (v_tid, v_uid, 'admin', 'Zirmon Admin', 'admin', true)
  returning id into v_tu_id;

  insert into tenant_user_module_roles (tenant_user_id, module_code, role)
  values (v_tu_id, 'finance', 'admin_senior');

  raise notice 'Created: admin@zirmon.dentaloka.com (tenant admin, finance: admin_senior)';
end $$;

-- ---------------------------------------------------------------------------
-- 4. Remove dev test accounts (if they exist)
-- ---------------------------------------------------------------------------

do $$
declare
  emails text[] := array[
    'ceo@test.zirmon.dev', 'superadmin@test.zirmon.dev',
    'adminsenior@test.zirmon.dev', 'admin@test.zirmon.dev',
    'staff@test.zirmon.dev', 'staffb@test.zirmon.dev',
    'admin@dentaloka.com', 'senioradmin@dentaloka.com',
    'kelvintantono@dentaloka.com'
  ];
  e text; n int := 0;
begin
  foreach e in array emails loop
    if exists (select 1 from auth.users where email = e) then
      delete from auth.users where email = e;
      n := n + 1;
      raise notice 'Removed: %', e;
    end if;
  end loop;
  raise notice 'Removed % old account(s).', n;
end $$;

-- ---------------------------------------------------------------------------
-- Summary
-- ---------------------------------------------------------------------------
select u.email, uar.app, uar.role, uar.display_name, 'platform' as scope
from auth.users u join user_app_roles uar on uar.user_id = u.id
union all
select u.email, tmr.module_code, tmr.role, tu.display_name, t.slug
from auth.users u
join tenant_users tu on tu.auth_user_id = u.id
join tenant_user_module_roles tmr on tmr.tenant_user_id = tu.id
join tenants t on t.id = tu.tenant_id
order by 1, 2;
