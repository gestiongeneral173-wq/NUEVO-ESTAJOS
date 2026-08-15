import { createClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL;
const anon = import.meta.env.VITE_SUPABASE_ANON_KEY;

if (!url || !anon) {
  throw new Error('Faltan VITE_SUPABASE_URL o VITE_SUPABASE_ANON_KEY. Copia .env.example a .env');
}

// La sesion se guarda en localStorage con rotacion de refresh token.
// Lo unico que persiste es el token emitido por GoTrue: ni contrasenas
// ni PIN pasan jamas por el almacenamiento del navegador.
export const supabase = createClient(url, anon, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: false,
    storageKey: 'estajos.sesion',
  },
  global: { headers: { 'x-cliente': 'estajos-web' } },
});

export const URL_FUNCIONES = `${url}/functions/v1`;
