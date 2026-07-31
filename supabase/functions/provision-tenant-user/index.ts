import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface ModuleRole { moduleCode: string; role: string }

interface RequestBody {
  tenantId:    string
  email:       string
  password:    string
  username:    string
  displayName: string
  tenantRole:  'admin' | 'member'
  moduleRoles: ModuleRole[]
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    // Verify caller is authenticated platform admin
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) return json({ ok: false, error: 'Unauthorized' })

    const supabaseUrl  = Deno.env.get('SUPABASE_URL')!
    const serviceKey   = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const anonKey      = Deno.env.get('SUPABASE_ANON_KEY')!

    // Client using caller's JWT — to verify they are a platform admin
    const callerClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    })

    const { data: { user: caller }, error: callerErr } = await callerClient.auth.getUser()
    if (callerErr || !caller) return json({ ok: false, error: 'Unauthorized' })

    const { data: role, error: roleErr } = await callerClient
      .from('user_app_roles')
      .select('is_active')
      .eq('user_id', caller.id)
      .eq('app', 'platform')
      .eq('role', 'admin')
      .maybeSingle()

    if (roleErr || !role?.is_active) return json({ ok: false, error: 'Forbidden: not a platform admin' })

    // Admin client — can create auth users
    const admin = createClient(supabaseUrl, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    })

    const body: RequestBody = await req.json()
    const { tenantId, email, password, username, displayName, tenantRole, moduleRoles } = body

    if (!tenantId || !email || !password || !username) {
      return json({ ok: false, error: 'tenantId, email, password, dan username wajib diisi.' })
    }

    // 1. Create auth user
    const { data: { user: newUser }, error: createErr } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
    })
    if (createErr || !newUser) return json({ ok: false, error: createErr?.message ?? 'Gagal membuat user.' })

    // 2. Insert tenant_users
    const { data: tu, error: tuErr } = await admin
      .from('tenant_users')
      .insert({
        tenant_id:    tenantId,
        auth_user_id: newUser.id,
        username:     username.trim().toLowerCase(),
        display_name: displayName.trim() || null,
        tenant_role:  tenantRole,
        is_active:    true,
      })
      .select('id')
      .single()

    if (tuErr) {
      // Rollback: delete the auth user we just created
      await admin.auth.admin.deleteUser(newUser.id)
      return json({ ok: false, error: tuErr.message })
    }

    // 3. Insert module roles
    if (moduleRoles.length > 0) {
      const rows = moduleRoles.map(mr => ({
        tenant_user_id: tu.id,
        module_code:    mr.moduleCode,
        role:           mr.role,
      }))
      const { error: mrErr } = await admin.from('tenant_user_module_roles').insert(rows)
      if (mrErr) return json({ ok: false, error: mrErr.message })
    }

    return json({ ok: true, authUserId: newUser.id, tenantUserId: tu.id })

  } catch (err) {
    return json({ ok: false, error: err instanceof Error ? err.message : 'Internal error' })
  }
})

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
}
