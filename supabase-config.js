/* Este archivo se genera al desplegar desde variables del repositorio. */
const ANDARA_SUPABASE_URL = '';
const ANDARA_SUPABASE_PUBLISHABLE_KEY = '';
if (!ANDARA_SUPABASE_URL || !ANDARA_SUPABASE_PUBLISHABLE_KEY) {
  console.error('Falta configurar NEXT_PUBLIC_SUPABASE_URL y NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY para publicar.');
}
window.andaraSupabase = window.supabase.createClient(
  ANDARA_SUPABASE_URL,
  ANDARA_SUPABASE_PUBLISHABLE_KEY,
  { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } }
);
