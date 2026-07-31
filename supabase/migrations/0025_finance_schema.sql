-- =============================================================================
-- DENTALOKA FINANCE — FINAL TENANT-AWARE SCHEMA
-- Combined from all migrations (0001-0023) with final state from 0023_tenant_refactor.sql
-- 
-- This SQL creates a complete, production-ready finance schema for a fresh
-- Supabase project that already has the platform layer:
--   - tenants, modules, tenant_modules, tenant_users, tenant_user_module_roles
--   - is_platform_admin(), current_tenant_id()
--
-- NO COMPANIES TABLE — replaced by tenants (in platform layer)
-- NO user_company_scope — not needed with tenant system
-- NO super_admin or staff_input roles — replaced by tenant module roles
-- Roles are TEXT (not enum) — 'admin', 'admin_senior', 'ceo'
--
-- To run: execute this entire script on a fresh dentaloka-platform Supabase project
-- =============================================================================

begin;

create extension if not exists pgcrypto;

-- -----------------------------------------------------------------------
-- 1. ENUMS
-- -----------------------------------------------------------------------

create type visibility_level as enum (
  'PUBLIC',
  'MANAGEMENT',
  'CEO_PRIVATE'
);

create type transaction_status as enum (
  'draft',
  'submitted',
  'approved',
  'rejected',
  'cancelled',
  'reopened'
);

create type counterparty_type as enum (
  'customer',
  'supplier',
  'employee',
  'owner',
  'bank',
  'government',
  'related_company',
  'other'
);

create type payment_account_type as enum (
  'bank',
  'cash',
  'petty_cash'
);

create type journal_account_type as enum (
  'asset',
  'liability',
  'equity',
  'revenue',
  'expense'
);

create type entry_side as enum (
  'debit',
  'credit'
);

create type mapping_source as enum (
  'PAYMENT_ACCOUNT',
  'TRANSFER_TO_PAYMENT_ACCOUNT',
  'FIXED_ACCOUNT',
  'SUBCATEGORY_ACCOUNT'
);

create type cash_direction as enum (
  'inflow',
  'outflow',
  'none',
  'internal_transfer'
);

create type pl_impact as enum (
  'revenue',
  'expense',
  'none'
);

create type payment_status_kind as enum (
  'paid',
  'unpaid',
  'n_a'
);

-- -----------------------------------------------------------------------
-- 2. TABLES — chart of accounts + master data (global, no tenant_id)
-- -----------------------------------------------------------------------

create table journal_accounts (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique,
  name_id      text not null,
  name_en      text not null,
  account_type journal_account_type not null,
  is_active    boolean not null default true,
  created_at   timestamptz not null default now()
);

