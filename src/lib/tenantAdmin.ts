import { supabase } from './supabaseClient'

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------

export interface Tenant {
  id:        string
  slug:      string
  name:      string
  domain:    string | null
  isActive:  boolean
  createdAt: string
  modules:   string[]  // enabled module codes
}

export interface TenantUser {
  id:          string
  tenantId:    string
  authUserId:  string
  username:    string
  displayName: string | null
  tenantRole:  string
  isActive:    boolean
  createdAt:   string
  moduleRoles: { moduleCode: string; role: string }[]
}

export interface Module {
  code: string
  name: string
}

export const FINANCE_ROLES = ['member', 'admin'] as const
export const FINANCE_ROLE_LABELS: Record<string, string> = {
  member: 'Member',
  admin:  'Admin',
}

// ---------------------------------------------------------------------------
// Modules
// ---------------------------------------------------------------------------

export async function listModules(): Promise<Module[]> {
  const { data, error } = await supabase
    .from('modules')
    .select('code, name')
    .eq('is_active', true)
    .order('code')
  if (error) throw new Error(error.message)
  return (data ?? []) as Module[]
}

// ---------------------------------------------------------------------------
// Tenants
// ---------------------------------------------------------------------------

export async function listTenants(): Promise<Tenant[]> {
  const { data, error } = await supabase
    .from('tenants')
    .select(`
      id, slug, name, domain, is_active, created_at,
      tenant_modules ( module_code )
    `)
    .order('name')
  if (error) throw new Error(error.message)

  return ((data ?? []) as any[]).map(row => ({
    id:        row.id,
    slug:      row.slug,
    name:      row.name,
    domain:    row.domain,
    isActive:  row.is_active,
    createdAt: row.created_at,
    modules:   (row.tenant_modules ?? []).map((m: any) => m.module_code),
  }))
}

export async function createTenant(slug: string, name: string, domain: string): Promise<string> {
  const { data, error } = await supabase
    .from('tenants')
    .insert({ slug: slug.toLowerCase().trim(), name: name.trim(), domain: domain.trim() || null })
    .select('id')
    .single()
  if (error) throw new Error(error.message)
  return data.id
}

export async function updateTenant(id: string, name: string, domain: string, isActive: boolean): Promise<void> {
  const { error } = await supabase
    .from('tenants')
    .update({ name: name.trim(), domain: domain.trim() || null, is_active: isActive })
    .eq('id', id)
  if (error) throw new Error(error.message)
}

export async function setTenantModules(tenantId: string, moduleCodes: string[]): Promise<void> {
  // Remove all existing, then insert selected
  const { error: delErr } = await supabase
    .from('tenant_modules')
    .delete()
    .eq('tenant_id', tenantId)
  if (delErr) throw new Error(delErr.message)

  if (moduleCodes.length === 0) return

  const { data: { user } } = await supabase.auth.getUser()
  const rows = moduleCodes.map(code => ({
    tenant_id:   tenantId,
    module_code: code,
    enabled_by:  user?.id ?? null,
  }))
  const { error: insErr } = await supabase.from('tenant_modules').insert(rows)
  if (insErr) throw new Error(insErr.message)
}

// ---------------------------------------------------------------------------
// Tenant users (managed by platform admin)
// ---------------------------------------------------------------------------

export async function listTenantUsers(tenantId: string): Promise<TenantUser[]> {
  const { data, error } = await supabase
    .from('tenant_users')
    .select(`
      id, tenant_id, auth_user_id, username, display_name,
      tenant_role, is_active, created_at,
      tenant_user_module_roles ( module_code, role )
    `)
    .eq('tenant_id', tenantId)
    .order('created_at', { ascending: false })
  if (error) throw new Error(error.message)

  return ((data ?? []) as any[]).map(row => ({
    id:          row.id,
    tenantId:    row.tenant_id,
    authUserId:  row.auth_user_id,
    username:    row.username,
    displayName: row.display_name,
    tenantRole:  row.tenant_role,
    isActive:    row.is_active,
    createdAt:   row.created_at,
    moduleRoles: (row.tenant_user_module_roles ?? []).map((r: any) => ({
      moduleCode: r.module_code,
      role:       r.role,
    })),
  }))
}

export async function provisionTenantUserWithAuth(
  tenantId:    string,
  email:       string,
  password:    string,
  username:    string,
  displayName: string,
  tenantRole:  'admin' | 'member',
  moduleRoles: { moduleCode: string; role: string }[],
): Promise<void> {
  const { data, error } = await supabase.functions.invoke('provision-tenant-user', {
    body: { tenantId, email, password, username, displayName, tenantRole, moduleRoles },
  })
  if (error) throw new Error(error.message)
  if (data?.error) throw new Error(data.error)
}

export async function provisionTenantUser(
  tenantId:    string,
  authUserId:  string,
  username:    string,
  displayName: string,
  tenantRole:  'admin' | 'member',
  moduleRoles: { moduleCode: string; role: string }[],
): Promise<void> {
  const { data: tu, error: tuErr } = await supabase
    .from('tenant_users')
    .upsert({
      tenant_id:    tenantId,
      auth_user_id: authUserId,
      username:     username.trim().toLowerCase(),
      display_name: displayName.trim() || null,
      tenant_role:  tenantRole,
      is_active:    true,
    }, { onConflict: 'auth_user_id' })
    .select('id')
    .single()
  if (tuErr) throw new Error(tuErr.message)

  if (moduleRoles.length > 0) {
    const { error: delErr } = await supabase
      .from('tenant_user_module_roles')
      .delete()
      .eq('tenant_user_id', tu.id)
    if (delErr) throw new Error(delErr.message)

    const rows = moduleRoles.map(mr => ({
      tenant_user_id: tu.id,
      module_code:    mr.moduleCode,
      role:           mr.role,
    }))
    const { error: insErr } = await supabase.from('tenant_user_module_roles').insert(rows)
    if (insErr) throw new Error(insErr.message)
  }
}

export async function updateTenantUser(
  tenantUserId: string,
  displayName:  string,
  tenantRole:   'admin' | 'member',
  isActive:     boolean,
  moduleRoles:  { moduleCode: string; role: string }[],
): Promise<void> {
  const { error: upErr } = await supabase
    .from('tenant_users')
    .update({ display_name: displayName.trim() || null, tenant_role: tenantRole, is_active: isActive })
    .eq('id', tenantUserId)
  if (upErr) throw new Error(upErr.message)

  const { error: delErr } = await supabase
    .from('tenant_user_module_roles')
    .delete()
    .eq('tenant_user_id', tenantUserId)
  if (delErr) throw new Error(delErr.message)

  if (moduleRoles.length > 0) {
    const rows = moduleRoles.map(mr => ({
      tenant_user_id: tenantUserId,
      module_code:    mr.moduleCode,
      role:           mr.role,
    }))
    const { error: insErr } = await supabase.from('tenant_user_module_roles').insert(rows)
    if (insErr) throw new Error(insErr.message)
  }
}
