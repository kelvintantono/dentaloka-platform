import { useState, useEffect, useCallback } from 'react'
import type { PlatformProfile } from '../lib/session'
import {
  listTenants, listModules, createTenant, updateTenant, setTenantModules,
  listTenantUsers, provisionTenantUserWithAuth, updateTenantUser,
  FINANCE_ROLES, FINANCE_ROLE_LABELS,
  type Tenant, type TenantUser, type Module,
} from '../lib/tenantAdmin'
import AppHeader from '../components/AppHeader'
import Button from '../components/ui/Button'

interface Props { profile: PlatformProfile; onSignOut: () => void }

function formatDate(d: string) {
  return new Date(d).toLocaleDateString('id-ID', { day: '2-digit', month: 'short', year: 'numeric' })
}

const MODULE_ROLE_OPTIONS: Record<string, string[]> = {
  finance:    [...FINANCE_ROLES],
  operations: ['member', 'admin'],
  screening:  ['member', 'admin'],
}
const MODULE_ROLE_LABELS: Record<string, Record<string, string>> = {
  finance:    FINANCE_ROLE_LABELS,
  operations: { member: 'Member', admin: 'Admin' },
  screening:  { member: 'Member', admin: 'Admin' },
}

// ---------------------------------------------------------------------------
// New / Edit Tenant panel
// ---------------------------------------------------------------------------

function TenantPanel({
  tenant, modules, onSave, onClose,
}: {
  tenant?: Tenant; modules: Module[]; onSave: () => void; onClose: () => void
}) {
  const [slug,        setSlug]        = useState(tenant?.slug ?? '')
  const [name,        setName]        = useState(tenant?.name ?? '')
  const [domain,      setDomain]      = useState(tenant?.domain ?? '')
  const [isActive,    setIsActive]    = useState(tenant?.isActive ?? true)
  const [enabledMods, setEnabledMods] = useState<Set<string>>(new Set(tenant?.modules ?? []))
  const [saving, setSaving] = useState(false)
  const [error,  setError]  = useState<string | null>(null)

  function toggleModule(code: string) {
    setEnabledMods(prev => { const n = new Set(prev); n.has(code) ? n.delete(code) : n.add(code); return n })
  }

  async function handleSave() {
    if (!slug.trim() || !name.trim()) { setError('Slug dan nama wajib diisi.'); return }
    setSaving(true); setError(null)
    try {
      if (tenant) {
        await updateTenant(tenant.id, name, domain, isActive)
        await setTenantModules(tenant.id, Array.from(enabledMods))
      } else {
        const id = await createTenant(slug, name, domain)
        await setTenantModules(id, Array.from(enabledMods))
      }
      onSave()
    } catch (e) { setError(e instanceof Error ? e.message : 'Terjadi kesalahan.'); setSaving(false) }
  }

  return (
    <div className="fixed inset-0 z-40 flex" role="dialog" aria-modal="true">
      <div className="flex-1 bg-black/30" onClick={onClose} />
      <div className="w-full max-w-md bg-white shadow-xl flex flex-col overflow-y-auto">
        <div className="flex items-center justify-between border-b border-slate-100 px-6 py-4">
          <h2 className="text-sm font-semibold text-slate-900">{tenant ? 'Edit Tenant' : 'Tambah Tenant'}</h2>
          <button onClick={onClose} className="text-slate-400 hover:text-slate-600 text-xl">&times;</button>
        </div>
        <div className="flex-1 px-6 py-5 space-y-4">
          {error && <p className="rounded-lg bg-red-50 border border-red-200 px-4 py-2.5 text-sm text-red-700">{error}</p>}

          {!tenant && (
            <div>
              <label className="block text-sm font-medium text-slate-700 mb-1">Slug <span className="text-red-500">*</span></label>
              <input value={slug} onChange={e => setSlug(e.target.value.toLowerCase().replace(/[^a-z0-9-]/g, ''))}
                placeholder="zirmon, 8lab, airlab…"
                className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
              <p className="mt-1 text-xs text-slate-400">Huruf kecil, angka, dan tanda hubung saja.</p>
            </div>
          )}

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nama <span className="text-red-500">*</span></label>
            <input value={name} onChange={e => setName(e.target.value)} placeholder="Nama cabang"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Domain</label>
            <input value={domain} onChange={e => setDomain(e.target.value)} placeholder="8lab.dentaloka.com"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
          </div>

          {tenant && (
            <label className="flex items-center gap-2 text-sm text-slate-700 cursor-pointer">
              <input type="checkbox" checked={isActive} onChange={e => setIsActive(e.target.checked)} className="rounded" />
              Tenant aktif
            </label>
          )}

          <div>
            <p className="text-sm font-medium text-slate-700 mb-2">Modul yang diaktifkan</p>
            <div className="space-y-2">
              {modules.map(m => (
                <label key={m.code} className="flex items-center gap-2 text-sm text-slate-700 cursor-pointer">
                  <input type="checkbox" checked={enabledMods.has(m.code)} onChange={() => toggleModule(m.code)} className="rounded" />
                  <span>{m.name}</span>
                  <span className="text-xs text-slate-400">({m.code})</span>
                </label>
              ))}
            </div>
          </div>
        </div>
        <div className="border-t border-slate-100 px-6 py-4 flex gap-3">
          <Button onClick={handleSave} loading={saving} className="flex-1">
            {tenant ? 'Simpan Perubahan' : 'Buat Tenant'}
          </Button>
          <Button variant="secondary" onClick={onClose} disabled={saving}>Batal</Button>
        </div>
      </div>
    </div>
  )
}

