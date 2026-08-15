import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { supabase, URL_FUNCIONES } from '../lib/supabase';

const Ctx = createContext(null);

export function SesionProvider({ children }) {
  const [sesion, setSesion] = useState(null);
  const [perfil, setPerfil] = useState(null);
  const [cargando, setCargando] = useState(true);

  useEffect(() => {
    let vivo = true;

    supabase.auth.getSession().then(({ data }) => {
      if (vivo) setSesion(data.session ?? null);
    });

    const { data: sub } = supabase.auth.onAuthStateChange((_evento, s) => {
      setSesion(s ?? null);
    });

    return () => { vivo = false; sub.subscription.unsubscribe(); };
  }, []);

  useEffect(() => {
    if (!sesion) { setPerfil(null); setCargando(false); return; }
    let vivo = true;
    setCargando(true);

    supabase
      .from('perfiles')
      .select('user_id, org_id, rol, trabajador_id, activo')
      .eq('user_id', sesion.user.id)
      .maybeSingle()
      .then(({ data }) => {
        if (!vivo) return;
        setPerfil(data ?? null);
        setCargando(false);
      });

    return () => { vivo = false; };
  }, [sesion]);

  const valor = useMemo(() => ({
    sesion,
    perfil,
    cargando,
    esAdmin: perfil?.rol === 'admin',
    esEncargado: perfil?.rol === 'encargado',

    // --- Acceso administrativo -------------------------------------
    // La contrasena viaja directa a GoTrue por TLS y no se guarda
    // en ningun estado ni almacenamiento de la aplicacion.
    async entrarComoAdmin(correo, contrasena) {
      const { error } = await supabase.auth.signInWithPassword({
        email: correo.trim().toLowerCase(),
        password: contrasena,
      });
      if (error) throw new Error('Credenciales incorrectas');
    },

    // --- Acceso de encargado por PIN -------------------------------
    // El PIN se envia a la Edge Function, que devuelve un token de un
    // solo uso. El PIN nunca toca la base desde el navegador ni queda
    // almacenado en el dispositivo.
    async entrarConPin(pin) {
      const res = await fetch(`${URL_FUNCIONES}/campo-login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ pin }),
      });
      const cuerpo = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(cuerpo.error ?? 'No se pudo acceder');

      const { error } = await supabase.auth.verifyOtp({
        email: cuerpo.correo,
        token_hash: cuerpo.token,
        type: 'magiclink',
      });
      if (error) throw new Error('No se pudo abrir la sesion');
    },

    async salir() {
      await supabase.auth.signOut();
      setPerfil(null);
    },
  }), [sesion, perfil, cargando]);

  return <Ctx.Provider value={valor}>{children}</Ctx.Provider>;
}

export const useSesion = () => {
  const v = useContext(Ctx);
  if (!v) throw new Error('useSesion fuera de SesionProvider');
  return v;
};
