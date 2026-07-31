import { useState, useEffect, useCallback } from 'react'
import type { PlatformProfile } from '../lib/session'
import {
  listUsers, listAllCompanies, upsertUserAppRole, removeUserAppRole,
  setCompanyScope, PAGE_SIZE, APPS, ROLE_LABELS, ALL_COMPANIES_ROLES,
  type ManagedUser, type AppAssignment, type Company,
} from '../lib/userAdmin'
import AppHeader from '../components/AppHeader'
import Button from '../components/ui/Button'

interface Props {
  profile:   PlatformProfile
  onSignOut: () => void
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const APP_COLORS: Record<string, string> = {
  finance:  'bg-blue-100 text-blue-700',
  platform: 'bg-indigo-100 text-indigo-700',
}

function roleLabel(app: string, role: string): string {
  return ROLE_LABELS[app]?.[role] ?? role
}

function formatDate(d: string) {
  return new Date(d).toLocaleDateString('id-ID', { day: '2-digit', month: 'short', year: 'numeric' })
}

// ---------------------------------------------------------------------------
// Edit panel
// ---------------------------------------------------------------------------

interface EditPanelProps {
  user:      ManagedUser
  companies: Company[]
  onSave:    () => void
  onClose:   () => void
}

function EditPanel({ user, companies, onSave, onClose }: EditPanelProps) {
  const [displayName, setDisplayName] = useState(user.displayName ?? '')
  // Build per-app state: enabled + role + allCompanies
  const [appState, setAppState] = useState<Record<string, { enabled: boolean; role: string; allCompanies: boolean }>>(() => {
    const s: Record<string, { enabled: boolean; role: string; allCompanies: boolean }> = {}
    for (const app of Object.keys(APPS)) {
      const existing = user.apps.find(a => a.app === app)
      s[app] = {
        enabled:     !!existing,
        role:        existing?.role ?? APPS[app][0],
        allCompanies: existing?.allCompanies ?? ALL_COMPANIES_ROLES[app]?.has(existing?.role ?? '') ?? false,
      }
    }
    return s
  })
  const [selectedCompanyIds, setSelectedCompanyIds] = useState<Set<string>>(
    new Set(user.companies.map(c => c.companyId))
  )
  const [saving, setSaving] = useState(false)
  const [error,  setError]  = useState<string | null>(null)

  function toggleCompany(id: string) {
    setSelectedCompanyIds(prev => {
      const next = new Set(prev)
      next.has(id) ? next.delete(id) : next.add(id)
      return next
    })
  }

  function updateApp(app: string, patch: Partial<{ enabled: boolean; role: string; allCompanies: boolean }>) {
    setAppState(prev => {
      const cur = prev[app]
      const next = { ...cur, ...patch }
      // Auto-set allCompanies for roles that require it
      if (patch.role !== undefined && ALL_COMPANIES_ROLES[app]?.has(patch.role)) {
        next.allCompanies = true
      }
      return { ...prev, [app]: next }
    })
  }

  const anyAllCompanies = Object.entries(appState).some(([, s]) => s.enabled && s.allCompanies)
  const showCompanyPicker = Object.entries(appState).some(([, s]) => s.enabled && !s.allCompanies)

  async function handleSave() {
    setSaving(true)
    setError(null)
    try {
      for (const [app, s] of Object.entries(appState)) {
        if (s.enabled) {
          await upsertUserAppRole(user.userId, app, s.role, s.allCompanies, displayName, true)
        } else {
          // Remove app role if user had it before
          const had = user.apps.find(a => a.app === app)
          if (had) await removeUserAppRole(user.userId, app)
        }
      }
      const companyIds = anyAllCompanies && !showCompanyPicker
        ? []
        : Array.from(selectedCompanyIds)
      await setCompanyScope(user.userId, companyIds)
      onSave()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Terjadi kesalahan.')
      setSaving(false)
    }
  }

  return (
    <div className="fixed inset-0 z-40 flex" role="dialog" aria-modal="true">
      <div className="flex-1 bg-black/30" onClick={onClose} />
      <div className="w-full max-w-md bg-white shadow-xl flex flex-col overflow-y-auto">
        <div className="flex items-center justify-between border-b border-slate-100 px-6 py-4">
          <h2 className="text-sm font-semibold text-slate-900">Edit Pengguna</h2>
          <button onClick={onClose} className="text-slate-400 hover:text-slate-600 text-xl leading-none">&times;</button>
        </div>

        <div className="flex-1 px-6 py-5 space-y-5">
          {error && <p className="rounded-lg bg-red-50 border border-red-200 px-4 py-2.5 text-sm text-red-700">{error}</p>}

          <div>
            <p className="text-xs font-medium text-slate-400 uppercase tracking-wide mb-1">User ID</p>
            <p className="font-mono text-xs text-slate-500 break-all">{user.userId}</p>
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nama Tampilan</label>
            <input
              type="text" value={displayName} onChange={e => setDisplayName(e.target.value)}
              placeholder="Nama pengguna"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500"
            />
          </div>

          {/* Per-app role assignment */}
          <div>
            <p className="block text-sm font-medium text-slate-700 mb-2">Akses Aplikasi</p>
            <div className="space-y-3">
              {Object.entries(APPS).map(([app, roles]) => {
                const s = appState[app]
                return (
                  <div key={app} className="rounded-lg border border-slate-200 p-3 space-y-2">
                    <div className="flex items-center justify-between">
                      <label className="flex items-center gap-2 cursor-pointer">
                        <input
                          type="checkbox" checked={s.enabled}
                          onChange={e => updateApp(app, { enabled: e.target.checked })}
                          className="rounded"
                        />
                        <span className={`inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium ${APP_COLORS[app] ?? 'bg-slate-100 text-slate-600'}`}>
                          {app}
                        </span>
                      </label>
                    </div>
                    {s.enabled && (
                      <select
                        value={s.role}
                        onChange={e => updateApp(app, { role: e.target.value })}
                        className="w-full rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500"
                      >
                        {roles.map(r => (
                          <option key={r} value={r}>{roleLabel(app, r)}</option>
                        ))}
                      </select>
                    )}
                    {s.enabled && ALL_COMPANIES_ROLES[app]?.has(s.role) && (
                      <p className="text-xs text-slate-400">Akses semua perusahaan (otomatis untuk role ini)</p>
                    )}
                    {s.enabled && !ALL_COMPANIES_ROLES[app]?.has(s.role) && (
                      <label className="flex items-center gap-2 text-xs text-slate-500 cursor-pointer">
                        <input
                          type="checkbox" checked={s.allCompanies}
                          onChange={e => updateApp(app, { allCompanies: e.target.checked })}
                          className="rounded"
                        />
                        Semua perusahaan
                      </label>
                    )}
                  </div>
                )
              })}
            </div>
          </div>

          {/* Company scope */}
          {showCompanyPicker && (
            <div>
              <p className="block text-sm font-medium text-slate-700 mb-2">Akses Perusahaan</p>
              <div className="rounded-lg border border-slate-200 divide-y divide-slate-100 max-h-48 overflow-y-auto">
                {companies.map(c => (
                  <label key={c.id} className="flex items-center gap-3 px-3 py-2.5 hover:bg-slate-50 cursor-pointer">
                    <input
                      type="checkbox" checked={selectedCompanyIds.has(c.id)}
                      onChange={() => toggleCompany(c.id)} className="rounded"
                    />
                    <span className="text-sm text-slate-700">{c.name}</span>
                    <span className="ml-auto text-xs text-slate-400">{c.code}</span>
                  </label>
                ))}
              </div>
            </div>
          )}
        </div>

        <div className="border-t border-slate-100 px-6 py-4 flex gap-3">
          <Button onClick={handleSave} loading={saving} className="flex-1">Simpan Perubahan</Button>
          <Button variant="secondary" onClick={onClose} disabled={saving}>Batal</Button>
        </div>
      </div>
    </div>
  )
}

// ---------------------------------------------------------------------------
// Provision panel
// ---------------------------------------------------------------------------

interface ProvisionPanelProps {
  companies: Company[]
  onSave:    () => void
  onClose:   () => void
}

function ProvisionPanel({ companies, onSave, onClose }: ProvisionPanelProps) {
  const [userId,      setUserId]      = useState('')
  const [displayName, setDisplayName] = useState('')
  const [appState, setAppState] = useState<Record<string, { enabled: boolean; role: string; allCompanies: boolean }>>(() => {
    const s: Record<string, { enabled: boolean; role: string; allCompanies: boolean }> = {}
    for (const app of Object.keys(APPS)) {
      s[app] = { enabled: false, role: APPS[app][0], allCompanies: false }
    }
    return s
  })
  const [selectedCompanyIds, setSelectedCompanyIds] = useState<Set<string>>(new Set())
  const [saving, setSaving] = useState(false)
  const [error,  setError]  = useState<string | null>(null)

  function toggleCompany(id: string) {
    setSelectedCompanyIds(prev => {
      const next = new Set(prev)
      next.has(id) ? next.delete(id) : next.add(id)
      return next
    })
  }

  function updateApp(app: string, patch: Partial<{ enabled: boolean; role: string; allCompanies: boolean }>) {
    setAppState(prev => {
      const cur = prev[app]
      const next = { ...cur, ...patch }
      if (patch.role !== undefined && ALL_COMPANIES_ROLES[app]?.has(patch.role)) {
        next.allCompanies = true
      }
      return { ...prev, [app]: next }
    })
  }

  const showCompanyPicker = Object.entries(appState).some(([, s]) => s.enabled && !s.allCompanies)

  async function handleSave() {
    if (!userId.trim()) { setError('User ID wajib diisi.'); return }
    setSaving(true)
    setError(null)
    try {
      for (const [app, s] of Object.entries(appState)) {
        if (s.enabled) {
          await upsertUserAppRole(userId.trim(), app, s.role, s.allCompanies, displayName, true)
        }
      }
      if (showCompanyPicker && selectedCompanyIds.size > 0) {
        await setCompanyScope(userId.trim(), Array.from(selectedCompanyIds))
      }
      onSave()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Terjadi kesalahan.')
      setSaving(false)
    }
  }

  return (
    <div className="fixed inset-0 z-40 flex" role="dialog" aria-modal="true">
      <div className="flex-1 bg-black/30" onClick={onClose} />
      <div className="w-full max-w-md bg-white shadow-xl flex flex-col overflow-y-auto">
        <div className="flex items-center justify-between border-b border-slate-100 px-6 py-4">
          <h2 className="text-sm font-semibold text-slate-900">Tambah Pengguna</h2>
          <button onClick={onClose} className="text-slate-400 hover:text-slate-600 text-xl leading-none">&times;</button>
        </div>

        <div className="flex-1 px-6 py-5 space-y-5">
          {error && <p className="rounded-lg bg-red-50 border border-red-200 px-4 py-2.5 text-sm text-red-700">{error}</p>}

          <div className="rounded-lg bg-blue-50 border border-blue-100 px-4 py-3 text-sm text-blue-700">
            Buat akun di <strong>Supabase Dashboard → Authentication → Users</strong> terlebih dahulu, lalu salin User ID ke sini.
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">User ID <span className="text-red-500">*</span></label>
            <input
              type="text" value={userId} onChange={e => setUserId(e.target.value)}
              placeholder="xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm font-mono focus:outline-none focus:ring-2 focus:ring-indigo-500"
            />
          </div>

          <div>
            <label className="block text-sm font-medium text-slate-700 mb-1">Nama Tampilan</label>
            <input
              type="text" value={displayName} onChange={e => setDisplayName(e.target.value)}
              placeholder="Nama pengguna"
              className="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500"
            />
          </div>

          <div>
            <p className="block text-sm font-medium text-slate-700 mb-2">Akses Aplikasi</p>
            <div className="space-y-3">
              {Object.entries(APPS).map(([app, roles]) => {
                const s = appState[app]
                return (
                  <div key={app} className="rounded-lg border border-slate-200 p-3 space-y-2">
                    <label className="flex items-center gap-2 cursor-pointer">
                      <input
                        type="checkbox" checked={s.enabled}
                        onChange={e => updateApp(app, { enabled: e.target.checked })}
                        className="rounded"
                      />
                      <span className={`inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium ${APP_COLORS[app] ?? 'bg-slate-100 text-slate-600'}`}>
                        {app}
                      </span>
                    </label>
                    {s.enabled && (
                      <select
                        value={s.role} onChange={e => updateApp(app, { role: e.target.value })}
                        className="w-full rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-indigo-500"
                      >
                        {roles.map(r => (
                          <option key={r} value={r}>{roleLabel(app, r)}</option>
                        ))}
                      </select>
                    )}
                    {s.enabled && ALL_COMPANIES_ROLES[app]?.has(s.role) && (
                      <p className="text-xs text-slate-400">Akses semua perusahaan (otomatis untuk role ini)</p>
                    )}
                    {s.enabled && !ALL_COMPANIES_ROLES[app]?.has(s.role) && (
                      <label className="flex items-center gap-2 text-xs text-slate-500 cursor-pointer">
                        <input
                          type="checkbox" checked={s.allCompanies}
                          onChange={e => updateApp(app, { allCompanies: e.target.checked })}
                          className="rounded"
                        />
                        Semua perusahaan
                      </label>
                    )}
                  </div>
                )
              })}
            </div>
          </div>

          {showCompanyPicker && (
            <div>
              <p className="block text-sm font-medium text-slate-700 mb-2">Akses Perusahaan</p>
              <div className="rounded-lg border border-slate-200 divide-y divide-slate-100 max-h-48 overflow-y-auto">
                {companies.map(c => (
                  <label key={c.id} className="flex items-center gap-3 px-3 py-2.5 hover:bg-slate-50 cursor-pointer">
                    <input
                      type="checkbox" checked={selectedCompanyIds.has(c.id)}
                      onChange={() => toggleCompany(c.id)} className="rounded"
                    />
                    <span className="text-sm text-slate-700">{c.name}</span>
                    <span className="ml-auto text-xs text-slate-400">{c.code}</span>
                  </label>
                ))}
              </div>
            </div>
          )}
        </div>

        <div className="border-t border-slate-100 px-6 py-4 flex gap-3">
          <Button onClick={handleSave} loading={saving} className="flex-1">Tambah Pengguna</Button>
          <Button variant="secondary" onClick={onClose} disabled={saving}>Batal</Button>
        </div>
      </div>
    </div>
  )
}

// ---------------------------------------------------------------------------
// Main page
// ---------------------------------------------------------------------------

export default function UserManagement({ profile, onSignOut }: Props) {
  const [users,     setUsers]     = useState<ManagedUser[]>([])
  const [total,     setTotal]     = useState(0)
  const [page,      setPage]      = useState(0)
  const [companies, setCompanies] = useState<Company[]>([])
  const [loading,   setLoading]   = useState(true)
  const [error,     setError]     = useState<string | null>(null)
  const [editTarget,    setEditTarget]    = useState<ManagedUser | null>(null)
  const [showProvision, setShowProvision] = useState(false)

  const load = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const [result, cos] = await Promise.all([
        listUsers(page * PAGE_SIZE, PAGE_SIZE),
        listAllCompanies(),
      ])
      setUsers(result.users)
      setTotal(result.total)
      setCompanies(cos)
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Terjadi kesalahan.')
    } finally {
      setLoading(false)
    }
  }, [page])

  useEffect(() => { void load() }, [load])

  const totalPages = Math.ceil(total / PAGE_SIZE)

  return (
    <div className="min-h-screen bg-slate-50">
      <AppHeader profile={profile} onSignOut={onSignOut} />

      <main className="mx-auto max-w-5xl px-6 py-6 space-y-4">
        <div className="flex items-center justify-between">
          <h1 className="text-lg font-semibold text-slate-900">
            Pengguna {total > 0 && <span className="text-slate-400 font-normal text-base">({total})</span>}
          </h1>
          <Button size="sm" onClick={() => setShowProvision(true)}>+ Tambah Pengguna</Button>
        </div>

        {error && (
          <p className="rounded-lg border border-red-200 bg-red-50 px-4 py-2.5 text-sm text-red-700">{error}</p>
        )}

        {loading ? (
          <p className="py-12 text-center text-sm text-slate-400">Memuat…</p>
        ) : users.length === 0 ? (
          <div className="rounded-xl border border-slate-200 bg-white py-16 text-center">
            <p className="text-sm text-slate-400">Belum ada pengguna.</p>
          </div>
        ) : (
          <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-slate-100 bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-400">
                  <th className="px-4 py-3">Nama</th>
                  <th className="px-4 py-3">Aplikasi & Role</th>
                  <th className="px-4 py-3">Perusahaan</th>
                  <th className="px-4 py-3">Ditambahkan</th>
                  <th className="px-4 py-3">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-50">
                {users.map(user => (
                  <tr key={user.userId} className="hover:bg-indigo-50/30 transition-colors">
                    <td className="px-4 py-3.5">
                      <p className="font-medium text-slate-800">
                        {user.displayName ?? <span className="text-slate-400 italic">Tanpa nama</span>}
                      </p>
                      <p className="text-xs text-slate-400 font-mono truncate max-w-[180px]">{user.userId}</p>
                    </td>
                    <td className="px-4 py-3.5">
                      <div className="flex flex-wrap gap-1">
                        {user.apps.map(a => (
                          <span
                            key={a.app}
                            className={`inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium ${APP_COLORS[a.app] ?? 'bg-slate-100 text-slate-600'} ${!a.isActive ? 'opacity-50' : ''}`}
                            title={`${a.app}: ${roleLabel(a.app, a.role)}`}
                          >
                            {a.app} · {roleLabel(a.app, a.role)}
                          </span>
                        ))}
                        {user.apps.length === 0 && <span className="text-xs text-slate-300">—</span>}
                      </div>
                    </td>
                    <td className="px-4 py-3.5 text-xs text-slate-500">
                      {user.apps.some(a => a.allCompanies)
                        ? <span className="text-indigo-600 font-medium">Semua</span>
                        : user.companies.length === 0
                          ? <span className="text-slate-300">—</span>
                          : user.companies.map(c => c.companyCode).join(', ')
                      }
                    </td>
                    <td className="px-4 py-3.5 text-xs text-slate-400 whitespace-nowrap">
                      {formatDate(user.createdAt)}
                    </td>
                    <td className="px-4 py-3.5">
                      <button
                        onClick={() => setEditTarget(user)}
                        className="text-xs font-semibold text-indigo-600 hover:text-indigo-800 transition-colors"
                      >
                        Edit
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {/* Pagination */}
        {!loading && total > PAGE_SIZE && (
          <div className="flex items-center justify-between px-1 text-sm text-slate-500">
            <span>{page * PAGE_SIZE + 1}–{Math.min((page + 1) * PAGE_SIZE, total)} dari {total} pengguna</span>
            <div className="flex items-center gap-2">
              <button
                onClick={() => setPage(p => p - 1)} disabled={page === 0}
                className="rounded-md border border-slate-200 bg-white px-3 py-1.5 text-xs font-medium text-slate-600 shadow-sm hover:bg-slate-50 disabled:opacity-40 disabled:cursor-not-allowed"
              >
                ← Sebelumnya
              </button>
              <span className="text-xs font-medium text-slate-700">Hal. {page + 1} / {totalPages}</span>
              <button
                onClick={() => setPage(p => p + 1)} disabled={(page + 1) * PAGE_SIZE >= total}
                className="rounded-md border border-slate-200 bg-white px-3 py-1.5 text-xs font-medium text-slate-600 shadow-sm hover:bg-slate-50 disabled:opacity-40 disabled:cursor-not-allowed"
              >
                Berikutnya →
              </button>
            </div>
          </div>
        )}
      </main>

      {editTarget && (
        <EditPanel
          user={editTarget} companies={companies}
          onSave={() => { setEditTarget(null); void load() }}
          onClose={() => setEditTarget(null)}
        />
      )}
      {showProvision && (
        <ProvisionPanel
          companies={companies}
          onSave={() => { setShowProvision(false); void load() }}
          onClose={() => setShowProvision(false)}
        />
      )}
    </div>
  )
}