// ---------------------------------------------------------------------------
// Tenant user panel
// ---------------------------------------------------------------------------

function UserPanel({
  tenantId, user, enabledModules, onSave, onClose,
}: {
  tenantId: string; user?: TenantUser; enabledModules: string[];
  onSave: () => void; onClose: () => void
}) {
  const [email,       setEmail]       = useState('')
  const [password,    setPassword]    = useState('')
  const [username,    setUsername]    = useState(user?.username ?? '')
  const [displayName, setDisplayName] = useState(user?.displayName ?? '')
  const [tenantRole,  setTenantRole]  = useState<'admin'|'member'>(user?.tenantRole as any ?? 'member')
  const [isActive,    setIsActive]    = useState(user?.isActive ?? true)
  const [moduleRoles, setModuleRoles] = useState<Record<string, { enabled: boolean; role: string }>>(() => {
    const s: Record<string, { enabled: boolean; role: string }> = {}
    for (const mod of enabledModules) {
      const existing = user?.moduleRoles.find(r => r.moduleCode === mod)
      s[mod] = { enabled: !!existing, role: existing?.role ?? (MODULE_ROLE_OPTIONS[mod]?.[0] ?? 'admin') }
    }
    return s
  })
  const [saving, setSaving] = useState(false)
  const [error,  setError]  = useState<string | null>(null)

  async function handleSave() {
    if (!user && (!email.trim() || !username.trim())) {
      setError('Email dan username wajib diisi.'); return
    }
    if (!user && password.length < 6) {
      setError('Password minimal 6 karakter.'); return
    }
    setSaving(true); setError(null)
    try {
      const roles = Object.entries(moduleRoles)
        .filter(([, s]) => s.enabled)
        .map(([mod, s]) => ({ moduleCode: mod, role: s.role }))

      if (user) {
        await updateTenantUser(user.id, displayName, tenantRole, isActive, roles)
      } else {
        await provisionTenantUserWithAuth(tenantId, email.trim(), password.trim(), username.trim(), displayName, tenantRole, roles)
      }
      onSave()
    } catch (e) { setError(e instanceof Error ? e.message : 'Terjadi kesalahan.'); setSaving(false) }
  }

  return (
    <div className="fixed inset-0 z-50 flex" role="dialog" aria-modal="true">
      <div className="flex-1 bg-black/30" onClick={onClose} />
      <div className="w-full max-w-md bg-white shadow-xl flex flex-col overflow-y-auto">
        <div className="flex items-center justify-between border-b border-slate-100 px-6 py-4">
          <h2 className="text-sm font-semibold text-slate-900">{user ? 'Edit User' : 'Tambah User'}</h2>
          <button onClick={onClose} className="text-slate-400 hover:text-slate-600 text-xl">&times;</button>
        </div>
        <div className="flex-1 px-6 py-5 space-y-4">
          {error && <p className="rounded-lg bg-red-50 border border-red-200 px-4 py-2.5 text-sm text-red-700">{error}</p>}

          {!user && (
            <>
              <div>
                <label className="block text-sm font-medium text-slate-700 mb-1">Email <span className="text-red-500">*</span></label>
                <input type="email" value={email} onChange={e => setEmail(e.target.value)}
                  placeholder="nama@email.com"
                  className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
              </div>
              <div>
                <label className="block text-sm font-medium text-slate-700 mb-1">Password <span className="text-red-500">*</span></label>
                <input type="password" value={password} onChange={e => setPassword(e.target.value)}
                  placeholder="Min. 8 karakter"
                  className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
              </div>
              <div>
                <label className="block text-sm font-medium text-slate-700 mb-1">Username <span className="text-red-500">*</span></label>
                <input value={username} onChange={e => setUsername(e.target.value.toLowerCase())}
                  placeholder="maureen"
                  className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
                <p className="mt-1 text-xs text-slate-400">Untuk identifikasi internal dalam tenant.</p>
              </div>
            </>
          )}

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nama Tampilan</label>
            <input value={displayName} onChange={e => setDisplayName(e.target.value)} placeholder="Nama lengkap"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500" />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Peran dalam Tenant</label>
            <select value={tenantRole} onChange={e => setTenantRole(e.target.value as any)}
              className="w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500">
              <option value="admin">Admin (kelola user)</option>
              <option value="member">Member</option>
            </select>
          </div>

          {user && (
            <label className="flex items-center gap-2 text-sm text-slate-700 cursor-pointer">
              <input type="checkbox" checked={isActive} onChange={e => setIsActive(e.target.checked)} className="rounded" />
              User aktif
            </label>
          )}

          <div>
            <p className="text-sm font-medium text-slate-700 mb-2">Akses Modul</p>
            <div className="space-y-3">
              {enabledModules.map(mod => {
                const s = moduleRoles[mod] ?? { enabled: false, role: MODULE_ROLE_OPTIONS[mod]?.[0] ?? 'admin' }
                const roles = MODULE_ROLE_OPTIONS[mod] ?? ['admin']
                const labels = MODULE_ROLE_LABELS[mod] ?? {}
                return (
                  <div key={mod} className="rounded-lg border border-slate-200 p-3 space-y-2">
                    <label className="flex items-center gap-2 cursor-pointer">
                      <input type="checkbox" checked={s.enabled}
                        onChange={e => setModuleRoles(prev => ({ ...prev, [mod]: { ...s, enabled: e.target.checked } }))}
                        className="rounded" />
                      <span className="text-sm font-medium text-slate-700 capitalize">{mod}</span>
                    </label>
                    {s.enabled && (
                      <select value={s.role}
                        onChange={e => setModuleRoles(prev => ({ ...prev, [mod]: { ...s, role: e.target.value } }))}
                        className="w-full rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500">
                        {roles.map(r => <option key={r} value={r}>{labels[r] ?? r}</option>)}
                      </select>
                    )}
                  </div>
                )
              })}
              {enabledModules.length === 0 && (
                <p className="text-xs text-slate-400">Tenant ini belum memiliki modul aktif.</p>
              )}
            </div>
          </div>
        </div>
        <div className="border-t border-slate-100 px-6 py-4 flex gap-3">
          <Button onClick={handleSave} loading={saving} className="flex-1">
            {user ? 'Simpan' : 'Tambah User'}
          </Button>
          <Button variant="secondary" onClick={onClose} disabled={saving}>Batal</Button>
        </div>
      </div>
    </div>
  )
}