create table transaction_types (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table financial_categories (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table subcategories (
  id                     uuid primary key default gen_random_uuid(),
  financial_category_id  uuid not null references financial_categories (id),
  code                   text not null,
  name_id                text not null,
  name_en                text not null,
  journal_account_id     uuid references journal_accounts (id),
  is_active              boolean not null default true,
  created_at             timestamptz not null default now(),
  unique (financial_category_id, code)
);

create table cost_centres (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table products (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table projects (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table campaigns (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

create table journal_mapping_rules (
  id                   uuid primary key default gen_random_uuid(),
  rule_code            text not null,
  transaction_type_code text not null references transaction_types (code),
  payment_status       payment_status_kind not null,
  debit_source         mapping_source not null,
  debit_account_code   text references journal_accounts (code),
  credit_source        mapping_source not null,
  credit_account_code  text references journal_accounts (code),
  cash_direction       cash_direction not null,
  pl_impact            pl_impact not null,
  version              int not null default 1,
  is_active            boolean not null default true,
  description          text,
  created_at           timestamptz not null default now(),
  unique (rule_code, version),
  constraint debit_fixed_requires_code
    check (debit_source <> 'FIXED_ACCOUNT' or debit_account_code is not null),
  constraint credit_fixed_requires_code
    check (credit_source <> 'FIXED_ACCOUNT' or credit_account_code is not null)
);

-- -----------------------------------------------------------------------
-- 3. TABLES — tenant-scoped financial data
-- -----------------------------------------------------------------------

create table payment_accounts (
  id                 uuid primary key default gen_random_uuid(),
  tenant_id          uuid not null references tenants (id) on delete cascade,
  type               payment_account_type not null,
  code               text not null,
  name_id            text not null,
  name_en            text not null,
  journal_account_id uuid not null references journal_accounts (id),
  is_ceo_restricted  boolean not null default false,
  is_active          boolean not null default true,
  created_at         timestamptz not null default now(),
  unique (tenant_id, code)
);

create table counterparties (
  id         uuid primary key default gen_random_uuid(),
  tenant_id  uuid not null references tenants (id) on delete cascade,
  type       counterparty_type not null,
  code       text not null,
  name_id    text not null,
  name_en    text not null,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  unique (tenant_id, code)
);

create table transactions (
  id                              uuid primary key default gen_random_uuid(),
  tenant_id                       uuid not null references tenants (id) on delete cascade,
  transaction_date                date not null,
  transaction_type_id             uuid not null references transaction_types (id),
  amount                          numeric(18, 2) not null check (amount > 0),
  quantity                        numeric(18, 3) default null,
  unit                            text default null,
  counterparty_id                 uuid references counterparties (id),
  payment_account_id              uuid references payment_accounts (id),
  transfer_to_payment_account_id  uuid references payment_accounts (id),
  financial_category_id           uuid not null references financial_categories (id),
  subcategory_id                  uuid not null references subcategories (id),
  cost_centre_id                  uuid references cost_centres (id),
  product_id                      uuid references products (id),
  project_id                      uuid references projects (id),
  campaign_id                     uuid references campaigns (id),
  description                     text not null check (char_length(description) >= 10),
  visibility                      visibility_level not null default 'PUBLIC',
  status                          transaction_status not null default 'draft',
  payment_status                  payment_status_kind not null default 'n_a',
  rejected_reason                 text,
  created_by                      uuid not null references auth.users (id),
  submitted_by                    uuid references auth.users (id),
  approved_by                     uuid references auth.users (id),
  created_at                      timestamptz not null default now(),
  updated_at                      timestamptz not null default now(),
  submitted_at                    timestamptz,
  approved_at                     timestamptz,
  check (
    transfer_to_payment_account_id is null
    or transfer_to_payment_account_id <> payment_account_id
  )
);

create table journal_entries (
  id            uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references transactions (id),
  rule_code     text not null,
  rule_version  int not null,
  posted_at     timestamptz not null default now(),
  posted_by     uuid references auth.users (id),
  unique (transaction_id, rule_version)
);

create table journal_entry_lines (
  id               uuid primary key default gen_random_uuid(),
  journal_entry_id uuid not null references journal_entries (id) on delete cascade,
  journal_account_id uuid not null references journal_accounts (id),
  side             entry_side not null,
  amount           numeric(18, 2) not null check (amount > 0),
  created_at       timestamptz not null default now()
);

-- -----------------------------------------------------------------------
-- 4. TABLE — append-only audit_log (actor_role is now TEXT not enum)
-- -----------------------------------------------------------------------

create table audit_log (
  id             bigint generated always as identity primary key,
  occurred_at    timestamptz not null default now(),
  actor_user_id  uuid references auth.users (id),
  actor_role     text,
  action         text not null,
  entity_table   text,
  entity_id      uuid,
  old_value      jsonb,
  new_value      jsonb,
  reason         text,
  metadata       jsonb
);

comment on table audit_log is
  'Append-only. No UPDATE/DELETE is permitted by anyone, including table '
  'owners — enforced by trigger, not just RLS. Writes happen via '
  'SECURITY DEFINER functions.';

-- -----------------------------------------------------------------------
-- 5. TABLES — reopen workflow
-- -----------------------------------------------------------------------

create table reopen_requests (
  id             uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references transactions (id),
  reason         text not null,
  status         text not null default 'pending'
                   check (status in ('pending', 'approved', 'denied')),
  created_by     uuid not null references auth.users (id),
  reviewed_by    uuid references auth.users (id),
  reviewed_at    timestamptz,
  created_at     timestamptz not null default now()
);

comment on table reopen_requests is
  'Tracks requests to reopen (unlock for correction) an approved transaction. '
  'Status changes are made exclusively via SECURITY DEFINER functions — no direct '
  'client UPDATE.';

-- -----------------------------------------------------------------------
-- 6. TABLES — transaction attachments
-- -----------------------------------------------------------------------

create table transaction_attachments (
  id                uuid primary key default gen_random_uuid(),
  transaction_id    uuid references transactions (id) on delete cascade,
  storage_path      text not null,
  original_filename text not null,
  content_type      text not null,
  uploaded_by       uuid not null references auth.users (id),
  created_at        timestamptz not null default now()
);

-- -----------------------------------------------------------------------
-- 7. TABLES — historical import (internal tool)
-- -----------------------------------------------------------------------

create table import_batches (
  id         uuid primary key default gen_random_uuid(),
  tenant_id  uuid not null references tenants (id),
  label      text not null,
  status     text not null default 'open'
               check (status in ('open', 'classifying', 'ready_for_review', 'promoting', 'completed')),
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table raw_transaction_imports (
  id                uuid primary key default gen_random_uuid(),
  batch_id          uuid not null references import_batches (id) on delete cascade,
  row_number        int not null,

  source_date        date not null,
  source_description text not null,
  source_amount       numeric(18, 2) not null check (source_amount > 0),
  source_direction    text not null check (source_direction in ('debit', 'kredit')),

  ai_transaction_type_code   text,
  ai_financial_category_code text,
  ai_subcategory_code        text,
  ai_payment_status          text check (ai_payment_status in ('paid', 'unpaid', 'n_a')),
  ai_payment_account_code    text,
  ai_confidence              numeric(3, 2),
  ai_notes                   text,

  final_transaction_type_code   text,
  final_financial_category_code text,
  final_subcategory_code        text,
  final_payment_status          payment_status_kind,
  final_payment_account_code    text,
  final_description              text,
  final_amount                   numeric(18, 2),

  status         text not null default 'pending'
                   check (status in (
                     'pending', 'ai_suggested', 'reviewed', 'created', 'imported', 'error', 'skipped'
                   )),
  transaction_id uuid references transactions (id),
  error_message  text,

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  unique (batch_id, row_number)
);

create index idx_raw_transaction_imports_batch_status
  on raw_transaction_imports (batch_id, status);

-- -----------------------------------------------------------------------
-- 8. HELPER FUNCTIONS — finance tenant-aware
-- -----------------------------------------------------------------------

create or replace function public.current_finance_role()
returns text
language sql security definer stable
set search_path = public, pg_temp
as $$
  select tmr.role
  from   public.tenant_users             tu
  join   public.tenant_user_module_roles tmr on tmr.tenant_user_id = tu.id
  where  tu.auth_user_id = auth.uid()
    and  tu.is_active    = true
    and  tmr.module_code = 'finance'
  limit 1
$$;

create or replace function public.is_active_finance_user()
returns boolean
language sql security definer stable
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from   public.tenant_users             tu
    join   public.tenant_user_module_roles tmr on tmr.tenant_user_id = tu.id
    where  tu.auth_user_id = auth.uid()
      and  tu.is_active    = true
      and  tmr.module_code = 'finance'
  )
$$;

create or replace function public.is_finance_ceo()
returns boolean
language sql security definer stable
set search_path = public, pg_temp
as $$
  select public.current_finance_role() = 'ceo'
$$;

create or replace function public.is_finance_admin_senior()
returns boolean
language sql security definer stable
set search_path = public, pg_temp
as $$
  select public.current_finance_role() = 'admin_senior'
$$;

revoke execute on function public.current_finance_role()    from public;
revoke execute on function public.is_active_finance_user()  from public;
revoke execute on function public.is_finance_ceo()          from public;
revoke execute on function public.is_finance_admin_senior() from public;

grant execute on function public.current_finance_role()    to authenticated;
grant execute on function public.is_active_finance_user()  to authenticated;
grant execute on function public.is_finance_ceo()          to authenticated;
grant execute on function public.is_finance_admin_senior() to authenticated;

-- -----------------------------------------------------------------------
-- 9. HELPER FUNCTIONS — SECURITY DEFINER RPCs
-- -----------------------------------------------------------------------

create or replace function public.resolve_mapping_account(
  p_source       mapping_source,
  p_account_code text,
  p_tx           transactions
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_id uuid;
begin
  case p_source
    when 'PAYMENT_ACCOUNT' then
      select journal_account_id into v_id
      from payment_accounts where id = p_tx.payment_account_id;
      if not found or v_id is null then
        raise exception 'No payment_account or no linked journal_account for PAYMENT_ACCOUNT source (payment_account_id=%)', p_tx.payment_account_id;
      end if;

    when 'TRANSFER_TO_PAYMENT_ACCOUNT' then
      select journal_account_id into v_id
      from payment_accounts where id = p_tx.transfer_to_payment_account_id;
      if not found or v_id is null then
        raise exception 'No destination payment_account for TRANSFER_TO_PAYMENT_ACCOUNT source';
      end if;

    when 'FIXED_ACCOUNT' then
      select id into v_id from journal_accounts where code = p_account_code;
      if not found then
        raise exception 'Fixed journal account not found: %', p_account_code;
      end if;

    when 'SUBCATEGORY_ACCOUNT' then
      select journal_account_id into v_id
      from subcategories where id = p_tx.subcategory_id;
      if v_id is null then
        raise exception 'Subcategory (id=%) has no mapped journal account. '
          'Update subcategories.journal_account_id before posting.', p_tx.subcategory_id;
      end if;

    else
      raise exception 'Unknown mapping_source: %', p_source;
  end case;

  return v_id;
end;
$$;

create or replace function public.approve_and_post(p_transaction_id uuid)
returns json
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_tx             transactions%rowtype;
  v_rule           journal_mapping_rules%rowtype;
  v_entry_id       uuid;
  v_debit_acct_id  uuid;
  v_credit_acct_id uuid;
  v_caller         uuid        := auth.uid();
  v_caller_role    text        := public.current_finance_role();
begin
  select * into v_tx from transactions where id = p_transaction_id for update;
  if not found then
    raise exception 'Transaction not found: %', p_transaction_id;
  end if;

  if v_tx.status <> 'submitted' then
    raise exception 'Transaction must be in submitted status to approve (current: %)', v_tx.status;
  end if;

  if v_caller_role not in ('admin_senior', 'ceo') then
    raise exception 'Only admin_senior or ceo may approve transactions';
  end if;

  if not (public.is_active_finance_user() and v_tx.tenant_id = public.current_tenant_id()) then
    raise exception 'You do not have access to tenant %', v_tx.tenant_id;
  end if;

  if v_tx.created_by = v_caller then
    raise exception 'Self-approval is not permitted';
  end if;

  if v_tx.visibility = 'CEO_PRIVATE' and v_caller_role <> 'ceo' then
    insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id)
    values (v_caller, v_caller_role, 'UNAUTHORIZED_CEO_PRIVATE_APPROVE_ATTEMPT', 'transactions', p_transaction_id);
    raise exception 'CEO_PRIVATE transactions can only be approved by the CEO';
  end if;

  select mr.*
  into   v_rule
  from   journal_mapping_rules mr
  join   transaction_types tt on tt.code = mr.transaction_type_code
  where  tt.id          = v_tx.transaction_type_id
    and  mr.payment_status = v_tx.payment_status
    and  mr.is_active   = true
  limit 1;

  if not found then
    raise exception
      'No active mapping rule for transaction_type_id=% with payment_status=%',
      v_tx.transaction_type_id, v_tx.payment_status;
  end if;

  select id into v_entry_id
  from journal_entries
  where transaction_id = p_transaction_id
    and rule_version   = v_rule.version;

  if found then
    return json_build_object(
      'journal_entry_id', v_entry_id,
      'rule_code',         v_rule.rule_code,
      'idempotent',        true
    );
  end if;

  v_debit_acct_id  := public.resolve_mapping_account(v_rule.debit_source,  v_rule.debit_account_code,  v_tx);
  v_credit_acct_id := public.resolve_mapping_account(v_rule.credit_source, v_rule.credit_account_code, v_tx);

  insert into journal_entries (transaction_id, rule_code, rule_version, posted_by)
  values (p_transaction_id, v_rule.rule_code, v_rule.version, v_caller)
  returning id into v_entry_id;

  insert into journal_entry_lines (journal_entry_id, journal_account_id, side, amount)
  values
    (v_entry_id, v_debit_acct_id,  'debit',  v_tx.amount),
    (v_entry_id, v_credit_acct_id, 'credit', v_tx.amount);

  update transactions
  set    status      = 'approved',
         approved_by = v_caller,
         approved_at = now()
  where  id          = p_transaction_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, new_value)
  values (
    v_caller, v_caller_role, 'APPROVE_AND_POST', 'transactions', p_transaction_id,
    jsonb_build_object(
      'journal_entry_id', v_entry_id,
      'rule_code',        v_rule.rule_code,
      'rule_version',     v_rule.version,
      'amount',           v_tx.amount
    )
  );

  return json_build_object(
    'journal_entry_id', v_entry_id,
    'rule_code',         v_rule.rule_code,
    'idempotent',        false
  );
end;
$$;

create or replace function public.reject_transaction(
  p_transaction_id uuid,
  p_reason         text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_tx          transactions%rowtype;
  v_caller      uuid     := auth.uid();
  v_caller_role text     := public.current_finance_role();
begin
  select * into v_tx from transactions where id = p_transaction_id for update;

  if not found then
    raise exception 'Transaction not found: %', p_transaction_id;
  end if;
  if v_tx.status <> 'submitted' then
    raise exception 'Only submitted transactions can be rejected (current: %)', v_tx.status;
  end if;
  if v_caller_role not in ('admin_senior', 'ceo') then
    raise exception 'Only admin_senior or ceo may reject transactions';
  end if;
  if not (public.is_active_finance_user() and v_tx.tenant_id = public.current_tenant_id()) then
    raise exception 'Tenant access denied';
  end if;
  if v_tx.created_by = v_caller then
    raise exception 'Self-rejection is not permitted';
  end if;
  if p_reason is null or length(trim(p_reason)) < 3 then
    raise exception 'A rejection reason of at least 3 characters is required';
  end if;

  update transactions
  set status = 'rejected', rejected_reason = p_reason
  where id = p_transaction_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, new_value)
  values (
    v_caller, v_caller_role, 'REJECT', 'transactions', p_transaction_id,
    jsonb_build_object('reason', p_reason)
  );
end;
$$;

create or replace function public.submit_transaction(p_transaction_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_tx          transactions%rowtype;
  v_caller      uuid     := auth.uid();
  v_caller_role text     := public.current_finance_role();
begin
  select * into v_tx from transactions where id = p_transaction_id for update;

  if not found then
    raise exception 'Transaction not found: %', p_transaction_id;
  end if;

  if v_tx.status not in ('draft', 'reopened') then
    raise exception 'Only draft or reopened transactions can be submitted (current: %)', v_tx.status;
  end if;

  if v_tx.created_by <> v_caller then
    raise exception 'Only the transaction creator may submit it';
  end if;

  if not (public.is_active_finance_user() and v_tx.tenant_id = public.current_tenant_id()) then
    raise exception 'Tenant access denied';
  end if;

  if v_caller_role not in ('admin', 'admin_senior', 'ceo') then
    raise exception 'Role % cannot submit transactions', v_caller_role;
  end if;

  update transactions
  set    status       = 'submitted',
         submitted_by = v_caller,
         submitted_at = now()
  where  id           = p_transaction_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id)
  values (v_caller, v_caller_role, 'SUBMIT', 'transactions', p_transaction_id);
end;
$$;

create or replace function public.request_reopen(
  p_transaction_id uuid,
  p_reason         text
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_tx          transactions%rowtype;
  v_request_id  uuid;
  v_caller      uuid     := auth.uid();
  v_caller_role text     := public.current_finance_role();
begin
  select * into v_tx from transactions where id = p_transaction_id;

  if not found then
    raise exception 'Transaction not found: %', p_transaction_id;
  end if;
  if v_tx.status <> 'approved' then
    raise exception 'Only approved transactions can be requested for reopen (current: %)', v_tx.status;
  end if;
  if not (public.is_active_finance_user() and v_tx.tenant_id = public.current_tenant_id()) then
    raise exception 'Tenant access denied';
  end if;
  if p_reason is null or length(trim(p_reason)) < 3 then
    raise exception 'A reopen reason of at least 3 characters is required';
  end if;

  if exists (
    select 1 from reopen_requests
    where transaction_id = p_transaction_id and status = 'pending'
  ) then
    raise exception 'A reopen request for this transaction is already pending';
  end if;

  insert into reopen_requests (transaction_id, reason, created_by)
  values (p_transaction_id, p_reason, v_caller)
  returning id into v_request_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, new_value)
  values (
    v_caller, v_caller_role, 'REOPEN_REQUESTED', 'transactions', p_transaction_id,
    jsonb_build_object('reopen_request_id', v_request_id, 'reason', p_reason)
  );

  return v_request_id;
end;
$$;

create or replace function public.approve_reopen(p_reopen_request_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_req           reopen_requests%rowtype;
  v_tx            transactions%rowtype;
  v_entry_ids     uuid[];
  v_caller        uuid     := auth.uid();
  v_caller_role   text     := public.current_finance_role();
begin
  if v_caller_role <> 'ceo' then
    raise exception 'Only the CEO may approve reopen requests';
  end if;

  select * into v_req from reopen_requests where id = p_reopen_request_id for update;
  if not found then raise exception 'Reopen request not found'; end if;
  if v_req.status <> 'pending' then
    raise exception 'Reopen request is already %', v_req.status;
  end if;

  select * into v_tx from transactions where id = v_req.transaction_id for update;
  if v_tx.status <> 'approved' then
    raise exception 'Transaction is no longer in approved status (current: %)', v_tx.status;
  end if;

  select array_agg(id) into v_entry_ids
  from journal_entries where transaction_id = v_req.transaction_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, old_value, reason)
  values (
    v_caller, v_caller_role, 'REOPEN_APPROVED_VOID_JOURNAL', 'transactions', v_req.transaction_id,
    jsonb_build_object(
      'voided_journal_entry_ids', v_entry_ids,
      'reopen_request_id',        p_reopen_request_id,
      'original_amount',          v_tx.amount
    ),
    v_req.reason
  );

  delete from journal_entries where transaction_id = v_req.transaction_id;

  perform set_config('app.allow_reopen', 'on', true);

  update transactions
  set    status = 'reopened'
  where  id     = v_req.transaction_id;

  perform set_config('app.allow_reopen', 'off', true);

  update reopen_requests
  set    status      = 'approved',
         reviewed_by = v_caller,
         reviewed_at = now()
  where  id          = p_reopen_request_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, new_value)
  values (
    v_caller, v_caller_role, 'TRANSACTION_REOPENED', 'transactions', v_req.transaction_id,
    jsonb_build_object('reopen_request_id', p_reopen_request_id, 'requested_by', v_req.created_by)
  );
end;
$$;

create or replace function public.deny_reopen(
  p_reopen_request_id uuid,
  p_reason            text default null
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_req       reopen_requests%rowtype;
  v_caller    uuid     := auth.uid();
  v_role      text     := public.current_finance_role();
begin
  if v_role <> 'ceo' then
    raise exception 'Only the CEO may deny reopen requests';
  end if;

  select * into v_req from reopen_requests where id = p_reopen_request_id for update;
  if not found then raise exception 'Reopen request not found'; end if;
  if v_req.status <> 'pending' then
    raise exception 'Reopen request is already %', v_req.status;
  end if;

  update reopen_requests
  set    status      = 'denied',
         reviewed_by = v_caller,
         reviewed_at = now()
  where  id          = p_reopen_request_id;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, new_value)
  values (
    v_caller, v_role, 'REOPEN_DENIED', 'reopen_requests', p_reopen_request_id,
    jsonb_build_object('deny_reason', p_reason)
  );
end;
$$;

create or replace function public.app_log_event(
  p_action       text,
  p_entity_table text  default null,
  p_entity_id    uuid  default null,
  p_metadata     jsonb default null
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if p_action = any(array[
    'APPROVE_AND_POST',
    'REJECT',
    'SUBMIT',
    'REOPEN_REQUESTED',
    'TRANSACTION_REOPENED',
    'REOPEN_DENIED',
    'REOPEN_APPROVED_VOID_JOURNAL',
    'UNAUTHORIZED_CEO_PRIVATE_APPROVE_ATTEMPT'
  ]) then
    raise exception 'Action "%" is reserved for system RPCs and cannot be written via app_log_event', p_action;
  end if;

  if not public.is_active_finance_user() then
    raise exception 'Inactive or unauthenticated user';
  end if;

  insert into audit_log (actor_user_id, actor_role, action, entity_table, entity_id, metadata)
  values (auth.uid(), public.current_finance_role(), p_action, p_entity_table, p_entity_id, p_metadata);
end;
$$;

create or replace function public.get_transaction_history(p_transaction_id uuid)
returns table (
  occurred_at       timestamptz,
  action            text,
  action_label_id   text,
  action_label_en   text,
  actor_name        text,
  actor_role        text,
  reason            text,
  details           jsonb
)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_tx          transactions%rowtype;
  v_caller      uuid     := auth.uid();
  v_caller_role text     := public.current_finance_role();
begin
  select * into v_tx from transactions where id = p_transaction_id;
  if not found then raise exception 'Transaction not found'; end if;

  if not (
    v_tx.created_by = v_caller
    or (v_caller_role in ('admin_senior', 'ceo') and public.is_active_finance_user()
        and v_tx.tenant_id = public.current_tenant_id())
  ) then
    raise exception 'Access denied to transaction history';
  end if;

  if v_tx.visibility = 'CEO_PRIVATE' and v_caller_role <> 'ceo' then
    raise exception 'Access denied to CEO_PRIVATE transaction history';
  end if;

  return query
  select
    al.occurred_at,
    al.action,
    case al.action
      when 'SUBMIT'               then 'Dikirim untuk Persetujuan'
      when 'APPROVE_AND_POST'     then 'Disetujui'
      when 'REJECT'               then 'Ditolak'
      when 'REOPEN_REQUESTED'     then 'Diminta Buka Kembali'
      when 'TRANSACTION_REOPENED' then 'Dibuka Kembali (CEO)'
      when 'REOPEN_DENIED'        then 'Permintaan Buka Ditolak'
      else al.action
    end as action_label_id,
    case al.action
      when 'SUBMIT'               then 'Submitted for Approval'
      when 'APPROVE_AND_POST'     then 'Approved'
      when 'REJECT'               then 'Rejected'
      when 'REOPEN_REQUESTED'     then 'Reopen Requested'
      when 'TRANSACTION_REOPENED' then 'Reopened by CEO'
      when 'REOPEN_DENIED'        then 'Reopen Request Denied'
      else al.action
    end as action_label_en,
    coalesce(
      tu.display_name,
      au.email::text,
      'Unknown'
    ) as actor_name,
    al.actor_role,
    al.reason,
    coalesce(al.new_value, al.metadata, '{}'::jsonb) as details
  from   audit_log al
  left join tenant_users tu on tu.auth_user_id = al.actor_user_id
  left join auth.users au on au.id = al.actor_user_id
  where  al.entity_table = 'transactions'
    and  al.entity_id    = p_transaction_id
    and  al.action in (
      'SUBMIT', 'APPROVE_AND_POST', 'REJECT',
      'REOPEN_REQUESTED', 'TRANSACTION_REOPENED', 'REOPEN_DENIED'
    )
  order by al.occurred_at asc;
end;
$$;

create or replace function public.quick_add_transaction_type(
  p_name_id text,
  p_name_en text
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_code     text;
  v_id       uuid;
  v_role     text := public.current_finance_role();
begin
  if v_role not in ('admin_senior', 'ceo') then
    raise exception 'Only admin_senior or ceo can add transaction types';
  end if;
  if p_name_id is null or length(trim(p_name_id)) < 2 then
    raise exception 'Name must be at least 2 characters';
  end if;

  v_code := upper(regexp_replace(trim(p_name_id), '[^A-Za-z0-9]', '_', 'g'))
            || '_' || upper(to_hex(extract(epoch from now())::bigint));
  v_code := substring(v_code, 1, 40);

  insert into transaction_types (code, name_id, name_en)
  values (v_code, trim(p_name_id), coalesce(nullif(trim(p_name_en), ''), trim(p_name_id)))
  returning id into v_id;

  insert into journal_mapping_rules
    (rule_code, transaction_type_code, payment_status, debit_source,
     credit_source, credit_account_code, cash_direction, pl_impact, description)
  values
    (v_code || '_PAID', v_code, 'paid',
     'SUBCATEGORY_ACCOUNT', 'PAYMENT_ACCOUNT', null,
     'outflow', 'expense', 'Auto: ' || trim(p_name_id) || ' (paid)'),
    (v_code || '_UNPAID', v_code, 'unpaid',
     'SUBCATEGORY_ACCOUNT', 'FIXED_ACCOUNT', 'AP',
     'none', 'expense', 'Auto: ' || trim(p_name_id) || ' (unpaid)');

  return v_id;
end;
$$;

-- -----------------------------------------------------------------------
-- 10. TRIGGER FUNCTIONS
-- -----------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.prevent_approved_transaction_mutation()
returns trigger
language plpgsql
as $$
begin
  if old.status = 'approved'
     and coalesce(current_setting('app.allow_reopen', true), '') <> 'on' then
    raise exception 'Approved transactions are immutable. Use the controlled reopen process.';
  end if;
  return new;
end;
$$;

create or replace function public.prevent_audit_log_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'audit_log is append-only: % is not permitted', tg_op;
end;
$$;

-- -----------------------------------------------------------------------
-- 11. TRIGGERS
-- -----------------------------------------------------------------------

create trigger trg_transactions_updated_at
  before update on transactions
  for each row execute function public.set_updated_at();

create trigger trg_prevent_approved_mutation
  before update on transactions
  for each row execute function public.prevent_approved_transaction_mutation();

create trigger trg_audit_log_no_update
  before update on audit_log
  for each row execute function public.prevent_audit_log_mutation();

create trigger trg_audit_log_no_delete
  before delete on audit_log
  for each row execute function public.prevent_audit_log_mutation();

create trigger trg_import_batches_updated_at
  before update on import_batches
  for each row execute function public.set_updated_at();

create trigger trg_raw_transaction_imports_updated_at
  before update on raw_transaction_imports
  for each row execute function public.set_updated_at();

-- -----------------------------------------------------------------------
-- 12. ROW LEVEL SECURITY — Enable on all tables
-- -----------------------------------------------------------------------

alter table user_app_roles enable row level security;
alter table journal_accounts enable row level security;
alter table payment_accounts enable row level security;
alter table counterparties enable row level security;
alter table transaction_types enable row level security;
alter table financial_categories enable row level security;
alter table subcategories enable row level security;
alter table cost_centres enable row level security;
alter table products enable row level security;
alter table projects enable row level security;
alter table campaigns enable row level security;
alter table journal_mapping_rules enable row level security;
alter table transactions enable row level security;
alter table journal_entries enable row level security;
alter table journal_entry_lines enable row level security;
alter table audit_log enable row level security;
alter table reopen_requests enable row level security;
alter table transaction_attachments enable row level security;
alter table import_batches enable row level security;
alter table raw_transaction_imports enable row level security;

-- -----------------------------------------------------------------------
-- 13. RLS POLICIES
-- -----------------------------------------------------------------------

-- ---- user_app_roles (own row read; platform admin handles the rest) ----

create policy user_app_roles_own_select on user_app_roles
  for select to authenticated
  using (user_id = auth.uid());

-- ---- global reference data (readable by any active finance user) ----

create policy journal_accounts_select on journal_accounts
  for select to authenticated using (public.is_active_finance_user());
create policy journal_accounts_write on journal_accounts
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy journal_accounts_update on journal_accounts
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy transaction_types_select on transaction_types
  for select to authenticated using (public.is_active_finance_user());
create policy transaction_types_write on transaction_types
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy transaction_types_update on transaction_types
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy financial_categories_select on financial_categories
  for select to authenticated using (public.is_active_finance_user());
create policy financial_categories_write on financial_categories
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy financial_categories_update on financial_categories
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy subcategories_select on subcategories
  for select to authenticated using (public.is_active_finance_user());
create policy subcategories_write on subcategories
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy subcategories_update on subcategories
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy cost_centres_select on cost_centres
  for select to authenticated using (public.is_active_finance_user());
create policy cost_centres_write on cost_centres
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy cost_centres_update on cost_centres
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy products_select on products
  for select to authenticated using (public.is_active_finance_user());
create policy products_write on products
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy products_update on products
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy projects_select on projects
  for select to authenticated using (public.is_active_finance_user());
create policy projects_write on projects
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy projects_update on projects
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy campaigns_select on campaigns
  for select to authenticated using (public.is_active_finance_user());
create policy campaigns_write on campaigns
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy campaigns_update on campaigns
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

create policy journal_mapping_rules_select on journal_mapping_rules
  for select to authenticated using (public.is_active_finance_user());
create policy journal_mapping_rules_write on journal_mapping_rules
  for insert to authenticated
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));
create policy journal_mapping_rules_update on journal_mapping_rules
  for update to authenticated
  using  (public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.current_finance_role() in ('admin_senior', 'ceo'));

-- ---- tenant-scoped master data ----

create policy payment_accounts_select on payment_accounts
  for select to authenticated
  using (public.is_active_finance_user() and tenant_id = public.current_tenant_id());

create policy payment_accounts_write on payment_accounts
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and tenant_id = public.current_tenant_id()
    and public.current_finance_role() in ('admin_senior', 'ceo')
  );

create policy payment_accounts_update on payment_accounts
  for update to authenticated
  using  (public.is_active_finance_user() and tenant_id = public.current_tenant_id()
          and public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.is_active_finance_user() and tenant_id = public.current_tenant_id()
              and public.current_finance_role() in ('admin_senior', 'ceo'));

create policy counterparties_select on counterparties
  for select to authenticated
  using (public.is_active_finance_user() and tenant_id = public.current_tenant_id());

create policy counterparties_write on counterparties
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and tenant_id = public.current_tenant_id()
    and public.current_finance_role() in ('admin_senior', 'ceo')
  );

create policy counterparties_update on counterparties
  for update to authenticated
  using  (public.is_active_finance_user() and tenant_id = public.current_tenant_id()
          and public.current_finance_role() in ('admin_senior', 'ceo'))
  with check (public.is_active_finance_user() and tenant_id = public.current_tenant_id()
              and public.current_finance_role() in ('admin_senior', 'ceo'));

-- ---- transactions ----

create policy transactions_select on transactions
  for select to authenticated
  using (
    public.is_active_finance_user()
    and tenant_id = public.current_tenant_id()
    and public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
    and (
      visibility = 'PUBLIC'
      or (visibility = 'MANAGEMENT' and public.current_finance_role() in ('admin_senior', 'ceo'))
      or (visibility = 'CEO_PRIVATE' and public.is_finance_ceo())
    )
  );

create policy transactions_insert on transactions
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and created_by = auth.uid()
    and status = 'draft'
    and tenant_id = public.current_tenant_id()
    and public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
    and (visibility <> 'CEO_PRIVATE' or public.is_finance_ceo())
  );

create policy transactions_update_own_draft on transactions
  for update to authenticated
  using (
    public.is_active_finance_user()
    and created_by = auth.uid()
    and status in ('draft', 'reopened')
    and tenant_id = public.current_tenant_id()
  )
  with check (
    created_by = auth.uid()
    and tenant_id = public.current_tenant_id()
    and status in ('draft', 'submitted', 'cancelled', 'reopened')
    and (visibility <> 'CEO_PRIVATE' or public.is_finance_ceo())
  );

-- ---- journal entries (tenant-scoped via transactions join) ----

create policy journal_entries_select on journal_entries
  for select to authenticated
  using (
    exists (
      select 1 from transactions t
      where  t.id             = journal_entries.transaction_id
        and  public.is_active_finance_user()
        and  t.tenant_id      = public.current_tenant_id()
        and  public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
        and  (
          t.visibility = 'PUBLIC'
          or (t.visibility = 'MANAGEMENT' and public.current_finance_role() in ('admin_senior', 'ceo'))
          or (t.visibility = 'CEO_PRIVATE' and public.is_finance_ceo())
        )
    )
  );

create policy journal_entry_lines_select on journal_entry_lines
  for select to authenticated
  using (
    exists (
      select 1
      from   journal_entries je
      join   transactions    t  on t.id = je.transaction_id
      where  je.id            = journal_entry_lines.journal_entry_id
        and  public.is_active_finance_user()
        and  t.tenant_id      = public.current_tenant_id()
        and  public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
        and  (
          t.visibility = 'PUBLIC'
          or (t.visibility = 'MANAGEMENT' and public.current_finance_role() in ('admin_senior', 'ceo'))
          or (t.visibility = 'CEO_PRIVATE' and public.is_finance_ceo())
        )
    )
  );

-- ---- reopen requests (creator + ceo + admin_senior) ----

create policy reopen_requests_select on reopen_requests
  for select to authenticated
  using (
    public.is_active_finance_user()
    and (
      created_by = auth.uid()
      or public.current_finance_role() in ('ceo', 'admin_senior')
    )
  );

create policy reopen_requests_insert on reopen_requests
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and created_by = auth.uid()
    and public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
  );

