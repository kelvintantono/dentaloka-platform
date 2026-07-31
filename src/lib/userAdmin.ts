import { supabase } from './supabaseClient'

export const PAGE_SIZE = 25

// Registered Dentaloka apps and their valid roles
export const APPS: Record<string, string[]> = {
  finance:  ['admin', 'admin_senior', 'super_admin', 'ceo'],
  platform: ['admin'],
}

export const ROLE_LABELS: Record<string, Record<string, string>> = {
  finance: {
    admin:        'Admin',
    admin_senior: 'Admin Senior',
    super_admin:  'Super Admin',
    ceo:          'CEO',
  },
  platform: {
    admin: 'Platform Admin',
  },
}

// Roles that always have all_companies = true for that app
export const ALL_COMPANIES_ROLES: Record<string, Set<string>> = {
  finance:  new Set(['admin_senior', 'super_admin', 'ceo']),
  platform: new Set(['admin']),
}

export interface AppAssignment {
  app:          string
  role:         string
  allCompanies: boolean
  isActive:     boolean
}

export interface ManagedUser {
  userId:      string
  displayName: string | null
  createdAt:   string
  apps:        AppAssignment[]
  companies:   { companyId: string; companyName: string; companyCode: string }[]
}

export interface Company {
  id:   string
  name: string
  code: string
}

// ---------------------------------------------------------------------------
// Read
// ---------------------------------------------------------------------------

export async function listAllCompanies(): Promise<Company[]> {
  const { data, error } = await supabase
    .from('companies')
    .select('id, name, code')
    .order('name')
  if (error) throw new Error(error.message)
  return (data ?? []) as Company[]
}

export async function listUsers(offset = 0, pageSize = PAGE_SIZE): Promise<{ users: ManagedUser[]; total: number }> {
  const { data, error } = await supabase
    .from('user_app_roles')
    .select(`
      user_id,
      app,
      role,
      all_companies,
      display_name,
      is_active,
      created_at,
      user_company_scope (
        company_id,
        companies ( name, code )
      )
    `)
    .order('created_at', { ascending: false })

  if (error) throw new Error(error.message)

  // Group rows by user_id
  const map = new Map<string, ManagedUser>()
  for (const row of (data ?? []) as any[]) {
    if (!map.has(row.user_id)) {
      const scope = (row.user_company_scope ?? []) as any[]
      map.set(row.user_id, {
        userId:      row.user_id,
        displayName: row.display_name ?? null,
        createdAt:   row.created_at,
        apps:        [],
        companies:   scope.map((s: any) => ({
          companyId:   s.company_id,
          companyName: s.companies?.name ?? '',
          companyCode: s.companies?.code ?? '',
        })),
      })
    }
    const user = map.get(row.user_id)!
    if (user.displayName == null && row.display_name) user.displayName = row.display_name
    user.apps.push({
      app:          row.app,
      role:         row.role,
      allCompanies: row.all_companies,
      isActive:     row.is_active,
    })
  }

  const all = Array.from(map.values())
  return { users: all.slice(offset, offset + pageSize), total: all.length }
}

// ---------------------------------------------------------------------------
// Write
// ---------------------------------------------------------------------------

export async function upsertUserAppRole(
  userId:      string,
  app:         string,
  role:        string,
  allCompanies: boolean,
  displayName: string | null,
  isActive:    boolean,
): Promise<void> {
  const { error } = await supabase
    .from('user_app_roles')
    .upsert({
      user_id:       userId,
      app,
      role,
      all_companies: allCompanies,
      display_name:  displayName || null,
      is_active:     isActive,
    }, { onConflict: 'user_id,app' })
  if (error) throw new Error(error.message)
}

export async function removeUserAppRole(userId: string, app: string): Promise<void> {
  const { error } = await supabase
    .from('user_app_roles')
    .delete()
    .eq('user_id', userId)
    .eq('app', app)
  if (error) throw new Error(error.message)
}

export async function setCompanyScope(userId: string, companyIds: string[]): Promise<void> {
  const { error: delErr } = await supabase
    .from('user_company_scope')
    .delete()
    .eq('user_id', userId)
  if (delErr) throw new Error(delErr.message)

  if (companyIds.length === 0) return

  const rows = companyIds.map(id => ({ user_id: userId, company_id: id }))
  const { error: insErr } = await supabase.from('user_company_scope').insert(rows)
  if (insErr) throw new Error(insErr.message)
}
