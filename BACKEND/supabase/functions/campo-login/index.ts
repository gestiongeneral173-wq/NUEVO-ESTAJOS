// Única pieza del sistema que ve la SERVICE_ROLE_KEY. Recibe un PIN de 4
// dígitos desde el teclado de campo (FRONTEND/src/campo/PinLogin.jsx),
// lo canjea contra verificar_pin() en Postgres, y si es válido genera un
// enlace mágico de un solo uso que el front convierte en sesión real con
// supabase.auth.verifyOtp(). No existía en este repo (solo desplegada en el
// proyecto de Supabase real) — reconstruida a partir del contrato que ya
// esperaba FRONTEND/src/auth/AuthProvider.jsx y de lo que documenta
// AUDITORIA/auditoria-estajos.html (sección "Edge Function campo-login").
//
// ORIGEN_PERMITIDO es un secreto opcional (`supabase secrets set
// ORIGEN_PERMITIDO=https://tu-dominio`). Sin él —como en local— no se
// restringe el origen; el freno real contra fuerza bruta vive en
// verificar_pin() (huella + límite de intentos), no aquí: ver F-04 y F-29
// en la auditoría.
import { createClient } from "npm:@supabase/supabase-js@2";

const ORIGEN_PERMITIDO = Deno.env.get("ORIGEN_PERMITIDO") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { autoRefreshToken: false, persistSession: false },
});

function cors(origin: string | null): Record<string, string> {
  const headers: Record<string, string> = {
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    Vary: "Origin",
  };
  if (!ORIGEN_PERMITIDO || origin === ORIGEN_PERMITIDO) {
    headers["Access-Control-Allow-Origin"] = origin ?? "*";
  }
  return headers;
}

// x-forwarded-for puede traer "cliente, proxy1, proxy2"; el primero es el
// cliente real. Sin proxy (p.ej. en local) no existe la cabecera.
function huellaDe(req: Request): string {
  return req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "sin-ip";
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin");
  const headers = { ...cors(origin), "Content-Type": "application/json" };

  if (req.method === "OPTIONS") return new Response(null, { headers });

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Método no permitido" }), { status: 405, headers });
  }
  if (ORIGEN_PERMITIDO && origin !== ORIGEN_PERMITIDO) {
    return new Response(JSON.stringify({ error: "Origen no permitido" }), { status: 403, headers });
  }

  let pin: unknown;
  try {
    ({ pin } = await req.json());
  } catch {
    return new Response(JSON.stringify({ error: "Petición inválida" }), { status: 400, headers });
  }
  if (typeof pin !== "string" || !/^\d{4,6}$/.test(pin)) {
    return new Response(JSON.stringify({ error: "PIN inválido" }), { status: 400, headers });
  }

  const { data: filas, error: rpcError } = await admin.rpc("verificar_pin", {
    p_pin: pin,
    p_huella: huellaDe(req),
  });

  // "No encontrado" y "PIN ambiguo" no deben distinguirse de cara al
  // teclado (no hay que darle pistas a quien prueba PINes al azar). El
  // límite de intentos es la excepción: a quien de verdad es el encargado
  // le interesa saber que tiene que esperar, no seguir tecleando.
  if (rpcError?.message?.includes("Demasiados intentos")) {
    return new Response(JSON.stringify({ error: rpcError.message }), { status: 429, headers });
  }
  if (rpcError || !filas || filas.length === 0) {
    return new Response(JSON.stringify({ error: "PIN incorrecto" }), { status: 401, headers });
  }

  const { user_id } = filas[0];
  const { data: userData, error: userError } = await admin.auth.admin.getUserById(user_id);
  if (userError || !userData?.user?.email) {
    return new Response(JSON.stringify({ error: "No se pudo generar la sesión" }), {
      status: 500,
      headers,
    });
  }
  const correo = userData.user.email;

  const { data: link, error: linkError } = await admin.auth.admin.generateLink({
    type: "magiclink",
    email: correo,
  });
  if (linkError || !link?.properties?.hashed_token) {
    return new Response(JSON.stringify({ error: "No se pudo generar la sesión" }), {
      status: 500,
      headers,
    });
  }

  return new Response(JSON.stringify({ token: link.properties.hashed_token, correo }), { headers });
});