-- ---- attachments (mirror transactions visibility + tenant scope) ----

create policy attachments_select on transaction_attachments
  for select to authenticated
  using (
    exists (
      select 1
      from public.transactions t
      where t.id = transaction_id
        and public.is_active_finance_user()
        and t.tenant_id = public.current_tenant_id()
        and public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
        and (
          t.visibility = 'PUBLIC'
          or (t.visibility = 'MANAGEMENT'  and public.current_finance_role() in ('admin_senior', 'ceo'))
          or (t.visibility = 'CEO_PRIVATE' and public.is_finance_ceo())
        )
    )
  );

create policy attachments_insert on transaction_attachments
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and uploaded_by = auth.uid()
  );

-- ---- audit_log (ceo only within tenant) ----

create policy audit_log_select on audit_log
  for select to authenticated
  using (public.is_active_finance_user() and public.is_finance_ceo());

-- ---- import_batches and raw_transaction_imports (ceo only, internal tool) ----

create policy import_batches_select on import_batches
  for select to authenticated
  using (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  );

create policy import_batches_insert on import_batches
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
    and created_by = auth.uid()
  );

create policy import_batches_update on import_batches
  for update to authenticated
  using (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  )
  with check (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  );

create policy raw_transaction_imports_select on raw_transaction_imports
  for select to authenticated
  using (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  );

