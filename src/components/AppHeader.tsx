interface AppHeaderProps {
  profile:   { displayName: string | null }
  onSignOut: () => void
  children?: React.ReactNode
}

export default function AppHeader({ profile, onSignOut, children }: AppHeaderProps) {
  return (
    <header className="border-b border-slate-200 bg-white shadow-sm">
      <div className="mx-auto flex h-14 max-w-5xl items-center justify-between px-6">
        <div className="flex items-center gap-3 min-w-0">
          <div className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-indigo-600 text-xs font-bold text-white tracking-wide">
            DP
          </div>
          <div className="h-5 w-px shrink-0 bg-slate-200" />
          <span className="text-sm font-semibold text-slate-900">Dentaloka Platform</span>
          {children && <div className="flex items-center gap-3 min-w-0">{children}</div>}
        </div>
        <div className="flex items-center gap-3">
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
