import { useLocation, Link } from 'react-router-dom'

interface AppHeaderProps {
  profile:   { displayName: string | null }
  onSignOut: () => void
}

const NAV = [
  { to: '/tenants', label: 'Tenants' },
  { to: '/users',   label: 'Platform Users' },
]

export default function AppHeader({ profile, onSignOut }: AppHeaderProps) {
  const { pathname } = useLocation()

  return (
    <header className="border-b border-slate-200 bg-white shadow-sm">
      <div className="mx-auto flex h-14 max-w-6xl items-center justify-between px-6">
        <div className="flex items-center gap-4 min-w-0">
          <div className="flex items-center gap-2.5 shrink-0">
            <div className="flex h-7 w-7 items-center justify-center rounded-lg bg-indigo-600 text-xs font-bold text-white">
              DP
            </div>
            <span className="text-sm font-semibold text-slate-900 hidden sm:block">Dentaloka Platform</span>
          </div>
          <div className="h-5 w-px bg-slate-200 shrink-0" />
          <nav className="flex items-center gap-1">
            {NAV.map(n => (
              <Link
                key={n.to}
                to={n.to}
                className={`rounded-md px-3 py-1.5 text-sm font-medium transition ${
                  pathname.startsWith(n.to)
                    ? 'bg-indigo-50 text-indigo-700'
                    : 'text-slate-500 hover:bg-slate-100 hover:text-slate-700'
                }`}
              >
                {n.label}
              </Link>
            ))}
          </nav>
        </div>
        <div className="flex items-center gap-3 shrink-0">
          {profile.displayName && (
            <span className="hidden sm:block text-sm text-slate-500">{profile.displayName}</span>
          )}
          <button
            onClick={onSignOut}
            className="rounded-md px-3 py-1.5 text-sm text-slate-500 transition hover:bg-red-50 hover:text-red-600"
          >
            Keluar
          </button>
        </div>
      </div>
    </header>
  )
}