create policy raw_transaction_imports_insert on raw_transaction_imports
  for insert to authenticated
  with check (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  );

create policy raw_transaction_imports_update on raw_transaction_imports
  for update to authenticated
  using (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  )
  with check (
    public.is_active_finance_user()
    and public.current_finance_role() = 'ceo'
  );

-- -----------------------------------------------------------------------
-- 14. STORAGE BUCKET AND POLICIES
-- -----------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'receipts',
  'receipts',
  false,
  10485760,
  array[
    'image/jpeg',
    'image/jpg',
    'image/png',
    'application/pdf'
  ]
)
on conflict (id) do nothing;

create policy "receipts_upload" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'receipts'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy "receipts_read" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'receipts'
    and public.is_active_finance_user()
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or
      exists (
        select 1
        from public.transaction_attachments ta
        join public.transactions t on t.id = ta.transaction_id
        where ta.storage_path = name
          and t.tenant_id = public.current_tenant_id()
          and public.current_finance_role() in ('admin', 'admin_senior', 'ceo')
          and (
            t.visibility = 'PUBLIC'
            or (t.visibility = 'MANAGEMENT'  and public.current_finance_role() in ('admin_senior', 'ceo'))
            or (t.visibility = 'CEO_PRIVATE' and public.is_finance_ceo())
          )
      )
    )
  );

