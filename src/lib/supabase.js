import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY;

if (!url || !anonKey) {
  throw new Error(
    "Faltan VITE_SUPABASE_URL o VITE_SUPABASE_ANON_KEY. Copia .env.example a .env y rellénalas.",
  );
}

export const supabase = createClient(url, anonKey, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: false,
  },
});

/**
 * Los errores de PostgREST llegan con `code`, `message` y `hint`. Esto los
 * convierte en algo que se pueda enseñar sin filtrar detalles del esquema.
 */
export function mensajeDeError(error) {
  if (!error) return null;
  const codigo = error.code ?? "";

  // 42501 = permission denied. Casi siempre significa "este rol no puede",
  // no "algo está roto": vale la pena decirlo en ese idioma.
  if (codigo === "42501" || codigo === "PGRST301") return "No tienes permiso para hacer eso.";
  if (codigo === "23505") return "Ya existe un registro igual.";
  if (codigo === "23503") return "No se puede: hay datos que dependen de esto.";
  if (codigo === "23514") return "Algún dato no es válido.";
  if (codigo === "PGRST116") return "No se encontró el registro.";

  // Las excepciones de las funciones (raise exception) llegan tal cual y
  // están escritas para leerse.
  return error.message || "Ha ocurrido un error.";
}

/** Lanza si la respuesta trae error; si no, devuelve los datos. */
export function ok({ data, error }) {
  if (error) throw new Error(mensajeDeError(error));
  return data;
}
