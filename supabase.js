// Configuración pública de Supabase.
// La publishable key puede estar en el navegador; la seguridad depende de RLS.
const SUPABASE_URL = "https://bpakhhbmialmkbcvobeh.supabase.co";
const SUPABASE_KEY = "sb_publishable_zg0IwMXQHA6wVuHwObwusg_qAEOdWrU";

if (!window.supabase) {
  throw new Error("No se pudo cargar Supabase JS. Revisa tu conexión a Internet.");
}

const supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_KEY);