-- -----------------------------------------------------------------------
-- 15. GRANTS
-- -----------------------------------------------------------------------

grant select, insert, update on
  journal_accounts,
  payment_accounts,
  counterparties,
  transaction_types,
  financial_categories,
  subcategories,
  cost_centres,
  products,
  projects,
  campaigns,
  journal_mapping_rules,
  transactions,
  reopen_requests,
  transaction_attachments,
  import_batches,
  raw_transaction_imports
to authenticated;

grant select on
  journal_entries,
  journal_entry_lines,
  audit_log
to authenticated;

grant select on tenants                  to authenticated;
grant select on modules                  to authenticated;
grant select on tenant_modules           to authenticated;
grant select on tenant_users             to authenticated;
grant select on tenant_user_module_roles to authenticated;

revoke execute on function public.resolve_mapping_account(mapping_source, text, transactions) from public;
revoke execute on function public.approve_and_post(uuid)      from public;
revoke execute on function public.reject_transaction(uuid, text) from public;
revoke execute on function public.submit_transaction(uuid) from public;
revoke execute on function public.request_reopen(uuid, text)  from public;
revoke execute on function public.approve_reopen(uuid)         from public;
revoke execute on function public.deny_reopen(uuid, text)      from public;
revoke execute on function public.app_log_event(text, text, uuid, jsonb) from public;
revoke execute on function public.get_transaction_history(uuid) from public;
revoke execute on function public.quick_add_transaction_type(text, text) from public;

