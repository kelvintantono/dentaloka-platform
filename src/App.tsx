import { useState, useEffect } from 'react'
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import { supabase } from './lib/supabaseClient'
import { fetchPlatformProfile, type PlatformProfile } from './lib/session'
import Login from './pages/Login'
import UserManagement from './pages/UserManagement'
import TenantManagement from './pages/TenantManagement'

type AuthState = 'loading' | 'unauthenticated' | 'unauthorized' | 'ready'

export default function App() {
  const [authState, setAuthState] = useState<AuthState>('loading')
  const [profile,   setProfile]   = useState<PlatformProfile | null>(null)

  async function loadProfile() {
    const p = await fetchPlatformProfile()
    setProfile(p)
    setAuthState(p ? 'ready' : 'unauthorized')
  }

  useEffect(() => {
    const { data: { subscription } } = supabase.auth.onAuthStateChange((event) => {
      if (event === 'SIGNED_OUT') { setAuthState('unauthenticated'); setProfile(null); return }
      if (event === 'SIGNED_IN' || event === 'INITIAL_SESSION') { void loadProfile() }
    })
    return () => subscription.unsubscribe()
  }, [])

  async function handleSignOut() { await supabase.auth.signOut() }

  if (authState === 'loading') {
    return (
      <div className="flex min-h-screen items-center justify-center">
        <span className="h-6 w-6 animate-spin rounded-full border-2 border-indigo-600 border-t-transparent" />
      </div>
    )
  }

  if (authState === 'unauthorized') {
    return (
      <div className="flex min-h-screen items-center justify-center flex-col gap-4">
        <p className="text-sm text-red-600">Akun ini tidak memiliki akses Platform Admin.</p>
        <button onClick={handleSignOut} className="text-sm text-slate-500 underline hover:text-slate-700">Keluar</button>
      </div>
    )
  }

  if (authState === 'unauthenticated') {
    return (
      <BrowserRouter>
        <Routes>
          <Route path="*" element={<Login />} />
        </Routes>
      </BrowserRouter>
    )
  }

  return (
    <BrowserRouter>
      <Routes>
        <Route path="/"        element={<Navigate to="/tenants" replace />} />
        <Route path="/tenants" element={<TenantManagement profile={profile!} onSignOut={handleSignOut} />} />
        <Route path="/users"   element={<UserManagement   profile={profile!} onSignOut={handleSignOut} />} />
        <Route path="*"        element={<Navigate to="/tenants" replace />} />
      </Routes>
    </BrowserRouter>
  )
}
