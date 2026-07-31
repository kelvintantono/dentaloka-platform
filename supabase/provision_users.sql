-- =============================================================================
-- provision_users.sql
-- Creates the initial Dentaloka platform user accounts and removes dev test
-- accounts.
--
-- Run in Supabase SQL Editor on the dentaloka-platform project AFTER running
-- migrations 0001–0023.
--
-- Passwords below are TEMPORARY. After first login, change them via:
--   Supabase Dashboard → Authentication → Users → [user] → Reset password
-- =============================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. superadmin  (finance: super_admin + platform: admin)
-- ---------------------------------------------------------------------------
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
    'authenticated', 'authenticated',
    'superadmin@dentaloka.com',
    crypt('1234', gen_salt('bf')),
    now(), now(), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'Super Admin'),
    false, '', '', '', ''
  );

  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), v_uid::text, v_uid,
    jsonb_build_object('sub', v_uid::text, 'email', 'superadmin@dentaloka.com'),
    'email', now(), now(), now()
  );

  -- Finance role
  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'finance', 'super_admin', true, 'Super Admin', true);

  -- Platform admin role
  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'platform', 'admin', true, 'Super Admin', true);

  raise notice 'Created: superadmin@dentaloka.com (finance: super_admin, platform: admin)';
  raise notice 'ACTION REQUIRED: change password after first login.';
end $$;

-- ---------------------------------------------------------------------------
-- 2. kelvin  (finance: ceo + platform: admin)
-- ---------------------------------------------------------------------------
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
    'authenticated', 'authenticated',
    'kelvin@dentaloka.com',
    crypt('1234', gen_salt('bf')),
    now(), now(), now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('display_name', 'Kelvin Tantono'),
    false, '', '', '', ''
  );

  insert into auth.identities (id, provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), v_uid::text, v_uid,
    jsonb_build_object('sub', v_uid::text, 'email', 'kelvin@dentaloka.com'),
    'email', now(), now(), now()
  );

  -- Finance role
  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'finance', 'ceo', true, 'Kelvin Tantono', true);

  -- Platform admin role
  insert into user_app_roles (user_id, app, role, all_companies, display_name, is_active)
  values (v_uid, 'platform', 'admin', true, 'Kelvin Tantono', true);

  raise notice 'Created: kelvin@dentaloka.com (finance: ceo, platform: admin)';
  raise notice 'ACTION REQUIRED: change password after first login.';
end $$;

-- ---------------------------------------------------------------------------
-- 3. Remove dev test accounts
-- Cascade deletes user_app_roles and user_company_scope automatically.
-- ---------------------------------------------------------------------------
do $$
declare
  emails text[] := array[
    'ceo@test.zirmon.dev',
    'superadmin@test.zirmon.dev',
    'adminsenior@test.zirmon.dev',
    'admin@test.zirmon.dev',
    'staff@test.zirmon.dev',
    'staffb@test.zirmon.dev'
  ];
  e text;
  deleted_count int := 0;
begin
  foreach e in array emails loop
    if exists (select 1 from auth.users where email = e) then
      delete from auth.users where email = e;
      deleted_count := deleted_count + 1;
      raise notice 'Deleted: %', e;
    end if;
  end loop;
  raise notice 'Removed % dev test account(s).', deleted_count;
end $$;

-- ---------------------------------------------------------------------------
-- Summary
-- ---------------------------------------------------------------------------
select
  u.email,
  uar.app,
  uar.role,
  uar.all_companies,
  uar.display_name
from auth.users u
join user_app_roles uar on uar.user_id = u.id
where u.email like '%@dentaloka.com'
order by u.email, uar.app;
