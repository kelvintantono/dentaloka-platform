import { useState, type FormEvent } from 'react'
import { supabase } from '../lib/supabaseClient'

const EMAIL_DOMAIN = '@dentaloka.com'

function toEmail(username: string): string {
  const u = username.trim().toLowerCase()
  return u.includes('@') ? u : u + EMAIL_DOMAIN
}

export default function Login() {
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [error,    setError]    = useState<string | null>(null)
  const [loading,  setLoading]  = useState(false)

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault()
    setError(null)
    setLoading(true)
    const { error: signInError } = await supabase.auth.signInWithPassword({
      email:    toEmail(username),
      password,
    })
    setLoading(false)
    if (signInError) setError('Username atau password salah.')
  }

  return (
    <div className="flex min-h-screen">
      {/* Left brand panel */}
      <div className="hidden lg:flex lg:w-5/12 flex-col justify-between bg-gradient-to-br from-indigo-700 via-indigo-800 to-indigo-950 p-12 text-white">
        <div className="flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-white/15 text-sm font-bold tracking-wide">
            DP
          </div>
          <span className="text-base font-semibold tracking-wide opacity-90">Dentaloka Platform</span>
        </div>
        <div className="space-y-4">
          <h2 className="text-4xl font-bold leading-snug">
            Platform<br />Administration
          </h2>
          <p className="text-indigo-200 text-base leading-relaxed max-w-xs">
            Kelola pengguna, akses aplikasi, dan perusahaan di seluruh ekosistem Dentaloka.
          </p>
        </div>
        <p className="text-xs text-indigo-400">© 2025 Dentaloka. All rights reserved.</p>
      </div>

      {/* Right form panel */}
      <div className="flex flex-1 flex-col items-center justify-center bg-slate-50 px-6 py-12">
        <div className="w-full max-w-sm">
          {/* Mobile logo */}
          <div className="mb-8 flex items-center gap-2.5 lg:hidden">
            <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-indigo-600 text-xs font-bold text-white">DP</div>
            <span className="font-semibold text-slate-900">Dentaloka Platform</span>
          </div>

          <h1 className="text-2xl font-bold text-slate-900">Selamat datang</h1>
          <p className="mt-1 mb-8 text-sm text-slate-500">Masuk sebagai Platform Administrator</p>

          <form onSubmit={handleSubmit} className="space-y-5">
            <div>
              <label htmlFor="username" className="mb-1.5 block text-sm font-medium text-slate-700">
                Username
              </label>
              <input
                id="username" type="text" required
                autoComplete="username" autoCapitalize="off" autoCorrect="off" spellCheck={false}
                value={username} onChange={e => setUsername(e.target.value)}
                className="w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-sm transition focus:border-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/20"
              />
            </div>
            <div>
              <label htmlFor="password" className="mb-1.5 block text-sm font-medium text-slate-700">
                Password
              </label>
              <input
                id="password" type="password" required autoComplete="current-password"
                value={password} onChange={e => setPassword(e.target.value)}
                className="w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-sm transition focus:border-indigo-500 focus:outline-none focus:ring-2 focus:ring-indigo-500/20"
              />
            </div>

            {error && (
              <div role="alert" className="flex items-center gap-2 rounded-lg border border-red-200 bg-red-50 px-3.5 py-2.5 text-sm text-red-700">
                <svg className="h-4 w-4 shrink-0" fill="currentColor" viewBox="0 0 20 20">
                  <path fillRule="evenodd" d="M10 18a8 8 0 100-16 8 8 0 000 16zm-.75-5.25a.75.75 0 001.5 0v-2.5a.75.75 0 00-1.5 0v2.5zm.75-6a.75.75 0 100 1.5.75.75 0 000-1.5z" clipRule="evenodd" />
                </svg>
                {error}
              </div>
            )}

            <button
              type="submit" disabled={loading}
              className="w-full rounded-lg bg-indigo-600 px-4 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-indigo-700 focus:outline-none focus:ring-2 focus:ring-indigo-500 focus:ring-offset-2 disabled:opacity-60"
            >
              {loading ? (
                <span className="flex items-center justify-center gap-2">
                  <span className="h-4 w-4 animate-spin rounded-full border-2 border-white border-t-transparent" />
                  Masuk…
                </span>
              ) : 'Masuk'}
            </button>
          </form>
        </div>
      </div>
    </div>
  )
}
