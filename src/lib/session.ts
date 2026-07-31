import { supabase } from './supabaseClient'

export interface PlatformProfile {
  userId:      string
  displayName: string | null
}

/**
 * Returns a profile if the current user has app='platform', role='admin'.
 * Returns null if unauthenticated or not a platform admin.
 */
export async function fetchPlatformProfile(): Promise<PlatformProfile | null> {
  const { data: { user }, error: userError } = await supabase.auth.getUser()
  if (userError || !user) return null

  const { data, error } = await supabase
    .from('user_app_roles')
    .select('display_name, is_active')
    .eq('user_id', user.id)
    .eq('app', 'platform')
    .eq('role', 'admin')
    .maybeSingle()

  if (error || !data || !data.is_active) return null

  return { userId: user.id, displayName: data.display_name ?? null }
}