grant execute on function public.approve_and_post(uuid)         to authenticated;
grant execute on function public.reject_transaction(uuid, text)  to authenticated;
grant execute on function public.submit_transaction(uuid)        to authenticated;
grant execute on function public.request_reopen(uuid, text)      to authenticated;
grant execute on function public.approve_reopen(uuid)            to authenticated;
grant execute on function public.deny_reopen(uuid, text)         to authenticated;
grant execute on function public.app_log_event(text, text, uuid, jsonb) to authenticated;
grant execute on function public.get_transaction_history(uuid)   to authenticated;
grant execute on function public.quick_add_transaction_type(text, text) to authenticated;

grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant all on all functions in schema public to service_role;

alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant all on functions to service_role;

-- -----------------------------------------------------------------------
-- 16. INDEXES
-- -----------------------------------------------------------------------

create index idx_payment_accounts_tenant on payment_accounts (tenant_id);
create index idx_counterparties_tenant on counterparties (tenant_id);
create index idx_subcategories_category on subcategories (financial_category_id);
create index idx_transactions_tenant on transactions (tenant_id);
create index idx_transactions_status on transactions (status);
create index idx_transactions_visibility on transactions (visibility);
create index idx_transactions_created_by on transactions (created_by);
create index idx_transactions_queue on transactions (tenant_id, status)
  where status in ('draft', 'submitted');
create index idx_journal_entries_transaction on journal_entries (transaction_id);
create index idx_journal_entry_lines_entry on journal_entry_lines (journal_entry_id);
create index idx_ta_storage_path on transaction_attachments (storage_path);
create index idx_ta_transaction_id on transaction_attachments (transaction_id);
create index idx_reopen_requests_txn on reopen_requests (transaction_id);
create index idx_mapping_rules_lookup on journal_mapping_rules (transaction_type_code, payment_status)
  where is_active = true;
create index idx_audit_log_occurred_at on audit_log (occurred_at);
create index idx_audit_log_entity on audit_log (entity_table, entity_id);

commit;

