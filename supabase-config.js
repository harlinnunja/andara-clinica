/* Clave pública del proyecto ANDARA. */
const ANDARA_SUPABASE_URL = 'https://tsorbylvnktnllvplatv.supabase.co';
const ANDARA_SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_FpOLZk3230td8AwPgmgDyw_gHYvnAVo';
window.andaraSupabase = window.supabase.createClient(
  ANDARA_SUPABASE_URL,
  ANDARA_SUPABASE_PUBLISHABLE_KEY,
  { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } }
);