// ---------------------------------------------------------------------------
// Main page
// ---------------------------------------------------------------------------

export default function TenantManagement({ profile, onSignOut }: Props) {
  const [tenants,       setTenants]       = useState<Tenant[]>([])
  const [modules,       setModules]       = useState<Module[]>([])
  const [loading,       setLoading]       = useState(true)
  const [error,         setError]         = useState<string | null>(null)
  const [selectedTenant, setSelectedTenant] = useState<Tenant | null>(null)
  const [tenantUsers,   setTenantUsers]   = useState<TenantUser[]>([])
  const [usersLoading,  setUsersLoading]  = useState(false)
  const [editTenant,    setEditTenant]    = useState<Tenant | undefined>(undefined)
  const [showNewTenant, setShowNewTenant] = useState(false)
  const [editUser,      setEditUser]      = useState<TenantUser | undefined>(undefined)
  const [showNewUser,   setShowNewUser]   = useState(false)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try {
      const [ts, ms] = await Promise.all([listTenants(), listModules()])
      setTenants(ts)
      setModules(ms)
    } catch (e) { setError(e instanceof Error ? e.message : 'Terjadi kesalahan.') }
    finally { setLoading(false) }
  }, [])

  useEffect(() => { void load() }, [load])

  async function selectTenant(t: Tenant) {
    setSelectedTenant(t)
    setUsersLoading(true)
    try {
      setTenantUsers(await listTenantUsers(t.id))
    } catch { setTenantUsers([]) }
    finally { setUsersLoading(false) }
  }

  async function reloadUsers() {
    if (!selectedTenant) return
    setUsersLoading(true)
    try { setTenantUsers(await listTenantUsers(selectedTenant.id)) }
    finally { setUsersLoading(false) }
  }

  return (
    <div className="min-h-screen bg-slate-50">
      <AppHeader profile={profile} onSignOut={onSignOut} />

      <main className="mx-auto max-w-6xl px-6 py-6">
        {error && <p className="mb-4 rounded-lg border border-red-200 bg-red-50 px-4 py-2.5 text-sm text-red-700">{error}</p>}

        <div className="grid grid-cols-1 lg:grid-cols-5 gap-6">
          {/* Tenant list — left panel */}
          <div className="lg:col-span-2 space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="text-base font-semibold text-slate-900">Tenants</h2>
              <Button size="sm" onClick={() => setShowNewTenant(true)}>+ Tambah</Button>
            </div>

            {loading ? (
              <p className="py-8 text-center text-sm text-slate-400">Memuat…</p>
            ) : tenants.length === 0 ? (
              <div className="rounded-xl border border-slate-200 bg-white py-10 text-center">
                <p className="text-sm text-slate-400">Belum ada tenant.</p>
              </div>
            ) : (
              <div className="space-y-2">
                {tenants.map(t => (
                  <div
                    key={t.id}
                    onClick={() => void selectTenant(t)}
                    className={`rounded-xl border bg-white p-4 cursor-pointer transition-all ${
                      selectedTenant?.id === t.id
                        ? 'border-indigo-400 ring-1 ring-indigo-300'
                        : 'border-slate-200 hover:border-slate-300'
                    } ${!t.isActive ? 'opacity-50' : ''}`}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div className="min-w-0">
                        <p className="font-semibold text-slate-900 text-sm truncate">{t.name}</p>
                        <p className="text-xs text-slate-400 mt-0.5">{t.domain ?? t.slug + '.dentaloka.com'}</p>
                      </div>
                      <button
                        onClick={e => { e.stopPropagation(); setEditTenant(t) }}
                        className="text-xs text-indigo-600 hover:text-indigo-800 shrink-0"
                      >Edit</button>
                    </div>
                    <div className="mt-2 flex flex-wrap gap-1">
                      {t.modules.length === 0
                        ? <span className="text-xs text-slate-300">Tidak ada modul</span>
                        : t.modules.map(m => (
                          <span key={m} className="inline-flex items-center rounded-full bg-indigo-50 px-2 py-0.5 text-xs font-medium text-indigo-700">
                            {m}
                          </span>
                        ))}
                    </div>
                    {!t.isActive && <p className="mt-1 text-xs text-red-400">Nonaktif</p>}
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Users panel — right */}
          <div className="lg:col-span-3 space-y-3">
            {!selectedTenant ? (
              <div className="rounded-xl border border-dashed border-slate-200 bg-white py-20 text-center">
                <p className="text-sm text-slate-400">Pilih tenant untuk melihat daftar user.</p>
              </div>
            ) : (
              <>
                <div className="flex items-center justify-between">
                  <h2 className="text-base font-semibold text-slate-900">
                    User — <span className="text-indigo-600">{selectedTenant.name}</span>
                  </h2>
                  <Button size="sm" onClick={() => setShowNewUser(true)}>+ Tambah User</Button>
                </div>

                {usersLoading ? (
                  <p className="py-8 text-center text-sm text-slate-400">Memuat…</p>
                ) : tenantUsers.length === 0 ? (
                  <div className="rounded-xl border border-slate-200 bg-white py-12 text-center">
                    <p className="text-sm text-slate-400">Belum ada user di tenant ini.</p>
                  </div>
                ) : (
                  <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
                    <table className="w-full text-sm">
                      <thead>
                        <tr className="border-b border-slate-100 bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-400">
                          <th className="px-4 py-3">Nama</th>
                          <th className="px-4 py-3">Peran</th>
                          <th className="px-4 py-3">Modul</th>
                          <th className="px-4 py-3">Status</th>
                          <th className="px-4 py-3">Aksi</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-slate-50">
                        {tenantUsers.map(u => (
                          <tr key={u.id} className={`hover:bg-indigo-50/30 transition-colors ${!u.isActive ? 'opacity-50' : ''}`}>
                            <td className="px-4 py-3">
                              <p className="font-medium text-slate-800">{u.displayName ?? u.username}</p>
                              <p className="text-xs text-slate-400">{u.username}</p>
                            </td>
                            <td className="px-4 py-3">
                              <span className={`inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium ${
                                u.tenantRole === 'admin' ? 'bg-indigo-100 text-indigo-700' : 'bg-slate-100 text-slate-600'
                              }`}>
                                {u.tenantRole === 'admin' ? 'Admin' : 'Member'}
                              </span>
                            </td>
                            <td className="px-4 py-3">
                              <div className="flex flex-wrap gap-1">
                                {u.moduleRoles.map(mr => (
                                  <span key={mr.moduleCode} className="inline-flex items-center rounded-full bg-blue-50 px-2 py-0.5 text-xs font-medium text-blue-700">
                                    {mr.moduleCode} · {MODULE_ROLE_LABELS[mr.moduleCode]?.[mr.role] ?? mr.role}
                                  </span>
                                ))}
                                {u.moduleRoles.length === 0 && <span className="text-xs text-slate-300">—</span>}
                              </div>
                            </td>
                            <td className="px-4 py-3">
                              <span className={`inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium ${
                                u.isActive ? 'bg-green-100 text-green-700' : 'bg-slate-100 text-slate-500'
                              }`}>
                                {u.isActive ? 'Aktif' : 'Nonaktif'}
                              </span>
                            </td>
                            <td className="px-4 py-3">
                              <button onClick={() => setEditUser(u)}
                                className="text-xs font-semibold text-indigo-600 hover:text-indigo-800">
                                Edit
                              </button>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </>
            )}
          </div>
        </div>
      </main>

      {/* Panels */}
      {(showNewTenant || editTenant) && (
        <TenantPanel
          tenant={editTenant}
          modules={modules}
          onSave={() => { setShowNewTenant(false); setEditTenant(undefined); void load() }}
          onClose={() => { setShowNewTenant(false); setEditTenant(undefined) }}
        />
      )}

      {(showNewUser || editUser) && selectedTenant && (
        <UserPanel
          tenantId={selectedTenant.id}
          user={editUser}
          enabledModules={selectedTenant.modules}
          onSave={() => { setShowNewUser(false); setEditUser(undefined); void reloadUsers() }}
          onClose={() => { setShowNewUser(false); setEditUser(undefined) }}
        />
      )}
    </div>
  )
}
