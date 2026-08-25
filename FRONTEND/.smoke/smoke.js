import { jsx, jsxs, Fragment } from "react/jsx-runtime";
import assert from "node:assert/strict";
import { renderToStaticMarkup } from "react-dom/server";
import { createContext, useState, useCallback, useEffect, useContext, useRef, useMemo } from "react";
import { createClient } from "@supabase/supabase-js";
import { X, ChevronUp, ChevronDown, CircleUser, ShieldCheck, ArrowLeft, LogOut, Calendar, Plus, Check, Search, Trash2, Send, Delete, Pen, EyeOff, Eye, TrendingDown, Wallet, UserX, Copy, KeyRound, Settings, ShieldAlert, Clock, ChevronRight, Truck, Users, Download, FileSpreadsheet, Printer } from "lucide-react";
const CODIGOS = /* @__PURE__ */ new Set([
  "42501",
  // insufficient_privilege
  "42P01",
  // undefined_table
  "42883",
  // undefined_function
  "3F000",
  // invalid_schema_name
  "PGRST106",
  // el esquema no está expuesto
  "PGRST202",
  // la función no existe en el catálogo de PostgREST
  "PGRST301"
  // JWT rechazado
]);
let cortado = false;
const oyentes = /* @__PURE__ */ new Set();
const hayCorte = () => cortado;
const pareceCorte = (error) => Boolean(error) && CODIGOS.has(error.code ?? "");
function fijarCorte(valor) {
  if (valor === cortado) return;
  cortado = valor;
  for (const fn of oyentes) fn();
}
const marcarCorte = () => fijarCorte(true);
const url = "https://smoke.invalid";
const anonKey = "smoke";
const supabase = createClient(url, anonKey, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: false
  }
});
function mensajeDeError(error) {
  if (!error) return null;
  const codigo = error.code ?? "";
  if (codigo === "42501" || codigo === "PGRST301")
    return "No tienes permiso para hacer eso.";
  if (codigo === "23505") return "Ya existe un registro igual.";
  if (codigo === "23503") return "No se puede: hay datos que dependen de esto.";
  if (codigo === "23514") return "Algún dato no es válido.";
  if (codigo === "PGRST116") return "No se encontró el registro.";
  return error.message || "Ha ocurrido un error.";
}
async function comprobarCorte() {
  const { error } = await supabase.rpc("hoy_local");
  fijarCorte(pareceCorte(error));
  return hayCorte();
}
function ok({ data, error }) {
  if (error) {
    if (pareceCorte(error) && !hayCorte()) comprobarCorte();
    throw new Error(mensajeDeError(error));
  }
  return data;
}
const AuthContext = createContext(null);
function AuthProvider({ children }) {
  const [sesion, setSesion] = useState(null);
  const [perfil, setPerfil] = useState(null);
  const [cargando, setCargando] = useState(true);
  const cargarPerfil = useCallback(async (userId) => {
    var _a;
    if (!userId) return null;
    const { data, error } = await supabase.from("perfiles").select(
      "user_id, org_id, rol, trabajador_id, activo, organizaciones(nombre)"
    ).eq("user_id", userId).maybeSingle();
    if (error || !data || !data.activo) return null;
    return { ...data, org_nombre: ((_a = data.organizaciones) == null ? void 0 : _a.nombre) ?? "" };
  }, []);
  useEffect(() => {
    let vivo = true;
    supabase.auth.getSession().then(async ({ data }) => {
      const s = data.session ?? null;
      const p = s ? await cargarPerfil(s.user.id) : null;
      if (!vivo) return;
      setSesion(s);
      setPerfil(p);
      setCargando(false);
    });
    const { data: sub } = supabase.auth.onAuthStateChange(
      async (_evento, s) => {
        const p = s ? await cargarPerfil(s.user.id) : null;
        if (!vivo) return;
        setSesion(s ?? null);
        setPerfil(p);
        setCargando(false);
      }
    );
    return () => {
      vivo = false;
      sub.subscription.unsubscribe();
    };
  }, [cargarPerfil]);
  const entrarCentral = useCallback(
    async (correo, password) => {
      const { data, error } = await supabase.auth.signInWithPassword({
        email: correo.trim(),
        password
      });
      if (error) throw new Error("Correo o contraseña incorrectos.");
      const p = await cargarPerfil(data.user.id);
      if (!p) {
        await supabase.auth.signOut();
        throw new Error("Esta cuenta no tiene acceso.");
      }
      if (p.rol !== "admin") {
        await supabase.auth.signOut();
        throw new Error("Esta cuenta no es de administración.");
      }
      return p;
    },
    [cargarPerfil]
  );
  const entrarConPin = useCallback(
    async (pin) => {
      var _a, _b;
      const { data, error } = await supabase.functions.invoke("campo-login", {
        body: { pin }
      });
      if (error) {
        let mensaje = "No se pudo entrar.";
        try {
          const cuerpo = await ((_b = (_a = error.context) == null ? void 0 : _a.json) == null ? void 0 : _b.call(_a));
          if (cuerpo == null ? void 0 : cuerpo.error) mensaje = cuerpo.error;
        } catch {
        }
        throw new Error(mensaje);
      }
      if (!(data == null ? void 0 : data.token) || !(data == null ? void 0 : data.correo)) throw new Error("PIN incorrecto");
      ok(
        await supabase.auth.verifyOtp({
          token_hash: data.token,
          type: "magiclink"
        })
      );
      const { data: s } = await supabase.auth.getSession();
      const p = s.session ? await cargarPerfil(s.session.user.id) : null;
      if (!p) {
        await supabase.auth.signOut();
        throw new Error("Este PIN ya no tiene acceso.");
      }
      return p;
    },
    [cargarPerfil]
  );
  const salir = useCallback(async () => {
    await supabase.auth.signOut();
    setSesion(null);
    setPerfil(null);
  }, []);
  return /* @__PURE__ */ jsx(
    AuthContext.Provider,
    {
      value: { sesion, perfil, cargando, entrarCentral, entrarConPin, salir },
      children
    }
  );
}
function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error("useAuth fuera de AuthProvider");
  return ctx;
}
const colors = {
  navyDark: "#101820",
  navyMedium: "#2B3A4A",
  primary: "#24597F",
  gold: "#6B7684",
  appBg: "#EEF1F4",
  danger: "#A23B3B",
  line: "#D7DEE5",
  muted: "#66707C"
};
function hexToRgba(hex, alpha) {
  const limpio = hex.replace("#", ""), int = parseInt(limpio, 16), r = int >> 16 & 255, g = int >> 8 & 255, b = int & 255;
  return `rgba(${r},${g},${b},${alpha})`;
}
function Num({ children, tone = "default", className = "" }) {
  const color = tone === "muted" ? colors.muted : tone === "strong" ? colors.navyDark : colors.navyMedium;
  return /* @__PURE__ */ jsx(
    "span",
    {
      className: `cifra text-[13px] ${className}`,
      style: {
        color
      },
      children
    }
  );
}
function Anadido({ valor }) {
  if (!Number(valor)) return null;
  return /* @__PURE__ */ jsxs("span", { style: { color: colors.primary }, title: "Añadido desde Central", children: [
    "+",
    Number(valor)
  ] });
}
function StatusDot({ tone = "ok", className = "" }) {
  const color = tone === "ok" ? colors.primary : tone === "pendiente" ? "#9DA19C" : colors.danger;
  return /* @__PURE__ */ jsx(
    "span",
    {
      className: `inline-block w-1.5 h-1.5 rounded-full flex-shrink-0 ${className}`,
      style: {
        background: color
      }
    }
  );
}
function AvatarIcon({
  size = 28,
  tone = "navy",
  icon: Icon = CircleUser
}) {
  return /* @__PURE__ */ jsx(
    "div",
    {
      style: {
        width: size,
        height: size,
        borderRadius: Math.round(size * 0.3),
        flexShrink: 0,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        background: "#F1F1EE"
      },
      children: /* @__PURE__ */ jsx(
        Icon,
        {
          style: {
            width: size * 0.5,
            height: size * 0.5,
            color: tone === "gray" ? "#9DA19C" : colors.navyMedium
          },
          strokeWidth: 1.6
        }
      )
    }
  );
}
function Card({ children, className = "", style = {}, onClick }) {
  return /* @__PURE__ */ jsx(
    "div",
    {
      onClick,
      className: `bg-white rounded-xl p-5 border transition-shadow ${onClick ? "card-interactiva cursor-pointer" : ""} ${className}`,
      style: {
        borderColor: colors.line,
        ...style
      },
      children
    }
  );
}
function SectionTitle({ color = "gold", children, className = "" }) {
  return /* @__PURE__ */ jsx(
    "h2",
    {
      className: `eyebrow mb-4 ${className}`,
      style: {
        color: colors.muted
      },
      children
    }
  );
}
function Button({
  variant = "primary",
  icon = null,
  active = false,
  disabled = false,
  className = "",
  onClick,
  type = "button",
  children
}) {
  if (variant === "pill") {
    return /* @__PURE__ */ jsx(
      "button",
      {
        type,
        disabled,
        onClick,
        className: `px-3.5 min-h-[36px] rounded-lg text-[13px] font-medium whitespace-nowrap transition-colors active:scale-95 disabled:opacity-40 ${className}`,
        style: active ? {
          background: colors.navyDark,
          color: "#fff"
        } : {
          background: "transparent",
          color: colors.muted,
          border: `1px solid ${colors.line}`
        },
        children
      }
    );
  }
  const variantes = {
    primary: {
      background: colors.primary,
      color: "#fff"
    },
    dark: {
      background: colors.navyDark,
      color: "#fff"
    },
    outline: {
      background: "#fff",
      color: colors.navyDark,
      border: `1px solid ${colors.line}`
    },
    gold: {
      background: colors.navyDark,
      color: "#fff"
    },
    danger: {
      background: "#fff",
      color: colors.danger,
      border: `1px solid ${hexToRgba(colors.danger, 0.3)}`
    }
  }, estilo = variantes[variant] || variantes.primary;
  return /* @__PURE__ */ jsxs(
    "button",
    {
      type,
      disabled,
      onClick,
      className: `w-full min-h-[48px] px-4 rounded-lg text-sm font-medium flex items-center justify-center gap-2 transition-all active:scale-[0.99] disabled:opacity-35 disabled:cursor-not-allowed ${className}`,
      style: estilo,
      children: [
        icon,
        children
      ]
    }
  );
}
function Input({ label, hint, className = "", style = {}, ...rest }) {
  return /* @__PURE__ */ jsxs("div", { children: [
    label && /* @__PURE__ */ jsx(
      "label",
      {
        className: "eyebrow block mb-2",
        style: {
          color: colors.muted
        },
        children: label
      }
    ),
    /* @__PURE__ */ jsx(
      "input",
      {
        ...rest,
        className: `w-full min-h-[46px] px-3.5 bg-white border rounded-lg text-sm outline-none focus:border-primary transition-colors placeholder:text-gray-400 ${className}`,
        style: {
          color: colors.navyDark,
          borderColor: colors.line,
          ...style
        }
      }
    ),
    hint && /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mt-2", children: hint })
  ] });
}
function Sheet({ open, title, onClose, children, maxW = "max-w-md" }) {
  return open ? /* @__PURE__ */ jsx(
    "div",
    {
      className: "fixed inset-0 z-[80] flex items-end sm:items-center justify-center sm:p-4",
      style: {
        background: "rgba(25,27,26,0.35)"
      },
      onClick: onClose,
      children: /* @__PURE__ */ jsxs(
        "div",
        {
          className: `bg-white rounded-t-2xl sm:rounded-xl px-5 pb-6 pt-3 sm:pt-5 shadow-sheet w-full ${maxW} max-h-[88vh] overflow-y-auto`,
          onClick: (s) => s.stopPropagation(),
          style: {
            animation: "slideUp 240ms cubic-bezier(0.16,1,0.3,1)"
          },
          children: [
            /* @__PURE__ */ jsx(
              "div",
              {
                className: "w-8 h-1 rounded-full mx-auto mb-4 sm:hidden",
                style: {
                  background: colors.line
                }
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-between mb-5", children: [
              /* @__PURE__ */ jsx(
                "h2",
                {
                  className: "text-[15px] font-semibold",
                  style: {
                    color: colors.navyDark
                  },
                  children: title
                }
              ),
              /* @__PURE__ */ jsx(
                "button",
                {
                  onClick: onClose,
                  "aria-label": "Cerrar",
                  className: "w-9 h-9 -mr-2 flex items-center justify-center rounded-lg text-gray-500 hover:bg-gray-50 active:scale-90 transition-all",
                  children: /* @__PURE__ */ jsx(X, { className: "w-[18px] h-[18px]" })
                }
              )
            ] }),
            children
          ]
        }
      )
    }
  ) : null;
}
function IconBubble({ icon: Icon, size = "md", shape = "circle" }) {
  const px = {
    sm: 30,
    md: 38,
    lg: 46,
    xl: 72
  }[size];
  return /* @__PURE__ */ jsx(
    "div",
    {
      className: "flex items-center justify-center flex-shrink-0",
      style: {
        width: px,
        height: px,
        background: "#F1F1EE",
        borderRadius: shape === "square" ? Math.round(px * 0.26) : 9999
      },
      children: /* @__PURE__ */ jsx(
        Icon,
        {
          style: {
            width: px * 0.44,
            height: px * 0.44,
            color: colors.navyMedium
          },
          strokeWidth: 1.6
        }
      )
    }
  );
}
function StatCard({ value, label, color = "navy" }) {
  const colores = {
    navy: colors.navyDark,
    primary: colors.primary,
    danger: colors.danger,
    gold: colors.navyDark
  };
  return /* @__PURE__ */ jsxs(
    "div",
    {
      className: "bg-white rounded-xl p-4 border",
      style: {
        borderColor: colors.line
      },
      children: [
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "cifra text-[22px] font-medium leading-none",
            style: {
              color: colores[color]
            },
            children: value
          }
        ),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "eyebrow mt-2.5",
            style: {
              color: colors.muted
            },
            children: label
          }
        )
      ]
    }
  );
}
function Accordion({
  title,
  color = "green",
  children,
  defaultOpen = false
}) {
  const [abierto, setAbierto] = useState(defaultOpen);
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsxs(
      "button",
      {
        onClick: () => setAbierto((o) => !o),
        className: "w-full flex items-center justify-between",
        children: [
          /* @__PURE__ */ jsx(SectionTitle, { color, className: "mb-0", children: title }),
          abierto ? /* @__PURE__ */ jsx(ChevronUp, { className: "w-4 h-4 text-gray-500" }) : /* @__PURE__ */ jsx(ChevronDown, { className: "w-4 h-4 text-gray-500" })
        ]
      }
    ),
    abierto && /* @__PURE__ */ jsx("div", { className: "mt-4", children })
  ] });
}
function LoginCentral({ onCancel }) {
  const { entrarCentral } = useAuth();
  const [correo, setCorreo] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState(null);
  const [entrando, setEntrando] = useState(false);
  const enviar = async (e) => {
    e.preventDefault();
    setError(null);
    setEntrando(true);
    try {
      await entrarCentral(correo, password);
    } catch (err) {
      setError(err.message);
      setPassword("");
    } finally {
      setEntrando(false);
    }
  };
  return /* @__PURE__ */ jsx(
    "div",
    {
      className: "fixed inset-0 z-[70] flex items-center justify-center p-5",
      style: { background: "rgba(0,0,0,0.55)" },
      onClick: onCancel,
      children: /* @__PURE__ */ jsxs(
        "div",
        {
          className: "bg-white rounded-xl p-5 shadow-2xl w-full max-w-xs",
          onClick: (ev) => ev.stopPropagation(),
          style: { animation: "slideUp 200ms ease-out" },
          children: [
            /* @__PURE__ */ jsxs("div", { className: "flex flex-col items-center mb-4", children: [
              /* @__PURE__ */ jsx(
                "div",
                {
                  className: "w-11 h-11 rounded-xl flex items-center justify-center mb-3",
                  style: { background: "#F1F1EE" },
                  children: /* @__PURE__ */ jsx(
                    ShieldCheck,
                    {
                      className: "w-5 h-5",
                      style: { color: colors.navyMedium },
                      strokeWidth: 1.6
                    }
                  )
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "font-semibold text-sm",
                  style: { color: colors.navyDark },
                  children: "Acceso de administrador"
                }
              ),
              /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center mt-1", children: "Central guarda el padrón y los pagos." })
            ] }),
            /* @__PURE__ */ jsxs("form", { onSubmit: enviar, className: "space-y-3", children: [
              /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Correo",
                  type: "email",
                  autoComplete: "username",
                  autoFocus: true,
                  value: correo,
                  onChange: (ev) => setCorreo(ev.target.value)
                }
              ),
              /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Contraseña",
                  type: "password",
                  autoComplete: "current-password",
                  value: password,
                  onChange: (ev) => setPassword(ev.target.value)
                }
              ),
              error && /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-[11px] text-center",
                  style: { color: colors.danger },
                  children: error
                }
              ),
              /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 pt-1", children: [
                /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onCancel, children: "Cancelar" }),
                /* @__PURE__ */ jsx(
                  Button,
                  {
                    variant: "dark",
                    type: "submit",
                    disabled: entrando || !correo.trim() || !password,
                    children: entrando ? "Entrando…" : "Entrar"
                  }
                )
              ] })
            ] })
          ]
        }
      )
    }
  );
}
const CODE_META = {
  E: {
    label: "Encargado",
    color: "#2F5C46",
    tipo: "rol"
  },
  C: {
    label: "Chofer",
    color: "#3D6B8C",
    tipo: "rol"
  },
  A: {
    label: "Ayudante",
    color: "#A6752B",
    tipo: "rol"
  },
  P: {
    label: "Pasajero",
    color: "#7C6A8C",
    tipo: "rol"
  },
  X: {
    label: "Sin asignar",
    color: "#9DA19C",
    tipo: "rol"
  },
  Q: {
    label: "Quincenal",
    color: "#C4883A",
    tipo: "pago"
  },
  M: {
    label: "Mensual",
    color: "#5B4E7A",
    tipo: "pago"
  }
};
function CodeBadge({ code, size = 18 }) {
  const meta = CODE_META[code];
  if (!meta) {
    return null;
  }
  const esRol = meta.tipo === "rol";
  return /* @__PURE__ */ jsx(
    "span",
    {
      title: meta.label,
      "aria-label": meta.label,
      className: "cifra",
      style: {
        width: size,
        height: size,
        minWidth: size,
        borderRadius: esRol ? Math.round(size * 0.28) : 9999,
        background: esRol ? meta.color : "transparent",
        border: esRol ? "none" : `1px solid ${colors.line}`,
        color: esRol ? "#fff" : meta.color,
        fontSize: Math.round(size * 0.54),
        fontWeight: 500,
        display: "inline-flex",
        alignItems: "center",
        justifyContent: "center",
        lineHeight: 1,
        flexShrink: 0
      },
      children: code
    }
  );
}
function CodeBadges({ codes = [], size = 18, gap = 4 }) {
  return !codes || codes.length === 0 ? null : /* @__PURE__ */ jsx(
    "span",
    {
      className: "inline-flex items-center flex-shrink-0",
      style: {
        gap
      },
      children: codes.map((cod) => /* @__PURE__ */ jsx(CodeBadge, { code: cod, size }, cod))
    }
  );
}
const nombrePersona = (personas, id) => {
  var _a;
  return ((_a = personas.find((persona) => persona.id === id)) == null ? void 0 : _a.nombre) ?? "—";
};
function rosterToList(roster) {
  var _a, _b, _c;
  const filas = [];
  const vistos = /* @__PURE__ */ new Set();
  if (roster.encargado && ((_a = roster.horasRoles) == null ? void 0 : _a[roster.encargado])) {
    const roles = ["E"];
    if (roster.chofer === roster.encargado) roles.push("C");
    filas.push({
      id: roster.encargado,
      roles,
      ...(_b = roster.horasRoles) == null ? void 0 : _b[roster.encargado]
    });
    vistos.add(roster.encargado);
  }
  if (roster.chofer && !vistos.has(roster.chofer)) {
    filas.push({
      id: roster.chofer,
      roles: ["C"],
      ...(_c = roster.horasRoles) == null ? void 0 : _c[roster.chofer]
    });
    vistos.add(roster.chofer);
  }
  for (const pasajero of roster.pasajeros || []) {
    filas.push({
      id: pasajero.id,
      roles: [],
      horas: pasajero.horas,
      destajo: pasajero.destajo
    });
  }
  return filas;
}
const cierreDeCiclo = (state2, ciclo) => {
  var _a, _b;
  return ((_b = (_a = state2.periodos) == null ? void 0 : _a[ciclo]) == null ? void 0 : _b.fin) || "";
};
const hastaElCierre = (cierre) => (fecha) => !cierre || !fecha || fecha <= cierre;
function importeJornada(j) {
  const horas = Number(j.horas || 0) + Number(j.horas_central || 0);
  const destajo = Number(j.destajo || 0) + Number(j.destajo_central || 0);
  return Math.round(
    (horas * Number(j.tarifa || 0) + destajo + Number(j.plus_chofer || 0)) * 100
  ) / 100;
}
function importeTemporal(t) {
  return Math.round(
    (Number(t.horas_trabajadas || 0) * Number(t.tarifa_hora || 0) + Number(t.destajo || 0)) * 100
  ) / 100;
}
function calcEmpleado(state2, empleadoId) {
  var _a;
  const trabajador = (_a = state2.trabajadores) == null ? void 0 : _a.find((t) => t.id === empleadoId);
  const dentro = hastaElCierre(
    cierreDeCiclo(state2, (trabajador == null ? void 0 : trabajador.payment_period) ?? "quincenal")
  );
  const jornadas = state2.jornadas.filter(
    (j) => j.empleado_id === empleadoId && !j.fue_liquidado && dentro(j.fecha)
  );
  const adelantos = state2.adelantos.filter(
    (a) => a.empleado_id === empleadoId && dentro(a.fecha)
  );
  const totalDevengado = jornadas.reduce(
    (total, j) => total + importeJornada(j),
    0
  );
  const totalAdelantos = adelantos.reduce(
    (total, a) => total + Number(a.monto),
    0
  );
  return {
    jornadas,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos
  };
}
function estadoPago(state2, empleadoId) {
  var _a, _b, _c;
  const pend = calcEmpleado(state2, empleadoId);
  if (pend.jornadas.length > 0 || pend.adelantos.length > 0) return "pendiente";
  const trabajador = (_a = state2.trabajadores) == null ? void 0 : _a.find((t) => t.id === empleadoId);
  const finVigente = (_c = (_b = state2.periodos) == null ? void 0 : _b[(trabajador == null ? void 0 : trabajador.payment_period) ?? "quincenal"]) == null ? void 0 : _c.fin;
  const pagado = !!finVigente && (state2.pagos ?? []).some(
    (pago) => pago.empleado_id === empleadoId && pago.periodo_fin === finVigente
  );
  return pagado ? "pagado" : "sin_movimientos";
}
function saldoEmpleado(state2, empleadoId) {
  return calcEmpleado(state2, empleadoId).totalPagar;
}
function calcVehiculo(state2, vehiculoId) {
  const dentro = hastaElCierre(cierreDeCiclo(state2, "quincenal"));
  const dias = state2.plazasVehiculo.filter(
    (d) => d.vehiculo_id === vehiculoId && dentro(d.fecha)
  );
  const adelantos = state2.adelantosVehiculo.filter(
    (a) => a.vehiculo_id === vehiculoId && dentro(a.fecha)
  );
  const totalDevengado = dias.reduce(
    (total, d) => total + d.plazas * d.tarifa_aplicada,
    0
  );
  const totalAdelantos = adelantos.reduce(
    (total, a) => total + Number(a.monto),
    0
  );
  return {
    dias,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos
  };
}
function FurgonetaCard({ furgoneta, roster, personas }) {
  const filas = rosterToList(roster), temporales = roster.temporales ?? [], aBordo = [...filas, ...temporales], totalHoras = aBordo.reduce((s, fila) => s + (fila.horas || 0), 0), totalDestajo = aBordo.reduce((s, fila) => s + (fila.destajo || 0), 0);
  return /* @__PURE__ */ jsxs(Card, { className: "!p-0 overflow-hidden", children: [
    /* @__PURE__ */ jsxs("div", { className: "flex items-baseline gap-2 px-5 pt-4 pb-3", children: [
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "font-semibold text-[17px] tracking-tight",
          style: {
            color: colors.navyDark
          },
          children: furgoneta.nombre
        }
      ),
      /* @__PURE__ */ jsxs(
        "span",
        {
          className: "text-[11px] flex-1",
          style: {
            color: colors.muted
          },
          children: [
            /* @__PURE__ */ jsx("span", { className: "cifra", children: aBordo.length }),
            "/",
            /* @__PURE__ */ jsx("span", { className: "cifra", children: furgoneta.plazas }),
            " plazas"
          ]
        }
      ),
      /* @__PURE__ */ jsxs(
        "span",
        {
          className: "flex items-center gap-1.5 text-[11px]",
          style: {
            color: colors.muted
          },
          children: [
            /* @__PURE__ */ jsx(StatusDot, { tone: "ok" }),
            " Cerrada"
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "px-5 pb-1", children: [
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "flex items-center gap-2 pb-2 border-b",
          style: {
            borderColor: colors.line
          },
          children: [
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "eyebrow flex-1",
                style: {
                  color: "#9DA19C"
                },
                children: "Persona"
              }
            ),
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "eyebrow w-9 text-right",
                style: {
                  color: "#9DA19C"
                },
                children: "Horas"
              }
            ),
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "eyebrow w-12 text-right",
                style: {
                  color: "#9DA19C"
                },
                children: "Destajo"
              }
            )
          ]
        }
      ),
      /* @__PURE__ */ jsx("div", { children: filas.map((fila) => /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 py-2.5", children: [
        /* @__PURE__ */ jsxs("span", { className: "flex-1 min-w-0 flex items-center gap-1.5", children: [
          /* @__PURE__ */ jsx(
            "span",
            {
              className: "text-sm truncate",
              style: {
                color: colors.navyDark
              },
              children: nombrePersona(personas, fila.id)
            }
          ),
          /* @__PURE__ */ jsx(CodeBadges, { codes: fila.roles, size: 15 })
        ] }),
        /* @__PURE__ */ jsx(Num, { className: "w-9 text-right", children: fila.horas ?? 0 }),
        /* @__PURE__ */ jsxs(Num, { className: "w-12 text-right", children: [
          "€",
          fila.destajo ?? 0
        ] })
      ] }, fila.id)) }),
      temporales.length > 0 && /* @__PURE__ */ jsxs(
        "div",
        {
          className: "border-t pt-2 pb-1",
          style: {
            borderColor: colors.line
          },
          children: [
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "eyebrow",
                style: {
                  color: "#9DA19C"
                },
                children: "Temporales"
              }
            ),
            temporales.map((temporal) => /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 py-2.5", children: [
              /* @__PURE__ */ jsx(
                "span",
                {
                  className: "flex-1 min-w-0 text-sm truncate",
                  style: {
                    color: colors.navyDark
                  },
                  children: temporal.nombre
                }
              ),
              /* @__PURE__ */ jsx(Num, { className: "w-9 text-right", children: temporal.horas ?? 0 }),
              /* @__PURE__ */ jsxs(Num, { className: "w-12 text-right", children: [
                "€",
                temporal.destajo ?? 0
              ] })
            ] }, temporal.id))
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsxs(
      "div",
      {
        className: "flex items-center gap-2 px-5 py-3 border-t",
        style: {
          borderColor: colors.line
        },
        children: [
          /* @__PURE__ */ jsx(
            "span",
            {
              className: "eyebrow flex-1",
              style: {
                color: colors.muted
              },
              children: "Total"
            }
          ),
          /* @__PURE__ */ jsx(Num, { tone: "strong", className: "w-9 text-right font-medium", children: totalHoras }),
          /* @__PURE__ */ jsxs(Num, { tone: "strong", className: "w-12 text-right font-medium", children: [
            "€",
            totalDestajo
          ] })
        ]
      }
    )
  ] });
}
function AppHeader({
  title = "ESTAJOS",
  subtitle,
  onLogout,
  backTo,
  right
}) {
  return /* @__PURE__ */ jsx(
    "header",
    {
      className: "px-3 sm:px-6 lg:px-8 sticky top-0 z-30 bg-white border-b",
      style: {
        borderColor: colors.line,
        paddingTop: "calc(0.55rem + env(safe-area-inset-top, 0px))",
        paddingBottom: "0.55rem"
      },
      children: /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-between max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto", children: [
        /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1 min-w-0", children: [
          backTo && /* @__PURE__ */ jsx(
            "button",
            {
              onClick: backTo,
              "aria-label": "Volver",
              className: "w-10 h-10 flex items-center justify-center rounded-lg -ml-1 active:scale-90 transition-transform",
              style: {
                color: colors.navyMedium
              },
              children: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-[18px] h-[18px]" })
            }
          ),
          /* @__PURE__ */ jsxs("div", { className: `min-w-0 ${backTo ? "" : "ml-2"}`, children: [
            /* @__PURE__ */ jsx(
              "h1",
              {
                className: "font-semibold text-[15px] tracking-tight truncate",
                style: {
                  color: colors.navyDark
                },
                children: title
              }
            ),
            subtitle && /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-[11px] truncate",
                style: {
                  color: colors.muted
                },
                children: subtitle
              }
            )
          ] })
        ] }),
        /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1 flex-shrink-0", children: [
          right,
          onLogout && /* @__PURE__ */ jsxs(
            "button",
            {
              onClick: onLogout,
              className: "flex items-center gap-1.5 px-3 min-h-[36px] rounded-lg text-[13px] font-medium active:scale-95 transition-transform",
              style: {
                color: colors.muted
              },
              children: [
                /* @__PURE__ */ jsx(LogOut, { className: "w-[15px] h-[15px]" }),
                " Salir"
              ]
            }
          )
        ] })
      ] })
    }
  );
}
const hoy = () => (/* @__PURE__ */ new Date()).toLocaleDateString("sv-SE");
function formatFecha(fecha) {
  if (!fecha) return "—";
  const texto = (/* @__PURE__ */ new Date(fecha + "T00:00:00")).toLocaleDateString("es-ES", {
    day: "numeric",
    month: "long",
    year: "numeric"
  });
  return fecha === hoy() ? `Hoy · ${texto}` : texto;
}
const ddmm = (fecha) => fecha ? `${fecha.slice(8, 10)}/${fecha.slice(5, 7)}` : "";
const normalizar = (texto) => (texto || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
function eur(n) {
  return `€${Number(n || 0).toFixed(2)}`;
}
let secuencia = 0;
const idLocal = () => `tmp-${++secuencia}`;
const LETRAS_DIA = ["D", "L", "M", "MI", "J", "V", "S"];
function diaSemana(fecha) {
  if (!fecha) return null;
  const dia = (/* @__PURE__ */ new Date(fecha + "T00:00:00")).getDay();
  return { letra: LETRAS_DIA[dia], finde: dia === 0 || dia === 6 };
}
function CampoInicio({
  registrosCampo: registrosCampo2,
  vehiculos,
  personas,
  onLogout,
  onAbrirRegistro
}) {
  const HOY2 = hoy();
  const fechaInputRef = useRef(null);
  const [fecha, setFecha] = useState(HOY2), delDia = registrosCampo2[fecha] || {}, cerradas = vehiculos.filter((vehiculo) => delDia[vehiculo.id]), pendientes = vehiculos.filter((vehiculo) => !delDia[vehiculo.id]), totalPersonas = cerradas.reduce(
    (i, cerrada) => {
      var _a;
      return i + rosterToList(delDia[cerrada.id]).length + (((_a = delDia[cerrada.id].temporales) == null ? void 0 : _a.length) ?? 0);
    },
    0
  );
  return /* @__PURE__ */ jsxs(
    "div",
    {
      className: "min-h-screen pb-28",
      style: {
        background: colors.appBg
      },
      children: [
        /* @__PURE__ */ jsx(AppHeader, { onLogout }),
        /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-7 sm:pt-9 lg:pt-12 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto", children: [
          /* @__PURE__ */ jsxs("div", { className: "mb-6", children: [
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "eyebrow",
                style: {
                  color: colors.muted
                },
                children: "Parte del día"
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-between gap-2 mt-1.5", children: [
              /* @__PURE__ */ jsx(
                "h1",
                {
                  className: "text-[26px] font-semibold tracking-tight leading-none",
                  style: {
                    color: colors.navyDark
                  },
                  children: formatFecha(fecha)
                }
              ),
              /* @__PURE__ */ jsxs("div", { className: "relative flex-shrink-0", children: [
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    type: "button",
                    onClick: () => {
                      var _a, _b;
                      return (_b = (_a = fechaInputRef.current) == null ? void 0 : _a.showPicker) == null ? void 0 : _b.call(_a);
                    },
                    className: "w-10 h-10 rounded-xl border flex items-center justify-center bg-white",
                    style: {
                      borderColor: colors.line,
                      color: colors.navyDark
                    },
                    "aria-label": "Ver fecha anterior",
                    children: /* @__PURE__ */ jsx(Calendar, { className: "w-4 h-4" })
                  }
                ),
                /* @__PURE__ */ jsx(
                  "input",
                  {
                    ref: fechaInputRef,
                    type: "date",
                    value: fecha,
                    max: HOY2,
                    "aria-hidden": "true",
                    tabIndex: -1,
                    onChange: (i) => setFecha(i.target.value || HOY2),
                    className: "absolute w-px h-px opacity-0 pointer-events-none"
                  }
                )
              ] })
            ] }),
            /* @__PURE__ */ jsxs(
              "p",
              {
                className: "text-[13px] mt-2.5",
                style: {
                  color: colors.muted
                },
                children: [
                  /* @__PURE__ */ jsx("span", { className: "cifra", children: cerradas.length }),
                  " de ",
                  /* @__PURE__ */ jsx("span", { className: "cifra", children: vehiculos.length }),
                  " furgonetas cerradas",
                  totalPersonas > 0 && /* @__PURE__ */ jsxs(Fragment, { children: [
                    " · ",
                    /* @__PURE__ */ jsx("span", { className: "cifra", children: totalPersonas }),
                    " personas"
                  ] })
                ]
              }
            ),
            fecha !== HOY2 && /* @__PURE__ */ jsx(
              "button",
              {
                onClick: () => setFecha(HOY2),
                className: "text-[12px] font-medium mt-2",
                style: {
                  color: colors.primary
                },
                children: "← Volver a hoy"
              }
            )
          ] }),
          pendientes.length > 0 && /* @__PURE__ */ jsxs(
            "div",
            {
              className: "mb-4 flex items-center gap-2.5 flex-wrap py-3 px-4 rounded-xl bg-white border",
              style: {
                borderColor: colors.line
              },
              children: [
                /* @__PURE__ */ jsx(
                  "span",
                  {
                    className: "eyebrow",
                    style: {
                      color: colors.muted
                    },
                    children: "Sin registrar"
                  }
                ),
                pendientes.map((pendient) => /* @__PURE__ */ jsxs(
                  "span",
                  {
                    className: "flex items-center gap-1.5 text-[13px]",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      /* @__PURE__ */ jsx(StatusDot, { tone: "pendiente" }),
                      " ",
                      pendient.nombre
                    ]
                  },
                  pendient.id
                ))
              ]
            }
          ),
          cerradas.length === 0 ? /* @__PURE__ */ jsxs(Card, { className: "text-center py-14", children: [
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-[15px] font-medium",
                style: {
                  color: colors.navyDark
                },
                children: fecha === HOY2 ? "Todavía no hay partes de hoy" : "No hay partes registrados este día"
              }
            ),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-[13px] mt-1.5",
                style: {
                  color: colors.muted
                },
                children: fecha === HOY2 ? "Registra la primera furgoneta desde el botón de abajo." : "Prueba con otra fecha."
              }
            )
          ] }) : /* @__PURE__ */ jsx("div", { className: "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3 sm:gap-4 lg:gap-5", children: cerradas.map((cerrada) => /* @__PURE__ */ jsx(
            FurgonetaCard,
            {
              furgoneta: cerrada,
              roster: delDia[cerrada.id],
              personas
            },
            cerrada.id
          )) })
        ] }),
        /* @__PURE__ */ jsx(
          "div",
          {
            className: "fixed bottom-0 inset-x-0 z-20 px-4 sm:px-6 lg:px-8 pt-4",
            style: {
              paddingBottom: "calc(0.9rem + env(safe-area-inset-bottom, 0px))",
              background: `linear-gradient(to top, ${colors.appBg} 68%, ${hexToRgba(colors.appBg, 0)})`
            },
            children: /* @__PURE__ */ jsx("div", { className: "max-w-md sm:max-w-sm mx-auto", children: /* @__PURE__ */ jsx(
              Button,
              {
                variant: "primary",
                icon: /* @__PURE__ */ jsx(Plus, { className: "w-4 h-4" }),
                onClick: onAbrirRegistro,
                className: "shadow-raised",
                children: "Registrar furgoneta"
              }
            ) })
          }
        )
      ]
    }
  );
}
function JornadaModal({
  open,
  nombre,
  choferTomado,
  encargadoTomado,
  acompletar,
  onCancel,
  onConfirm
}) {
  const modo = acompletar ? "acompletar" : "alta";
  const [horas, setHoras] = useState("0");
  const [destajo, setDestajo] = useState("0");
  const [esChofer, setEsChofer] = useState(false);
  const [esEncargado, setEsEncargado] = useState(false);
  useEffect(() => {
    if (!open) return;
    setHoras(modo === "acompletar" ? "" : "0");
    setDestajo(modo === "acompletar" ? "" : "0");
    setEsChofer(false);
    setEsEncargado(false);
  }, [open, modo]);
  if (!open) return null;
  const editaHoras = modo === "alta" || acompletar.horas === 0, editaDestajo = modo === "alta" || acompletar.destajo === 0, puedeGuardar = modo === "alta" ? parseFloat(horas) > 0 || parseFloat(destajo) > 0 : editaHoras ? parseFloat(horas) > 0 : parseFloat(destajo) > 0;
  return /* @__PURE__ */ jsx(
    "div",
    {
      className: "fixed inset-0 z-[95] flex items-end sm:items-center justify-center sm:p-5",
      style: {
        background: "rgba(28,38,33,0.5)"
      },
      onClick: onCancel,
      children: /* @__PURE__ */ jsxs(
        "div",
        {
          className: "bg-white rounded-t-2xl sm:rounded-xl px-5 pb-6 pt-3 sm:pt-5 shadow-sheet w-full sm:max-w-sm",
          onClick: (u) => u.stopPropagation(),
          style: {
            animation: "slideUp 220ms cubic-bezier(0.16,1,0.3,1)"
          },
          children: [
            /* @__PURE__ */ jsx(
              "div",
              {
                className: "w-9 h-1 rounded-full mx-auto mb-4 sm:hidden",
                style: {
                  background: colors.line
                }
              }
            ),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "eyebrow",
                style: {
                  color: colors.muted
                },
                children: modo === "acompletar" ? "Acompletar jornada de" : "Jornada de"
              }
            ),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-lg font-semibold truncate mt-0.5 mb-4",
                style: {
                  color: colors.navyDark
                },
                children: nombre
              }
            ),
            modo === "alta" && /* @__PURE__ */ jsxs(
              "button",
              {
                type: "button",
                role: "switch",
                "aria-checked": esChofer,
                onClick: () => !choferTomado && setEsChofer((v) => !v),
                disabled: choferTomado,
                className: "w-full rounded-xl p-3 flex items-center gap-2.5 mb-4 transition-all active:scale-[0.98] disabled:opacity-40 disabled:cursor-not-allowed",
                style: {
                  border: `1px solid ${esChofer ? colors.navyDark : colors.line}`,
                  background: esChofer ? colors.navyDark : "#fff"
                },
                children: [
                  /* @__PURE__ */ jsx(CodeBadge, { code: "C", size: 20 }),
                  /* @__PURE__ */ jsxs("span", { className: "flex-1 text-left", children: [
                    /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "block text-[13px] font-semibold",
                        style: { color: esChofer ? "#fff" : colors.navyDark },
                        children: choferTomado ? "Chofer ya asignado" : "Conduce la furgoneta"
                      }
                    ),
                    !choferTomado && /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "block text-[11px] mt-0.5",
                        style: {
                          color: esChofer ? "rgba(255,255,255,0.7)" : colors.muted
                        },
                        children: esChofer ? "Sí · cobra tarifa de chofer" : "No · toca para marcarlo"
                      }
                    )
                  ] }),
                  esChofer && /* @__PURE__ */ jsx(
                    Check,
                    {
                      className: "w-4 h-4 flex-shrink-0",
                      style: { color: "#fff" }
                    }
                  )
                ]
              }
            ),
            modo === "alta" && /* @__PURE__ */ jsxs(
              "button",
              {
                type: "button",
                role: "switch",
                "aria-checked": esEncargado,
                onClick: () => !encargadoTomado && setEsEncargado((v) => !v),
                disabled: encargadoTomado,
                className: "w-full rounded-xl p-3 flex items-center gap-2.5 mb-4 transition-all active:scale-[0.98] disabled:opacity-40 disabled:cursor-not-allowed",
                style: {
                  border: `1px solid ${esEncargado ? colors.navyDark : colors.line}`,
                  background: esEncargado ? colors.navyDark : "#fff"
                },
                children: [
                  /* @__PURE__ */ jsx(CodeBadge, { code: "E", size: 20 }),
                  /* @__PURE__ */ jsxs("span", { className: "flex-1 text-left", children: [
                    /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "block text-[13px] font-semibold",
                        style: { color: esEncargado ? "#fff" : colors.navyDark },
                        children: encargadoTomado ? "Encargado ya asignado" : "Va de encargado"
                      }
                    ),
                    !encargadoTomado && /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "block text-[11px] mt-0.5",
                        style: {
                          color: esEncargado ? "rgba(255,255,255,0.7)" : colors.muted
                        },
                        children: esEncargado ? "Sí · lleva el equipo" : "Opcional · toca para marcarlo"
                      }
                    )
                  ] }),
                  esEncargado && /* @__PURE__ */ jsx(
                    Check,
                    {
                      className: "w-4 h-4 flex-shrink-0",
                      style: { color: "#fff" }
                    }
                  )
                ]
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
              editaHoras ? /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Horas",
                  type: "number",
                  min: "0",
                  inputMode: "decimal",
                  value: horas,
                  onChange: (u) => setHoras(u.target.value),
                  className: "cifra",
                  autoFocus: modo === "acompletar"
                }
              ) : /* @__PURE__ */ jsx(Fijo, { label: "Horas", valor: `${acompletar.horas}h` }),
              editaDestajo ? /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Destajo €",
                  type: "number",
                  min: "0",
                  inputMode: "decimal",
                  value: destajo,
                  onChange: (u) => setDestajo(u.target.value),
                  className: "cifra",
                  autoFocus: modo === "acompletar" && !editaHoras
                }
              ) : /* @__PURE__ */ jsx(Fijo, { label: "Destajo €", valor: `€${acompletar.destajo}` })
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 mt-5", children: [
              /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onCancel, children: "Cancelar" }),
              /* @__PURE__ */ jsx(
                Button,
                {
                  variant: "primary",
                  disabled: !puedeGuardar,
                  onClick: () => onConfirm(parseFloat(horas) || 0, parseFloat(destajo) || 0, [
                    ...esEncargado ? ["E"] : [],
                    ...esChofer ? ["C"] : []
                  ]),
                  children: modo === "acompletar" ? "Guardar" : "Añadir"
                }
              )
            ] })
          ]
        }
      )
    }
  );
}
function Fijo({ label, valor }) {
  return /* @__PURE__ */ jsxs("div", { children: [
    /* @__PURE__ */ jsx("span", { className: "eyebrow block mb-2", style: { color: colors.muted }, children: label }),
    /* @__PURE__ */ jsx(
      "div",
      {
        className: "w-full min-h-[46px] px-3.5 flex items-center rounded-lg text-sm cifra",
        style: { background: "#F5F6F4", color: colors.muted },
        children: valor
      }
    )
  ] });
}
function PersonaPicker({ personas, onPick, buscador = false }) {
  const [q, setQ] = useState(""), lista = useMemo(() => {
    if (!buscador) {
      return personas;
    }
    const o = normalizar(q).trim();
    return o ? personas.filter((persona) => normalizar(persona.nombre).includes(o)) : personas;
  }, [personas, q, buscador]);
  return personas.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: "No quedan personas disponibles." }) : /* @__PURE__ */ jsxs("div", { children: [
    buscador && /* @__PURE__ */ jsxs("div", { className: "relative mb-2", children: [
      /* @__PURE__ */ jsx(Search, { className: "w-4 h-4 text-gray-500 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" }),
      /* @__PURE__ */ jsx(
        "input",
        {
          value: q,
          onChange: (o) => setQ(o.target.value),
          placeholder: "Buscar persona por nombre",
          className: "w-full pl-9 pr-9 py-2.5 bg-gray-50 border border-gray-200 rounded-lg text-sm outline-none focus:ring-2 focus:ring-primary focus:border-transparent transition-all",
          style: {
            color: colors.navyDark
          }
        }
      ),
      q && /* @__PURE__ */ jsx(
        "button",
        {
          onClick: () => setQ(""),
          className: "absolute right-3 top-1/2 -translate-y-1/2 text-gray-500 hover:text-gray-600 active:scale-90 transition-transform",
          title: "Limpiar búsqueda",
          children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
        }
      )
    ] }),
    /* @__PURE__ */ jsx("div", { className: "space-y-1 max-h-60 overflow-y-auto", children: lista.length === 0 ? /* @__PURE__ */ jsxs("p", { className: "text-gray-500 text-xs text-center py-4", children: [
      "Nadie coincide con “",
      q,
      "”."
    ] }) : lista.map((o) => /* @__PURE__ */ jsxs(
      "button",
      {
        onClick: () => onPick(o.id),
        className: "w-full flex items-center gap-2.5 px-2 py-2 rounded-lg hover:bg-gray-50 text-left transition-colors",
        children: [
          /* @__PURE__ */ jsx(AvatarIcon, { icon: CircleUser, size: 26 }),
          /* @__PURE__ */ jsx(
            "span",
            {
              className: "flex-1 min-w-0 text-sm truncate",
              style: {
                color: colors.navyDark
              },
              children: o.nombre
            }
          )
        ]
      },
      o.id
    )) }),
    buscador && /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 text-center mt-2", children: [
      lista.length,
      " de ",
      personas.length,
      " disponibles"
    ] })
  ] });
}
function TemporalModal({ open, onCancel, onConfirm }) {
  const [nombre, setNombre] = useState(""), [horas, setHoras] = useState("0"), [destajo, setDestajo] = useState("0");
  useEffect(() => {
    open && (setNombre(""), setHoras("0"), setDestajo("0"));
  }, [open]);
  if (!open) {
    return null;
  }
  const valido = nombre.trim().length > 0 && ((parseFloat(horas) || 0) > 0 || (parseFloat(destajo) || 0) > 0);
  return /* @__PURE__ */ jsx(
    "div",
    {
      className: "fixed inset-0 z-[95] flex items-end sm:items-center justify-center sm:p-5",
      style: {
        background: "rgba(28,38,33,0.5)"
      },
      onClick: onCancel,
      children: /* @__PURE__ */ jsxs(
        "div",
        {
          className: "bg-white rounded-t-2xl sm:rounded-xl px-5 pb-6 pt-3 sm:pt-5 shadow-sheet w-full sm:max-w-sm",
          onClick: (u) => u.stopPropagation(),
          style: {
            animation: "slideUp 220ms cubic-bezier(0.16,1,0.3,1)"
          },
          children: [
            /* @__PURE__ */ jsx(
              "div",
              {
                className: "w-9 h-1 rounded-full mx-auto mb-4 sm:hidden",
                style: {
                  background: colors.line
                }
              }
            ),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "eyebrow",
                style: {
                  color: colors.muted
                },
                children: "Personal temporal"
              }
            ),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-lg font-semibold mt-0.5 mb-4",
                style: {
                  color: colors.navyDark
                },
                children: "Añadir temporal"
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
              /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Nombre",
                  type: "text",
                  value: nombre,
                  onChange: (u) => setNombre(u.target.value),
                  autoFocus: true
                }
              ),
              /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
                /* @__PURE__ */ jsx(
                  Input,
                  {
                    label: "Horas",
                    type: "number",
                    min: "0",
                    inputMode: "decimal",
                    value: horas,
                    onChange: (u) => setHoras(u.target.value),
                    className: "cifra"
                  }
                ),
                /* @__PURE__ */ jsx(
                  Input,
                  {
                    label: "Destajo €",
                    type: "number",
                    min: "0",
                    inputMode: "decimal",
                    value: destajo,
                    onChange: (u) => setDestajo(u.target.value),
                    className: "cifra"
                  }
                )
              ] })
            ] }),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "text-[11px] mt-3",
                style: {
                  color: colors.muted
                },
                children: "No aparecerá en el listado de la furgoneta, pero sí quedará registrado para Central."
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 mt-4", children: [
              /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onCancel, children: "Cancelar" }),
              /* @__PURE__ */ jsx(
                Button,
                {
                  variant: "primary",
                  disabled: !valido,
                  onClick: () => onConfirm(
                    nombre.trim(),
                    parseFloat(horas) || 0,
                    parseFloat(destajo) || 0
                  ),
                  children: "Añadir"
                }
              )
            ] })
          ]
        }
      )
    }
  );
}
function NuevoRegistroWizard({
  registrosCampo: registrosCampo2,
  vehiculos,
  personas,
  encargadoId,
  onFinalizar,
  onCompletar,
  onCancel
}) {
  const fechaInputRef = useRef(null);
  const [abiertoEn] = useState(hoy());
  const [fecha, setFecha] = useState(hoy()), [vehiculoId, setVehiculoId] = useState(null), [cerrado, setCerrado] = useState(false), [equipo, setEquipo] = useState([]), [pendiente, setPendiente] = useState(null), [enviado, setEnviado] = useState(false), [temporales, setTemporales] = useState([]), [modalTemporal, setModalTemporal] = useState(false), [error, setError] = useState(null), [enviando, setEnviando] = useState(false), [acompletando, setAcompletando] = useState(null), registrosDelDia = registrosCampo2[fecha] || {}, parteExistente = vehiculoId ? registrosDelDia[vehiculoId] : null, filasDelParte = parteExistente ? rosterToList(parteExistente).filter(
    (fila) => {
      var _a;
      return (_a = parteExistente.horasRoles) == null ? void 0 : _a[fila.id];
    }
  ) : [], ocupados = useMemo(() => {
    const z = /* @__PURE__ */ new Set();
    Object.values(registrosDelDia).forEach((valu) => {
      Object.keys(valu.horasRoles || {}).forEach((te) => z.add(te));
    });
    return z;
  }, [registrosDelDia]), yaEnEquipo = new Set(equipo.map((z) => z.id)), disponibles = personas.filter(
    (persona) => !ocupados.has(persona.id) && !yaEnEquipo.has(persona.id)
  ), encargado = equipo.find((z) => z.roles.includes("E")) || null, chofer = equipo.find((z) => z.roles.includes("C")) || null, rolesDe = (miembro) => miembro.roles;
  const elegirPersona = (z) => setPendiente({
    id: z
  }), confirmarJornada = (z, q, ie) => {
    setEquipo((te) => [
      ...te,
      {
        id: pendiente.id,
        horas: z,
        destajo: q,
        roles: ie
      }
    ]);
    setPendiente(null);
  }, quitarDelEquipo = (z) => setEquipo((q) => q.filter((te) => te.id !== z)), vehiculo = vehiculos.find((z) => z.id === vehiculoId), puedeEnviar = !!chofer, enviarParte = async () => {
    const hoyAhora = hoy();
    if (fecha === abiertoEn && abiertoEn !== hoyAhora) {
      setFecha(hoyAhora);
      window.alert(
        `Ha pasado la medianoche mientras rellenabas el parte. La fecha ha cambiado a ${formatFecha(hoyAhora)}. Revísala y vuelve a enviar.`
      );
      return;
    }
    const z = equipo.filter((te) => te.roles.length === 0).map((te) => ({
      id: te.id,
      horas: te.horas,
      destajo: te.destajo
    })), q = {};
    equipo.forEach((te) => {
      q[te.id] = {
        horas: te.horas,
        destajo: te.destajo
      };
    });
    setError(null);
    setEnviando(true);
    try {
      await onFinalizar(fecha, vehiculoId, {
        encargado: (encargado == null ? void 0 : encargado.id) ?? null,
        chofer: (chofer == null ? void 0 : chofer.id) ?? null,
        pasajeros: z,
        horasRoles: q,
        temporales: temporales.map((temporal) => ({
          nombre: temporal.nombre,
          horas: temporal.horas,
          destajo: temporal.destajo
        }))
      });
      setEnviado(true);
    } catch (te) {
      setError(te.message);
    } finally {
      setEnviando(false);
    }
  }, guardarAcompletado = async (z, q) => {
    if (enviando) return;
    setError(null);
    setEnviando(true);
    try {
      await onCompletar(fecha, vehiculoId, acompletando.id, z, q);
      setAcompletando(null);
    } catch (te) {
      setError(te.message);
      setAcompletando(null);
    } finally {
      setEnviando(false);
    }
  }, nombrePendiente = pendiente ? nombrePersona(personas, pendiente.id) : "";
  if (enviado) {
    const z = equipo.reduce((q, te) => q + (te.horas || 0), 0);
    return /* @__PURE__ */ jsxs("div", { className: "flex-1 flex flex-col items-center justify-center px-6 py-12 text-center", children: [
      /* @__PURE__ */ jsx(
        "div",
        {
          className: "w-14 h-14 rounded-xl flex items-center justify-center mb-4",
          style: {
            background: hexToRgba(colors.primary, 0.12)
          },
          children: /* @__PURE__ */ jsx(
            Check,
            {
              className: "w-7 h-7",
              style: {
                color: colors.primary
              },
              strokeWidth: 2.5
            }
          )
        }
      ),
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-lg font-semibold",
          style: {
            color: colors.navyDark
          },
          children: "Parte enviado"
        }
      ),
      /* @__PURE__ */ jsxs("p", { className: "text-[13px] text-gray-600 mt-1 mb-1", children: [
        vehiculo == null ? void 0 : vehiculo.nombre,
        " · ",
        formatFecha(fecha)
      ] }),
      /* @__PURE__ */ jsxs("p", { className: "text-[13px] text-gray-600 mb-7", children: [
        /* @__PURE__ */ jsx("span", { className: "cifra", children: equipo.length }),
        " personas · ",
        /* @__PURE__ */ jsx("span", { className: "cifra", children: z }),
        " horas"
      ] }),
      /* @__PURE__ */ jsx(Button, { variant: "dark", className: "max-w-xs", onClick: onCancel, children: "Volver al inicio" })
    ] });
  }
  const pasoAnterior = () => {
    paso === 2 ? (setVehiculoId(null), setEquipo([]), setCerrado(false)) : paso === 3 && setCerrado(false);
  }, paso = vehiculoId ? cerrado ? 3 : 2 : 1, pasos = ["Furgoneta", "Equipo", "Enviar"], totalHoras = equipo.reduce((z, q) => z + (q.horas || 0), 0), totalDestajo = equipo.reduce((z, q) => z + (q.destajo || 0), 0);
  return /* @__PURE__ */ jsxs("div", { className: "flex-1 overflow-y-auto px-4 sm:px-6 py-4 sm:py-6 space-y-3 max-w-md sm:max-w-xl mx-auto w-full", children: [
    !parteExistente && /* @__PURE__ */ jsx("div", { className: "flex items-end gap-2 pb-1", children: pasos.map((z, q) => {
      const te = q + 1, se = te < paso, Fe = te === paso;
      return /* @__PURE__ */ jsxs("div", { className: "flex-1", children: [
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "eyebrow mb-1.5 truncate",
            style: {
              color: Fe ? colors.navyDark : se ? colors.primary : colors.muted,
              opacity: Fe || se ? 1 : 0.6
            },
            children: z
          }
        ),
        /* @__PURE__ */ jsx(
          "div",
          {
            className: "h-1 rounded-full transition-colors",
            style: {
              background: se ? colors.primary : Fe ? colors.navyDark : colors.line
            }
          }
        )
      ] }, z);
    }) }),
    paso > 1 && /* @__PURE__ */ jsxs(
      "button",
      {
        onClick: pasoAnterior,
        className: "flex items-center gap-1 text-[12px] font-medium -mt-1",
        style: {
          color: colors.muted
        },
        children: [
          /* @__PURE__ */ jsx(ArrowLeft, { className: "w-3.5 h-3.5" }),
          parteExistente ? "Elegir otra furgoneta" : "Paso anterior"
        ]
      }
    ),
    error && /* @__PURE__ */ jsx(
      "p",
      {
        className: "text-[12px] rounded-lg px-3.5 py-2.5",
        style: {
          color: colors.danger,
          background: hexToRgba(colors.danger, 0.08)
        },
        children: error
      }
    ),
    /* @__PURE__ */ jsxs("div", { className: "relative", children: [
      /* @__PURE__ */ jsxs(
        Card,
        {
          className: "flex items-center gap-3 !py-4 cursor-pointer",
          onClick: () => {
            var _a, _b;
            return (_b = (_a = fechaInputRef.current) == null ? void 0 : _a.showPicker) == null ? void 0 : _b.call(_a);
          },
          children: [
            /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0", children: [
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "eyebrow",
                  style: {
                    color: colors.muted
                  },
                  children: "Día del parte"
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "font-semibold text-[15px] mt-0.5",
                  style: {
                    color: colors.navyDark
                  },
                  children: formatFecha(fecha)
                }
              )
            ] }),
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "text-[11px] flex-shrink-0",
                style: {
                  color: colors.muted
                },
                children: "Cambiar"
              }
            )
          ]
        }
      ),
      /* @__PURE__ */ jsx(
        "input",
        {
          ref: fechaInputRef,
          type: "date",
          value: fecha,
          max: hoy(),
          "aria-label": "Día del parte",
          onChange: (z) => {
            setFecha(z.target.value);
            setError(null);
            setVehiculoId(null);
            setEquipo([]);
            setCerrado(false);
            setTemporales([]);
          },
          className: "absolute w-px h-px opacity-0 pointer-events-none"
        }
      )
    ] }),
    !vehiculoId && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Elige tu furgoneta" }),
      /* @__PURE__ */ jsx("div", { className: "grid grid-cols-2 gap-2", children: vehiculos.map((z) => {
        const parte = registrosDelDia[z.id], mia = !!parte && parte.registradoPor === encargadoId, q = !!parte && !mia, te = vehiculoId === z.id;
        return /* @__PURE__ */ jsxs(
          "button",
          {
            disabled: q,
            onClick: () => {
              setVehiculoId(z.id);
              setEquipo([]);
              setCerrado(false);
              setTemporales([]);
              setError(null);
            },
            className: "rounded-xl p-3 text-left transition-all active:scale-[0.98] disabled:cursor-not-allowed min-h-[76px] relative",
            style: q ? {
              border: `1px solid ${colors.line}`,
              background: "#F8F8F6"
            } : te ? {
              border: `1px solid ${colors.primary}`,
              background: "#fff"
            } : {
              border: `1px solid ${colors.line}`,
              background: "#fff"
            },
            children: [
              te && /* @__PURE__ */ jsx(
                "span",
                {
                  className: "absolute top-2.5 right-2.5 w-5 h-5 rounded-full flex items-center justify-center",
                  style: {
                    background: colors.primary
                  },
                  children: /* @__PURE__ */ jsx(Check, { className: "w-3 h-3 text-white", strokeWidth: 3 })
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-[15px] font-semibold",
                  style: {
                    color: q ? colors.muted : colors.navyDark
                  },
                  children: z.nombre
                }
              ),
              /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 mt-0.5", children: [
                /* @__PURE__ */ jsx("span", { className: "cifra", children: z.plazas }),
                " plazas"
              ] }),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-[11px] font-medium mt-1.5",
                  style: {
                    color: q ? colors.muted : colors.primary
                  },
                  children: q ? `Registrada por ${nombrePersona(personas, parte.registradoPor)}` : mia ? "Acompletar jornada" : "Libre"
                }
              )
            ]
          },
          z.id
        );
      }) })
    ] }),
    parteExistente && /* @__PURE__ */ jsxs(Card, { className: "!p-0 overflow-hidden", children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-baseline gap-2 px-5 pt-4 pb-1", children: [
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-[17px] font-semibold tracking-tight flex-1 truncate",
            style: {
              color: colors.navyDark
            },
            children: vehiculo == null ? void 0 : vehiculo.nombre
          }
        ),
        /* @__PURE__ */ jsxs(
          "span",
          {
            className: "text-[11px]",
            style: {
              color: colors.muted
            },
            children: [
              /* @__PURE__ */ jsx("span", { className: "cifra", children: filasDelParte.length }),
              " a bordo"
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "px-5 pb-3 text-[12px]",
          style: {
            color: colors.muted
          },
          children: "Este parte ya está enviado. No se puede rehacer: solo rellenar las horas o el destajo que se quedaron en cero."
        }
      ),
      /* @__PURE__ */ jsx(
        "div",
        {
          className: "px-5 divide-y",
          style: {
            borderColor: colors.line
          },
          children: filasDelParte.map((fila) => {
            const falta = (fila.horas ?? 0) === 0 || (fila.destajo ?? 0) === 0;
            return /* @__PURE__ */ jsxs(
              "button",
              {
                disabled: !falta,
                onClick: () => setAcompletando({
                  id: fila.id,
                  horas: fila.horas ?? 0,
                  destajo: fila.destajo ?? 0
                }),
                className: "w-full flex items-center gap-2 py-2.5 text-left disabled:cursor-default",
                children: [
                  /* @__PURE__ */ jsxs("span", { className: "min-w-0 flex-1 flex items-center gap-1.5", children: [
                    /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "text-sm truncate",
                        style: {
                          color: falta ? colors.navyDark : colors.muted
                        },
                        children: nombrePersona(personas, fila.id)
                      }
                    ),
                    /* @__PURE__ */ jsx(CodeBadges, { codes: fila.roles, size: 15 })
                  ] }),
                  /* @__PURE__ */ jsxs(Num, { className: "w-14 text-right", children: [
                    fila.horas ?? 0,
                    "h · €",
                    fila.destajo ?? 0
                  ] }),
                  /* @__PURE__ */ jsx(
                    "span",
                    {
                      className: "text-[11px] font-medium flex-shrink-0 w-16 text-right",
                      style: {
                        color: falta ? colors.primary : colors.muted
                      },
                      children: falta ? "Acompletar" : "Completa"
                    }
                  )
                ]
              },
              fila.id
            );
          })
        }
      )
    ] }),
    vehiculoId && !cerrado && !parteExistente && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Agregar personal" }),
      /* @__PURE__ */ jsx(
        PersonaPicker,
        {
          personas: disponibles,
          buscador: true,
          onPick: elegirPersona
        }
      ),
      /* @__PURE__ */ jsx(
        "button",
        {
          type: "button",
          onClick: () => setModalTemporal(true),
          className: "text-[12px] font-medium mt-2.5 flex items-center gap-1",
          style: {
            color: colors.primary
          },
          children: "+ Agregar temporal"
        }
      ),
      temporales.length > 0 && /* @__PURE__ */ jsx("div", { className: "mt-2.5 space-y-1.5", children: temporales.map((temporal) => /* @__PURE__ */ jsxs(
        "div",
        {
          className: "flex items-center gap-2 rounded-lg px-3 py-2",
          style: {
            background: "#F5F6F4"
          },
          children: [
            /* @__PURE__ */ jsxs(
              "span",
              {
                className: "flex-1 min-w-0 text-[13px] truncate",
                style: {
                  color: colors.navyDark
                },
                children: [
                  temporal.nombre,
                  " ",
                  /* @__PURE__ */ jsx(
                    "span",
                    {
                      className: "text-[11px]",
                      style: {
                        color: colors.muted
                      },
                      children: "· temporal"
                    }
                  )
                ]
              }
            ),
            /* @__PURE__ */ jsxs(
              "span",
              {
                className: "text-[12px] cifra",
                style: {
                  color: colors.muted
                },
                children: [
                  temporal.horas,
                  "h · €",
                  temporal.destajo
                ]
              }
            ),
            /* @__PURE__ */ jsx(
              "button",
              {
                onClick: () => setTemporales(
                  (q) => q.filter((te) => te.id !== temporal.id)
                ),
                "aria-label": `Quitar a ${temporal.nombre}`,
                className: "w-7 h-7 flex items-center justify-center rounded-lg text-gray-400 hover:text-red-500",
                children: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" })
              }
            )
          ]
        },
        temporal.id
      )) }),
      equipo.length > 0 && !chofer && /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-[11px] mt-2",
          style: {
            color: colors.muted
          },
          children: "Falta asignar un chofer."
        }
      ),
      equipo.length > 0 && /* @__PURE__ */ jsx(
        Button,
        {
          variant: "outline",
          className: "mt-3",
          onClick: () => setCerrado(true),
          children: "Ya están todos"
        }
      )
    ] }),
    equipo.length > 0 && /* @__PURE__ */ jsxs(Card, { className: "!p-0 overflow-hidden", children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-baseline gap-2 px-5 pt-4 pb-3", children: [
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-[17px] font-semibold tracking-tight flex-1 truncate",
            style: {
              color: colors.navyDark
            },
            children: vehiculo == null ? void 0 : vehiculo.nombre
          }
        ),
        /* @__PURE__ */ jsxs(
          "span",
          {
            className: "text-[11px]",
            style: {
              color: colors.muted
            },
            children: [
              /* @__PURE__ */ jsx("span", { className: "cifra", children: equipo.length }),
              " a bordo"
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsx(
        "div",
        {
          className: "px-5 divide-y",
          style: {
            borderColor: colors.line
          },
          children: equipo.map((z) => /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 py-2.5", children: [
            /* @__PURE__ */ jsxs("span", { className: "min-w-0 flex-1 flex items-center gap-1.5", children: [
              /* @__PURE__ */ jsx(
                "span",
                {
                  className: "text-sm truncate",
                  style: {
                    color: colors.navyDark
                  },
                  children: nombrePersona(personas, z.id)
                }
              ),
              /* @__PURE__ */ jsx(CodeBadges, { codes: rolesDe(z), size: 15 })
            ] }),
            /* @__PURE__ */ jsxs(Num, { className: "w-14 text-right", children: [
              z.horas,
              "h · €",
              z.destajo
            ] }),
            /* @__PURE__ */ jsx(
              "button",
              {
                onClick: () => quitarDelEquipo(z.id),
                "aria-label": `Quitar a ${nombrePersona(personas, z.id)}`,
                className: "w-8 h-8 flex items-center justify-center rounded-lg text-gray-400 hover:text-red-500 hover:bg-red-50 active:scale-90 transition-all flex-shrink-0",
                children: /* @__PURE__ */ jsx(Trash2, { className: "w-4 h-4" })
              }
            )
          ] }, z.id))
        }
      ),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "flex items-center gap-2 px-5 py-3 border-t",
          style: {
            borderColor: colors.line
          },
          children: [
            /* @__PURE__ */ jsx(
              "span",
              {
                className: "eyebrow flex-1",
                style: {
                  color: colors.muted
                },
                children: "Total"
              }
            ),
            /* @__PURE__ */ jsxs(Num, { tone: "strong", className: "font-semibold", children: [
              totalHoras,
              "h · €",
              totalDestajo
            ] })
          ]
        }
      ),
      cerrado && /* @__PURE__ */ jsx(
        "button",
        {
          onClick: () => setCerrado(false),
          className: "w-full min-h-[44px] text-[13px] font-medium border-t transition-colors",
          style: {
            borderColor: colors.line,
            color: colors.primary
          },
          children: "+ Añadir otra persona"
        }
      )
    ] }),
    cerrado && /* @__PURE__ */ jsxs("div", { className: "pt-1", children: [
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          icon: /* @__PURE__ */ jsx(Send, { className: "w-4 h-4" }),
          onClick: enviarParte,
          disabled: !puedeEnviar || enviando,
          children: "Enviar parte"
        }
      ),
      puedeEnviar ? /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 text-center mt-2", children: [
        "Se guarda en el parte de ",
        vehiculo == null ? void 0 : vehiculo.nombre,
        " para ",
        formatFecha(fecha).toLowerCase(),
        "."
      ] }) : /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-[11px] text-center mt-2",
          style: {
            color: colors.danger
          },
          children: "Falta asignar un chofer antes de enviar."
        }
      )
    ] }),
    /* @__PURE__ */ jsx(
      JornadaModal,
      {
        open: !!pendiente,
        nombre: nombrePendiente,
        choferTomado: !!chofer,
        encargadoTomado: !!encargado,
        onCancel: () => setPendiente(null),
        onConfirm: confirmarJornada
      }
    ),
    /* @__PURE__ */ jsx(
      JornadaModal,
      {
        open: !!acompletando,
        nombre: acompletando ? nombrePersona(personas, acompletando.id) : "",
        acompletar: acompletando,
        onCancel: () => setAcompletando(null),
        onConfirm: guardarAcompletado
      }
    ),
    /* @__PURE__ */ jsx(
      TemporalModal,
      {
        open: modalTemporal,
        onCancel: () => setModalTemporal(false),
        onConfirm: (z, q, te) => {
          setTemporales((se) => [
            ...se,
            {
              id: idLocal(),
              nombre: z,
              horas: q,
              destajo: te
            }
          ]);
          setModalTemporal(false);
        }
      }
    )
  ] });
}
function PinLogin({ onOpenCentral }) {
  const { entrarConPin } = useAuth();
  const [pin, setPin] = useState("");
  const [shake, setShake] = useState(false);
  const [error, setError] = useState(null);
  const [comprobando, setComprobando] = useState(false);
  useEffect(() => {
    if (pin.length !== 4) return;
    let vivo = true;
    setComprobando(true);
    entrarConPin(pin).catch((e) => {
      if (!vivo) return;
      setError(e.message);
      setShake(true);
      setTimeout(() => {
        if (!vivo) return;
        setShake(false);
        setPin("");
      }, 420);
    }).finally(() => {
      if (vivo) setComprobando(false);
    });
    return () => {
      vivo = false;
    };
  }, [pin, entrarConPin]);
  const pulsar = (digito) => {
    if (comprobando || pin.length >= 4) return;
    setError(null);
    setPin((p) => p + digito);
  };
  const borrar = () => !comprobando && setPin((p) => p.slice(0, -1));
  return /* @__PURE__ */ jsxs(
    "div",
    {
      className: "min-h-screen flex flex-col items-center px-6 pt-20 pb-8",
      style: { background: colors.appBg },
      children: [
        /* @__PURE__ */ jsx(
          "h1",
          {
            className: "font-semibold tracking-[0.3em]",
            style: { color: colors.navyDark, fontSize: 15 },
            children: "ESTAJOS"
          }
        ),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-[13px] mt-3 text-center min-h-[18px] px-6",
            style: { color: error ? colors.danger : colors.muted },
            children: comprobando ? "Comprobando…" : error ?? "Introduce tu PIN de encargado"
          }
        ),
        /* @__PURE__ */ jsx(
          "div",
          {
            className: `flex gap-2.5 my-9 ${shake ? "animate-[shake_0.4s]" : ""}`,
            children: [0, 1, 2, 3].map((i) => /* @__PURE__ */ jsx(
              "div",
              {
                className: "w-2 h-2 rounded-full transition-all",
                style: {
                  background: i < pin.length ? colors.navyDark : colors.line
                }
              },
              i
            ))
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-3 gap-2 w-full max-w-[276px]", children: [
          ["1", "2", "3", "4", "5", "6", "7", "8", "9"].map((d) => /* @__PURE__ */ jsx(
            "button",
            {
              onClick: () => pulsar(d),
              disabled: comprobando,
              className: "aspect-square rounded-xl text-xl cifra bg-white border flex items-center justify-center active:scale-95 transition-all disabled:opacity-50",
              style: { borderColor: colors.line, color: colors.navyDark },
              children: d
            },
            d
          )),
          /* @__PURE__ */ jsx("div", {}),
          /* @__PURE__ */ jsx(
            "button",
            {
              onClick: () => pulsar("0"),
              disabled: comprobando,
              className: "aspect-square rounded-xl text-xl cifra bg-white border flex items-center justify-center active:scale-95 transition-all disabled:opacity-50",
              style: { borderColor: colors.line, color: colors.navyDark },
              children: "0"
            }
          ),
          /* @__PURE__ */ jsx(
            "button",
            {
              onClick: borrar,
              disabled: comprobando,
              "aria-label": "Borrar",
              className: "aspect-square rounded-xl flex items-center justify-center active:scale-95 transition-all",
              style: { color: pin.length ? colors.muted : "#CFD1CC" },
              children: /* @__PURE__ */ jsx(Delete, { className: "w-5 h-5" })
            }
          )
        ] }),
        /* @__PURE__ */ jsx("div", { className: "flex-1" }),
        /* @__PURE__ */ jsxs(
          "button",
          {
            onClick: onOpenCentral,
            className: "flex items-center gap-1.5 text-[13px] font-medium min-h-[44px] px-4 transition-colors",
            style: { color: colors.muted },
            children: [
              /* @__PURE__ */ jsx(ShieldCheck, { className: "w-4 h-4" }),
              "Acceso Central"
            ]
          }
        )
      ]
    }
  );
}
function SwitchEncargado({
  trabajador,
  actions: actions2,
  pinNuevo,
  setPinNuevo,
  ocupado,
  setOcupado
}) {
  const esEncargado = trabajador.es_encargado;
  const cambiar = async () => {
    var _a;
    if (ocupado) return;
    if (esEncargado) {
      const confirmado = window.confirm(
        `¿Quitar a ${trabajador.nombre} ${trabajador.apellido} el rol de encargado? Se anula su PIN y deja de poder entrar en Campo. Sus jornadas y su saldo no se tocan.`
      );
      if (!confirmado) return;
      setOcupado(true);
      try {
        await actions2.actualizarTrabajador(trabajador.id, {
          es_encargado: false
        });
        setPinNuevo(null);
      } catch {
      } finally {
        setOcupado(false);
      }
      return;
    }
    setOcupado(true);
    try {
      const generados = await actions2.generarPinesEncargado([trabajador.id]);
      setPinNuevo(((_a = generados == null ? void 0 : generados[0]) == null ? void 0 : _a.pin) ?? null);
    } catch {
    } finally {
      setOcupado(false);
    }
  };
  const rotar = async () => {
    var _a;
    if (ocupado) return;
    setOcupado(true);
    try {
      const generados = await actions2.generarPinesEncargado([trabajador.id]);
      setPinNuevo(((_a = generados == null ? void 0 : generados[0]) == null ? void 0 : _a.pin) ?? null);
    } catch {
    } finally {
      setOcupado(false);
    }
  };
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-3", children: [
      /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0", children: [
        /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500", children: "Rol" }),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-sm font-semibold",
            style: { color: colors.navyDark },
            children: esEncargado ? "Encargado de campo" : "Empleado"
          }
        ),
        /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mt-0.5", children: esEncargado ? "Puede entrar en Campo con su PIN y enviar partes." : "Al activarlo se le genera un PIN para entrar en Campo." })
      ] }),
      /* @__PURE__ */ jsx(
        "button",
        {
          type: "button",
          role: "switch",
          "aria-checked": esEncargado,
          "aria-label": esEncargado ? "Quitar rol de encargado" : "Hacer encargado",
          disabled: ocupado,
          onClick: cambiar,
          className: "w-[52px] h-[30px] rounded-full flex-shrink-0 p-[3px] transition-colors disabled:opacity-40",
          style: { background: esEncargado ? colors.primary : colors.line },
          children: /* @__PURE__ */ jsx(
            "span",
            {
              className: "block w-6 h-6 rounded-full bg-white shadow transition-transform",
              style: {
                transform: esEncargado ? "translateX(22px)" : "translateX(0)"
              }
            }
          )
        }
      )
    ] }),
    esEncargado && !pinNuevo && /* @__PURE__ */ jsx(
      Button,
      {
        variant: "outline",
        className: "mt-3",
        disabled: ocupado,
        onClick: rotar,
        children: "Generar un PIN nuevo"
      }
    ),
    pinNuevo && /* @__PURE__ */ jsxs(
      "div",
      {
        className: "mt-3 rounded-xl p-3",
        style: {
          background: hexToRgba(colors.primary, 0.08),
          border: `1px solid ${hexToRgba(colors.primary, 0.25)}`
        },
        children: [
          /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-600", children: "PIN generado" }),
          /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-600 -mt-0.5 mb-1", children: "Queda a la vista en Registros → PINs. Si hace falta otro, se genera y el anterior deja de valer." }),
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "text-2xl font-semibold tracking-widest cifra",
              style: { color: colors.navyDark },
              children: pinNuevo
            }
          ),
          /* @__PURE__ */ jsx(
            "button",
            {
              onClick: () => setPinNuevo(null),
              className: "text-gray-600 text-xs mt-1",
              children: "Ocultar"
            }
          )
        ]
      }
    )
  ] });
}
function FichaTrabajador({ id, state: state2, actions: actions2, onBack }) {
  var _a, _b;
  const { trabajadores, pagos } = state2, trabajador = trabajadores.find((T) => T.id === id), [editando, setEditando] = useState(false), [form, setForm] = useState(
    trabajador ? {
      ...trabajador
    } : {}
  ), [montoAdelanto, setMontoAdelanto] = useState(""), [fechaAdelanto, setFechaAdelanto] = useState(hoy), inicioCiclo = ((_b = (_a = state2.periodos) == null ? void 0 : _a[(trabajador == null ? void 0 : trabajador.payment_period) ?? "quincenal"]) == null ? void 0 : _b.inicio) || "", tarifaValida = parseFloat(form.tarifa_hora) > 0, [adelantoEditando, setAdelantoEditando] = useState(null), [valorAdelanto, setValorAdelanto] = useState(""), [confirmAdelanto, setConfirmAdelanto] = useState(null), [jornadaEditando, setJornadaEditando] = useState(null), [borradorJornada, setBorradorJornada] = useState({
    horas: "",
    destajo: ""
  }), [confirmBaja, setConfirmBaja] = useState(false), [tarifaOculta, setTarifaOculta] = useState(false), [pagoAbierto, setPagoAbierto] = useState(null), [pinNuevo, setPinNuevo] = useState(null), [cambiandoRol, setCambiandoRol] = useState(false);
  if (!trabajador) {
    return /* @__PURE__ */ jsx("div", { className: "px-4 sm:px-6 lg:px-8 pt-8 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto", children: /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-xs text-center py-4",
          style: {
            color: colors.danger
          },
          children: "Trabajador no encontrado."
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "outline",
          icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }),
          onClick: onBack,
          children: "Volver a registros"
        }
      )
    ] }) });
  }
  const pend = calcEmpleado(state2, id), saldo = saldoEmpleado(state2, id), pagosDelTrabajador = pagos.filter((pago) => pago.empleado_id === id), resumenBaja = {
    total_devengado: pend.totalDevengado,
    total_adelantos: pend.totalAdelantos,
    monto_neto: saldo
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(
      "button",
      {
        onClick: onBack,
        className: "flex items-center gap-2 text-gray-600 hover:text-gray-700 text-xs font-semibold",
        children: [
          /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }),
          " Volver a Registros"
        ]
      }
    ),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-start justify-between mb-4", children: [
        /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0", children: [
          /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 flex-wrap", children: [
            /* @__PURE__ */ jsxs(
              "h2",
              {
                className: "font-semibold text-base",
                style: {
                  color: colors.navyDark
                },
                children: [
                  trabajador.nombre,
                  " ",
                  trabajador.apellido
                ]
              }
            ),
            /* @__PURE__ */ jsx(
              CodeBadge,
              {
                code: trabajador.payment_period === "mensual" ? "M" : "Q"
              }
            )
          ] }),
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-xs mt-1", children: trabajador.telefono }),
          /* @__PURE__ */ jsxs("p", { className: "text-gray-500 text-[11px] mt-0.5", children: [
            "Cuenta: ",
            trabajador.cuenta || "sin registrar"
          ] }),
          trabajador.payment_period_pendiente && /* @__PURE__ */ jsxs(
            "p",
            {
              className: "text-[11px] mt-0.5",
              style: { color: colors.primary },
              children: [
                "Pasará a ",
                trabajador.payment_period_pendiente === "mensual" ? "mensual" : "quincenal",
                " en el próximo pago"
              ]
            }
          )
        ] }),
        /* @__PURE__ */ jsx(
          "button",
          {
            onClick: () => {
              setForm({
                ...trabajador
              });
              setEditando((T) => !T);
            },
            className: "ml-3 p-2 rounded-lg bg-gray-50 text-gray-600 hover:bg-gray-100",
            children: editando ? /* @__PURE__ */ jsx(X, { className: "w-4 h-4" }) : /* @__PURE__ */ jsx(Pen, { className: "w-4 h-4" })
          }
        )
      ] }),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "rounded-xl p-4 mb-4",
          style: {
            background: saldo >= 0 ? "linear-gradient(90deg,#F0F4F1,#F0F4F1)" : "linear-gradient(90deg,#FAF2F0,#FAF2F0)",
            border: `1px solid ${saldo >= 0 ? "#DFE8E2" : "#F2E1DD"}`
          },
          children: [
            /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500 mb-1", children: "Saldo neto" }),
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "font-semibold text-2xl",
                style: {
                  color: saldo >= 0 ? colors.primary : colors.danger
                },
                children: eur(saldo)
              }
            )
          ]
        }
      ),
      /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 text-center relative", children: [
        /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500 mb-1", children: "Tarifa/hora" }),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "font-semibold text-sm",
            style: {
              color: colors.navyDark
            },
            children: tarifaOculta ? "••••" : eur(trabajador.tarifa_hora)
          }
        ),
        /* @__PURE__ */ jsx(
          "button",
          {
            type: "button",
            "aria-label": tarifaOculta ? "Mostrar tarifa" : "Ocultar tarifa",
            onClick: () => setTarifaOculta((Yz) => !Yz),
            className: "absolute top-0 right-3 p-1.5 text-gray-400 hover:text-gray-600 active:scale-90",
            children: tarifaOculta ? /* @__PURE__ */ jsx(EyeOff, { className: "w-3.5 h-3.5" }) : /* @__PURE__ */ jsx(Eye, { className: "w-3.5 h-3.5" })
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsx(
      SwitchEncargado,
      {
        trabajador,
        actions: actions2,
        pinNuevo,
        setPinNuevo,
        ocupado: cambiandoRol,
        setOcupado: setCambiandoRol
      }
    ),
    editando && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Editar datos" }),
      /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Nombre",
            value: form.nombre,
            onChange: (T) => setForm({
              ...form,
              nombre: T.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Apellido",
            value: form.apellido,
            onChange: (T) => setForm({
              ...form,
              apellido: T.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Teléfono",
            value: form.telefono,
            onChange: (T) => setForm({
              ...form,
              telefono: T.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Cuenta bancaria",
            value: form.cuenta,
            onChange: (T) => setForm({
              ...form,
              cuenta: T.target.value
            })
          }
        ),
        /* @__PURE__ */ jsxs("div", { children: [
          /* @__PURE__ */ jsx("label", { className: "eyebrow text-gray-600", children: "Tipo de ciclo" }),
          /* @__PURE__ */ jsxs(
            "select",
            {
              value: form.payment_period,
              onChange: (T) => setForm({
                ...form,
                payment_period: T.target.value
              }),
              className: "w-full mt-1.5 px-4 py-3 bg-gray-50 border border-gray-200 rounded-lg text-sm outline-none focus:border-primary transition-colors",
              style: {
                color: colors.navyDark
              },
              children: [
                /* @__PURE__ */ jsx("option", { value: "mensual", children: "Mensual" }),
                /* @__PURE__ */ jsx("option", { value: "quincenal", children: "Quincenal" })
              ]
            }
          ),
          /* @__PURE__ */ jsx("p", { className: "mt-1.5 text-[11px] text-gray-500", children: "El cambio no se aplica ahora: entra en vigor con el próximo pago." })
        ] }),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Tarifa/hora (€)",
            type: "number",
            min: "0.01",
            step: "0.01",
            value: form.tarifa_hora,
            onChange: (T) => setForm({
              ...form,
              tarifa_hora: T.target.value
            })
          }
        ),
        !tarifaValida && /* @__PURE__ */ jsx("p", { className: "text-[11px]", style: { color: colors.danger }, children: "La tarifa por hora debe ser mayor a 0." }),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
          /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setEditando(false), children: "Cancelar" }),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "primary",
              disabled: !tarifaValida,
              onClick: () => {
                actions2.actualizarTrabajador(id, form);
                setEditando(false);
              },
              children: "Guardar"
            }
          )
        ] })
      ] })
    ] }),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: `Nómina Actual (${pend.jornadas.length})` }),
      pend.jornadas.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin jornadas." }) : /* @__PURE__ */ jsxs("div", { className: "space-y-1", children: [
        /* @__PURE__ */ jsx("div", { className: "grid grid-cols-6 gap-1 pb-2 border-b border-gray-100", children: ["Fecha", "Horas", "Destajo", "Tarifa", "Subtotal", ""].map(
          (T, XVar) => /* @__PURE__ */ jsx(
            "p",
            {
              className: "eyebrow text-gray-500 text-center first:text-left",
              children: T
            },
            XVar
          )
        ) }),
        pend.jornadas.map((jornada) => {
          const XVar = jornadaEditando === jornada.id, we = jornada.horas * jornada.tarifa + Number(jornada.destajo);
          return /* @__PURE__ */ jsxs(
            "div",
            {
              className: "grid grid-cols-6 gap-1 py-1.5 border-b border-gray-50 last:border-0 items-center",
              children: [
                /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-[11px] flex items-center gap-1.5",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      /* @__PURE__ */ jsx(DiaSemana$2, { fecha: jornada.fecha }),
                      jornada.fecha
                    ]
                  }
                ),
                XVar ? /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    min: "0",
                    autoFocus: true,
                    value: borradorJornada.horas,
                    onChange: (A) => setBorradorJornada({
                      ...borradorJornada,
                      horas: A.target.value
                    }),
                    className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-[11px] text-center"
                  }
                ) : /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      jornada.horas,
                      /* @__PURE__ */ jsx(Anadido, { valor: jornada.horas_central })
                    ]
                  }
                ),
                XVar ? /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    min: "0",
                    value: borradorJornada.destajo,
                    onChange: (A) => setBorradorJornada({
                      ...borradorJornada,
                      destajo: A.target.value
                    }),
                    className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-[11px] text-center"
                  }
                ) : /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      eur(jornada.destajo),
                      /* @__PURE__ */ jsx(Anadido, { valor: jornada.destajo_central })
                    ]
                  }
                ),
                /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-center text-gray-500", children: [
                  eur(jornada.tarifa),
                  "/h"
                ] }),
                /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-[11px] text-right font-semibold",
                    style: {
                      color: colors.navyDark
                    },
                    children: eur(we)
                  }
                ),
                XVar ? /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-end gap-1", children: [
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => {
                        actions2.editarJornada(jornada.id, {
                          horas: parseFloat(borradorJornada.horas) || 0,
                          destajo: parseFloat(borradorJornada.destajo) || 0
                        });
                        setJornadaEditando(null);
                      },
                      style: {
                        color: colors.primary
                      },
                      children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => setJornadaEditando(null),
                      className: "text-gray-500",
                      children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
                    }
                  )
                ] }) : /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => {
                      setJornadaEditando(jornada.id);
                      setBorradorJornada({
                        horas: String(jornada.horas),
                        destajo: String(jornada.destajo)
                      });
                    },
                    className: "flex justify-end text-gray-500 hover:text-gray-700",
                    children: /* @__PURE__ */ jsx(Pen, { className: "w-3.5 h-3.5" })
                  }
                )
              ]
            },
            jornada.id
          );
        })
      ] })
    ] }),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Dar adelanto" }),
      /* @__PURE__ */ jsxs("div", { className: "flex gap-2", children: [
        /* @__PURE__ */ jsx(
          Input,
          {
            type: "number",
            min: "0",
            placeholder: "Monto (€)",
            value: montoAdelanto,
            onChange: (T) => setMontoAdelanto(T.target.value),
            className: "flex-1"
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            type: "date",
            min: inicioCiclo || void 0,
            max: hoy(),
            value: fechaAdelanto,
            onChange: (T) => setFechaAdelanto(T.target.value),
            className: "flex-1"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "primary",
            className: "w-auto px-4",
            disabled: !montoAdelanto,
            onClick: () => {
              actions2.registrarAdelanto(
                id,
                parseFloat(montoAdelanto) || 0,
                fechaAdelanto
              );
              setMontoAdelanto("");
              setFechaAdelanto(hoy());
            },
            children: "DAR"
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsx(
      Accordion,
      {
        title: `Adelantos (${pend.adelantos.length})`,
        color: "gold",
        defaultOpen: pend.adelantos.length > 0,
        children: pend.adelantos.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin adelantos." }) : /* @__PURE__ */ jsx("div", { className: "space-y-2", children: pend.adelantos.map((adelanto) => /* @__PURE__ */ jsxs(
          "div",
          {
            className: "flex items-center justify-between py-2 border-b border-gray-50 last:border-0",
            children: [
              /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                /* @__PURE__ */ jsx(
                  TrendingDown,
                  {
                    className: "w-3 h-3",
                    style: {
                      color: colors.danger
                    }
                  }
                ),
                /* @__PURE__ */ jsx("p", { className: "text-xs text-gray-600", children: adelanto.fecha })
              ] }),
              adelantoEditando === adelanto.id ? /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1", children: [
                /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    min: "0",
                    autoFocus: true,
                    value: valorAdelanto,
                    onChange: (XVar) => setValorAdelanto(XVar.target.value),
                    className: "w-16 px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-xs text-right"
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => setConfirmAdelanto({
                      tipo: "editar",
                      id: adelanto.id,
                      monto: parseFloat(valorAdelanto) || 0
                    }),
                    style: {
                      color: colors.primary
                    },
                    children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => setAdelantoEditando(null),
                    className: "text-gray-500",
                    children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
                  }
                )
              ] }) : /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-xs font-semibold",
                    style: {
                      color: colors.danger
                    },
                    children: eur(adelanto.monto)
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => {
                      setAdelantoEditando(adelanto.id);
                      setValorAdelanto(String(adelanto.monto));
                    },
                    className: "text-gray-500 hover:text-gray-700",
                    children: /* @__PURE__ */ jsx(Pen, { className: "w-3.5 h-3.5" })
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => setConfirmAdelanto({
                      tipo: "eliminar",
                      id: adelanto.id
                    }),
                    className: "text-gray-500 hover:text-red-500",
                    children: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" })
                  }
                )
              ] })
            ]
          },
          adelanto.id
        )) })
      }
    ),
    /* @__PURE__ */ jsx(
      Accordion,
      {
        title: `Nóminas Anteriores (${pagosDelTrabajador.length})`,
        color: "green",
        children: pagosDelTrabajador.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin pagos registrados." }) : /* @__PURE__ */ jsx("div", { className: "space-y-2", children: pagosDelTrabajador.map((T) => /* @__PURE__ */ jsxs("div", { className: "border-b border-gray-50 last:border-0", children: [
          /* @__PURE__ */ jsxs(
            "button",
            {
              type: "button",
              onClick: () => setPagoAbierto((Ys) => Ys === T.id ? null : T.id),
              className: "w-full flex items-center justify-between py-2 text-left",
              children: [
                /* @__PURE__ */ jsxs("div", { children: [
                  /* @__PURE__ */ jsx(
                    "p",
                    {
                      className: "text-xs font-semibold",
                      style: {
                        color: colors.navyDark
                      },
                      children: T.created_at
                    }
                  ),
                  /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500", children: [
                    T.periodo_inicio,
                    " – ",
                    T.periodo_fin
                  ] })
                ] }),
                /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                  /* @__PURE__ */ jsx(
                    Wallet,
                    {
                      className: "w-3 h-3",
                      style: {
                        color: colors.primary
                      }
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "p",
                    {
                      className: "text-xs font-semibold",
                      style: {
                        color: colors.primary
                      },
                      children: eur(T.total_pagado)
                    }
                  ),
                  pagoAbierto === T.id ? /* @__PURE__ */ jsx(ChevronUp, { className: "w-3.5 h-3.5 text-gray-400" }) : /* @__PURE__ */ jsx(ChevronDown, { className: "w-3.5 h-3.5 text-gray-400" })
                ] })
              ]
            }
          ),
          pagoAbierto === T.id && /* @__PURE__ */ jsx("div", { className: "pb-3", children: !T.dias || T.dias.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-[11px] text-center py-3", children: "Sin detalle disponible para este pago." }) : /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-lg overflow-hidden", children: [
            /* @__PURE__ */ jsx("div", { className: "grid grid-cols-6 gap-1 bg-gray-50 p-2 eyebrow text-gray-600", children: [
              "Fecha",
              "Horas",
              "Destajo",
              "Tarifa",
              "Subtotal",
              ""
            ].map((XVar, H) => /* @__PURE__ */ jsx(
              "p",
              {
                className: "eyebrow text-gray-500 text-center first:text-left",
                children: XVar
              },
              H
            )) }),
            T.dias.map((XVar) => /* @__PURE__ */ jsxs(
              "div",
              {
                className: "grid grid-cols-6 gap-1 p-2 border-t border-gray-100 text-[11px] items-center",
                style: {
                  color: colors.navyDark
                },
                children: [
                  /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1.5", children: [
                    /* @__PURE__ */ jsx(DiaSemana$2, { fecha: XVar.fecha }),
                    XVar.fecha
                  ] }),
                  /* @__PURE__ */ jsxs("span", { className: "text-center", children: [
                    XVar.horas,
                    /* @__PURE__ */ jsx(Anadido, { valor: XVar.horas_central })
                  ] }),
                  /* @__PURE__ */ jsxs("span", { className: "text-center", children: [
                    "€",
                    XVar.destajo,
                    /* @__PURE__ */ jsx(Anadido, { valor: XVar.destajo_central })
                  ] }),
                  /* @__PURE__ */ jsxs("span", { className: "text-center text-gray-500", children: [
                    "€",
                    XVar.tarifa,
                    "/h"
                  ] }),
                  /* @__PURE__ */ jsxs("span", { className: "text-right font-semibold", children: [
                    "€",
                    (XVar.horas * XVar.tarifa + Number(XVar.destajo)).toFixed(2)
                  ] }),
                  /* @__PURE__ */ jsx("span", {})
                ]
              },
              XVar.id
            ))
          ] }) })
        ] }, T.id)) })
      }
    ),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Dar de baja" }),
      /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-[11px] mb-3", children: "Calcula lo que se le debe, liquida ese monto y retira al trabajador de forma permanente." }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "danger",
          icon: /* @__PURE__ */ jsx(UserX, { className: "w-4 h-4" }),
          onClick: () => setConfirmBaja(true),
          children: "Dar de baja"
        }
      )
    ] }),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: !!confirmAdelanto,
        title: (confirmAdelanto == null ? void 0 : confirmAdelanto.tipo) === "editar" ? "Confirmar edición" : "Confirmar eliminación",
        onClose: () => setConfirmAdelanto(null),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-sm", children: (confirmAdelanto == null ? void 0 : confirmAdelanto.tipo) === "editar" ? `¿Actualizar el monto de este adelanto a ${eur((confirmAdelanto == null ? void 0 : confirmAdelanto.monto) ?? 0)}?` : "¿Eliminar este adelanto? Esta acción no se puede deshacer." }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setConfirmAdelanto(null), children: "Cancelar" }),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "primary",
                onClick: () => {
                  confirmAdelanto.tipo === "editar" ? (actions2.editarAdelanto(
                    confirmAdelanto.id,
                    confirmAdelanto.monto
                  ), setAdelantoEditando(null)) : actions2.eliminarAdelanto(confirmAdelanto.id);
                  setConfirmAdelanto(null);
                },
                children: "Confirmar"
              }
            )
          ] })
        ] })
      }
    ),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: confirmBaja,
        title: "Confirmar baja",
        onClose: () => setConfirmBaja(false),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 space-y-1 text-xs", children: [
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Devengado" }),
              /* @__PURE__ */ jsx(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: colors.navyDark
                  },
                  children: eur(resumenBaja.total_devengado)
                }
              )
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Adelantos" }),
              /* @__PURE__ */ jsxs(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: colors.danger
                  },
                  children: [
                    "−",
                    eur(resumenBaja.total_adelantos)
                  ]
                }
              )
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between pt-1 border-t border-gray-200", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-700 font-semibold", children: "Neto a liquidar" }),
              /* @__PURE__ */ jsx(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: resumenBaja.monto_neto < 0 ? colors.danger : colors.primary
                  },
                  children: eur(resumenBaja.monto_neto)
                }
              )
            ] })
          ] }),
          /* @__PURE__ */ jsxs("p", { className: "text-gray-600 text-sm", children: [
            "¿Seguro que deseas dar de baja a ",
            /* @__PURE__ */ jsxs("strong", { children: [
              trabajador.nombre,
              " ",
              trabajador.apellido
            ] }),
            "?"
          ] }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setConfirmBaja(false), children: "Cancelar" }),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "danger",
                onClick: () => {
                  actions2.darDeBajaTrabajador(id);
                  onBack();
                },
                children: "SÍ, DAR DE BAJA"
              }
            )
          ] })
        ] })
      }
    )
  ] });
}
function DiaSemana$2({ fecha }) {
  const dia = diaSemana(fecha);
  if (!dia) return null;
  return /* @__PURE__ */ jsx(
    "span",
    {
      className: "eyebrow shrink-0 w-4 text-center",
      style: { color: dia.finde ? colors.danger : colors.muted },
      title: fecha,
      children: dia.letra
    }
  );
}
function DiaSemana$1({ fecha }) {
  const dia = diaSemana(fecha);
  if (!dia) return null;
  return /* @__PURE__ */ jsx(
    "span",
    {
      className: "eyebrow shrink-0 w-4 text-center",
      style: { color: dia.finde ? colors.danger : colors.muted },
      title: fecha,
      children: dia.letra
    }
  );
}
function FichaVehiculo({ id, state: state2, actions: actions2, onBack }) {
  var _a, _b;
  const vehiculo = state2.vehiculos.find((j) => j.id === id), [editando, setEditando] = useState(false), [form, setForm] = useState(
    vehiculo ? {
      ...vehiculo
    } : {}
  ), [nuevoAdelanto, setNuevoAdelanto] = useState({
    concepto: "",
    monto: ""
  }), inicioCiclo = ((_b = (_a = state2.periodos) == null ? void 0 : _a.quincenal) == null ? void 0 : _b.inicio) || "", tarifaValida = parseFloat(form.tarifa_plaza) > 0, [accionAdelanto, setAccionAdelanto] = useState(null), [plazasEditando, setPlazasEditando] = useState(null), [valorPlazas, setValorPlazas] = useState(""), [confirmBaja, setConfirmBaja] = useState(false), [avisoBaja, setAvisoBaja] = useState(null), [confirmPago, setConfirmPago] = useState(false), [tarifaOculta, setTarifaOculta] = useState(false), [pagoAbierto, setPagoAbierto] = useState(null);
  if (!vehiculo) {
    return /* @__PURE__ */ jsx("div", { className: "px-4 sm:px-6 lg:px-8 pt-8 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto", children: /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-xs text-center mb-4",
          style: {
            color: colors.danger
          },
          children: "Vehículo no encontrado."
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "outline",
          icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }),
          onClick: onBack,
          children: "Volver a vehículos"
        }
      )
    ] }) });
  }
  const calc = calcVehiculo(state2, id), pagosDelVehiculo = state2.pagosVehiculo.filter((j) => j.vehiculo_id === id);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 mb-4", children: [
        /* @__PURE__ */ jsx(
          "button",
          {
            onClick: onBack,
            className: "text-gray-600 hover:text-gray-700",
            children: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" })
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "flex-1", children: [
          /* @__PURE__ */ jsx(
            "h1",
            {
              className: "font-semibold text-sm",
              style: {
                color: colors.navyDark
              },
              children: vehiculo.nombre
            }
          ),
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-[11px]", children: vehiculo.matricula ?? "—" })
        ] }),
        /* @__PURE__ */ jsx(
          "button",
          {
            onClick: () => {
              setForm({
                ...vehiculo
              });
              setEditando((j) => !j);
            },
            className: "ml-3 p-2 rounded-lg bg-gray-50 text-gray-600 hover:bg-gray-100",
            children: editando ? /* @__PURE__ */ jsx(X, { className: "w-4 h-4" }) : /* @__PURE__ */ jsx(Pen, { className: "w-4 h-4" })
          }
        )
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 text-center relative", children: [
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-[11px] uppercase", children: "Tarifa/Plaza" }),
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "font-semibold",
              style: {
                color: colors.navyDark
              },
              children: tarifaOculta ? "••••" : `€${vehiculo.tarifa_plaza}`
            }
          ),
          /* @__PURE__ */ jsx(
            "button",
            {
              type: "button",
              "aria-label": tarifaOculta ? "Mostrar tarifa" : "Ocultar tarifa",
              onClick: () => setTarifaOculta((Yz) => !Yz),
              className: "absolute top-0 right-3 p-1.5 text-gray-400 hover:text-gray-600 active:scale-90",
              children: tarifaOculta ? /* @__PURE__ */ jsx(EyeOff, { className: "w-3.5 h-3.5" }) : /* @__PURE__ */ jsx(Eye, { className: "w-3.5 h-3.5" })
            }
          )
        ] }),
        /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 text-center", children: [
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-[11px] uppercase", children: "Tipo de Ciclo" }),
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "font-semibold text-xs",
              style: {
                color: colors.navyDark
              },
              children: "Quincenal"
            }
          )
        ] })
      ] })
    ] }),
    editando && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Editar datos" }),
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3 -mt-2", children: "Los cambios aplican a futuras jornadas; el histórico ya registrado no se altera." }),
      /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Nombre",
            value: form.nombre,
            onChange: (j) => setForm({
              ...form,
              nombre: j.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Matrícula",
            value: form.matricula ?? "",
            onChange: (j) => setForm({
              ...form,
              matricula: j.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Plazas totales",
            type: "number",
            min: "0",
            value: form.plazas_totales,
            onChange: (j) => setForm({
              ...form,
              plazas_totales: j.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Tarifa por plaza (€)",
            type: "number",
            min: "0.01",
            step: "0.01",
            value: form.tarifa_plaza,
            onChange: (j) => setForm({
              ...form,
              tarifa_plaza: j.target.value
            })
          }
        ),
        !tarifaValida && /* @__PURE__ */ jsx("p", { className: "text-[11px]", style: { color: colors.danger }, children: "La tarifa por plaza debe ser mayor a 0." }),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Propietario",
            value: form.propietario ?? "",
            onChange: (j) => setForm({
              ...form,
              propietario: j.target.value
            })
          }
        ),
        /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500", children: "Tipo de ciclo: Quincenal (fijo, no editable)." }),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
          /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setEditando(false), children: "Cancelar" }),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "primary",
              disabled: !tarifaValida,
              onClick: () => {
                actions2.actualizarVehiculo(id, form);
                setEditando(false);
              },
              children: "Guardar"
            }
          )
        ] })
      ] })
    ] }),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: `Nómina Actual (${calc.dias.length})` }),
      calc.dias.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-8", children: "Sin registros para el período actual" }) : /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-xl overflow-hidden", children: [
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-4 gap-2 bg-gray-50 p-2 eyebrow text-gray-600", children: [
          /* @__PURE__ */ jsx("span", { children: "Fecha" }),
          /* @__PURE__ */ jsx("span", { children: "Plazas" }),
          /* @__PURE__ */ jsx("span", { className: "text-right", children: "Total" }),
          /* @__PURE__ */ jsx("span", {})
        ] }),
        calc.dias.map((dia) => /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-100 text-xs items-center",
            style: {
              color: colors.navyDark
            },
            children: [
              /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1.5", children: [
                /* @__PURE__ */ jsx(DiaSemana$1, { fecha: dia.fecha }),
                dia.fecha
              ] }),
              plazasEditando === dia.id ? /* @__PURE__ */ jsx(
                "input",
                {
                  type: "number",
                  min: "0",
                  autoFocus: true,
                  value: valorPlazas,
                  onChange: (F) => setValorPlazas(F.target.value),
                  className: "w-14 px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-xs"
                }
              ) : /* @__PURE__ */ jsx("span", { children: dia.plazas }),
              /* @__PURE__ */ jsxs("span", { className: "text-right font-semibold", children: [
                "€",
                (dia.plazas * dia.tarifa_aplicada).toFixed(2)
              ] }),
              plazasEditando === dia.id ? /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-end gap-1", children: [
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => {
                      actions2.editarPlazasDia(
                        dia.id,
                        parseInt(valorPlazas, 10) || 0
                      );
                      setPlazasEditando(null);
                    },
                    style: {
                      color: colors.primary
                    },
                    children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => setPlazasEditando(null),
                    className: "text-gray-500",
                    children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
                  }
                )
              ] }) : /* @__PURE__ */ jsx(
                "button",
                {
                  onClick: () => {
                    setPlazasEditando(dia.id);
                    setValorPlazas(String(dia.plazas));
                  },
                  className: "flex justify-end text-gray-500 hover:text-gray-700",
                  children: /* @__PURE__ */ jsx(Pen, { className: "w-3.5 h-3.5" })
                }
              )
            ]
          },
          dia.id
        )),
        /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-200 text-xs font-semibold",
            style: {
              background: hexToRgba(colors.primary, 0.08),
              color: colors.primary
            },
            children: [
              /* @__PURE__ */ jsx("span", { className: "col-span-2 text-right", children: "SUBTOTAL:" }),
              /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
                "€",
                calc.totalDevengado.toFixed(2)
              ] }),
              /* @__PURE__ */ jsx("span", {})
            ]
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsxs(
      Accordion,
      {
        title: `Adelantos (${calc.adelantos.length})`,
        color: "gold",
        defaultOpen: calc.adelantos.length > 0,
        children: [
          /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 space-y-3 mb-4", children: [
            /* @__PURE__ */ jsx(
              Input,
              {
                label: "Concepto (opcional)",
                placeholder: "Ej: reparación",
                value: nuevoAdelanto.concepto,
                onChange: (j) => setNuevoAdelanto({
                  ...nuevoAdelanto,
                  concepto: j.target.value
                })
              }
            ),
            /* @__PURE__ */ jsx(
              Input,
              {
                label: "Monto (€)",
                type: "number",
                min: "0",
                value: nuevoAdelanto.monto,
                onChange: (j) => setNuevoAdelanto({
                  ...nuevoAdelanto,
                  monto: j.target.value
                })
              }
            ),
            /* @__PURE__ */ jsx(
              Input,
              {
                label: "Fecha",
                type: "date",
                min: inicioCiclo || void 0,
                max: hoy(),
                value: nuevoAdelanto.fecha || hoy(),
                onChange: (j) => setNuevoAdelanto({
                  ...nuevoAdelanto,
                  fecha: j.target.value
                })
              }
            ),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "primary",
                icon: /* @__PURE__ */ jsx(Plus, { className: "w-4 h-4" }),
                disabled: !nuevoAdelanto.monto,
                onClick: () => {
                  actions2.registrarAdelantoVehiculo(
                    id,
                    nuevoAdelanto.concepto,
                    parseFloat(nuevoAdelanto.monto) || 0,
                    nuevoAdelanto.fecha || hoy()
                  );
                  setNuevoAdelanto({
                    concepto: "",
                    monto: "",
                    fecha: ""
                  });
                },
                children: "Añadir adelanto"
              }
            )
          ] }),
          calc.adelantos.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin adelantos." }) : /* @__PURE__ */ jsx("div", { className: "space-y-2", children: calc.adelantos.map((adelanto) => /* @__PURE__ */ jsxs(
            "div",
            {
              className: "flex items-center justify-between py-2 border-b border-gray-50 last:border-0",
              children: [
                /* @__PURE__ */ jsx("p", { className: "text-xs text-gray-600 truncate flex-1 pr-2", children: adelanto.concepto || "Adelanto" }),
                (accionAdelanto == null ? void 0 : accionAdelanto.id) === adelanto.id && (accionAdelanto == null ? void 0 : accionAdelanto.tipo) === "editando" ? /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1", children: [
                  /* @__PURE__ */ jsx(
                    "input",
                    {
                      type: "number",
                      min: "0",
                      autoFocus: true,
                      defaultValue: adelanto.monto,
                      onChange: (F) => accionAdelanto.monto = parseFloat(F.target.value) || 0,
                      className: "w-16 px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-xs text-right"
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => setAccionAdelanto({
                        tipo: "editar",
                        id: adelanto.id,
                        monto: accionAdelanto.monto ?? adelanto.monto
                      }),
                      style: {
                        color: colors.primary
                      },
                      children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => setAccionAdelanto(null),
                      className: "text-gray-500",
                      children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
                    }
                  )
                ] }) : /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                  /* @__PURE__ */ jsxs(
                    "p",
                    {
                      className: "text-xs font-semibold",
                      style: {
                        color: colors.danger
                      },
                      children: [
                        "€",
                        Number(adelanto.monto).toFixed(2)
                      ]
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => setAccionAdelanto({
                        tipo: "editando",
                        id: adelanto.id
                      }),
                      className: "text-gray-500 hover:text-gray-700",
                      children: /* @__PURE__ */ jsx(Pen, { className: "w-3.5 h-3.5" })
                    }
                  ),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => setAccionAdelanto({
                        tipo: "eliminar",
                        id: adelanto.id
                      }),
                      className: "text-gray-500 hover:text-red-500",
                      children: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" })
                    }
                  )
                ] })
              ]
            },
            adelanto.id
          )) })
        ]
      }
    ),
    /* @__PURE__ */ jsx(
      Accordion,
      {
        title: `Nóminas Anteriores (${pagosDelVehiculo.length})`,
        color: "gold",
        defaultOpen: pagosDelVehiculo.length > 0,
        children: pagosDelVehiculo.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin pagos liquidados todavía." }) : /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-xl overflow-hidden", children: [
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-4 gap-1 bg-gray-50 p-2 eyebrow text-gray-600", children: [
            /* @__PURE__ */ jsx("span", { children: "Período" }),
            /* @__PURE__ */ jsx("span", { className: "text-right", children: "Ganado" }),
            /* @__PURE__ */ jsx("span", { className: "text-right", children: "Adelantos" }),
            /* @__PURE__ */ jsx("span", { className: "text-right", children: "Pagado" })
          ] }),
          pagosDelVehiculo.map((j) => /* @__PURE__ */ jsxs("div", { className: "border-t border-gray-100", children: [
            /* @__PURE__ */ jsxs(
              "button",
              {
                type: "button",
                onClick: () => setPagoAbierto((Ys) => Ys === j.id ? null : j.id),
                className: "w-full grid grid-cols-4 gap-1 p-2 text-[11px] items-center text-left",
                style: {
                  color: colors.navyDark
                },
                children: [
                  /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1", children: [
                    pagoAbierto === j.id ? /* @__PURE__ */ jsx(ChevronUp, { className: "w-3 h-3 text-gray-400 shrink-0" }) : /* @__PURE__ */ jsx(ChevronDown, { className: "w-3 h-3 text-gray-400 shrink-0" }),
                    j.periodo_inicio,
                    " – ",
                    j.periodo_fin
                  ] }),
                  /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
                    "€",
                    Number(j.total_devengado).toFixed(2)
                  ] }),
                  /* @__PURE__ */ jsxs(
                    "span",
                    {
                      className: "text-right",
                      style: {
                        color: colors.danger
                      },
                      children: [
                        "−€",
                        Number(j.total_adelantos).toFixed(2)
                      ]
                    }
                  ),
                  /* @__PURE__ */ jsxs(
                    "span",
                    {
                      className: "text-right font-semibold",
                      style: {
                        color: colors.primary
                      },
                      children: [
                        "€",
                        Number(j.total_pagado).toFixed(2)
                      ]
                    }
                  )
                ]
              }
            ),
            pagoAbierto === j.id && /* @__PURE__ */ jsx("div", { className: "px-2 pb-2", children: !j.dias || j.dias.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-[11px] text-center py-3", children: "Sin detalle disponible para este pago." }) : /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-lg overflow-hidden", children: [
              /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-4 gap-2 bg-gray-50 p-2 eyebrow text-gray-600", children: [
                /* @__PURE__ */ jsx("span", { children: "Fecha" }),
                /* @__PURE__ */ jsx("span", { children: "Plazas" }),
                /* @__PURE__ */ jsx("span", { className: "text-right", children: "Total" }),
                /* @__PURE__ */ jsx("span", {})
              ] }),
              j.dias.map((XVar) => /* @__PURE__ */ jsxs(
                "div",
                {
                  className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-100 text-xs items-center",
                  style: {
                    color: colors.navyDark
                  },
                  children: [
                    /* @__PURE__ */ jsx("span", { children: XVar.fecha }),
                    /* @__PURE__ */ jsx("span", { children: XVar.plazas }),
                    /* @__PURE__ */ jsxs("span", { className: "text-right font-semibold", children: [
                      "€",
                      (XVar.plazas * XVar.tarifa_aplicada).toFixed(2)
                    ] }),
                    /* @__PURE__ */ jsx("span", {})
                  ]
                },
                XVar.id
              ))
            ] }) })
          ] }, j.id))
        ] })
      }
    ),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Dar de baja" }),
      /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-[11px] mb-3", children: "Calcula lo que se le debe, liquida ese monto y retira la furgoneta de forma permanente." }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "danger",
          icon: /* @__PURE__ */ jsx(UserX, { className: "w-4 h-4" }),
          onClick: () => setConfirmBaja(true),
          children: "Dar de baja"
        }
      )
    ] }),
    calc.totalPagar !== 0 && /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 space-y-1 text-xs", children: [
      /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
        /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Devengado" }),
        /* @__PURE__ */ jsxs(
          "span",
          {
            className: "font-semibold",
            style: {
              color: colors.navyDark
            },
            children: [
              "€",
              calc.totalDevengado.toFixed(2)
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
        /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Adelantos" }),
        /* @__PURE__ */ jsxs(
          "span",
          {
            className: "font-semibold",
            style: {
              color: colors.danger
            },
            children: [
              "−€",
              calc.totalAdelantos.toFixed(2)
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "flex justify-between pt-1 border-t border-gray-200", children: [
        /* @__PURE__ */ jsx("span", { className: "text-gray-700 font-semibold", children: "Neto a pagar" }),
        /* @__PURE__ */ jsxs(
          "span",
          {
            className: "font-semibold",
            style: {
              color: calc.totalPagar < 0 ? colors.danger : colors.primary
            },
            children: [
              "€",
              calc.totalPagar.toFixed(2)
            ]
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
      /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onBack, children: "Volver" }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          disabled: calc.dias.length === 0 && calc.adelantos.length === 0,
          onClick: () => setConfirmPago(true),
          children: "Pagar"
        }
      )
    ] }),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: !!accionAdelanto && (accionAdelanto.tipo === "editar" || accionAdelanto.tipo === "eliminar"),
        title: (accionAdelanto == null ? void 0 : accionAdelanto.tipo) === "editar" ? "Confirmar edición" : "Confirmar eliminación",
        onClose: () => setAccionAdelanto(null),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-sm", children: (accionAdelanto == null ? void 0 : accionAdelanto.tipo) === "editar" ? `¿Actualizar el monto a €${Number((accionAdelanto == null ? void 0 : accionAdelanto.monto) ?? 0).toFixed(2)}?` : "¿Eliminar este adelanto? Esta acción no se puede deshacer." }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setAccionAdelanto(null), children: "Cancelar" }),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "primary",
                onClick: () => {
                  accionAdelanto.tipo === "editar" ? actions2.editarAdelantoVehiculo(
                    accionAdelanto.id,
                    accionAdelanto.monto
                  ) : actions2.eliminarAdelantoVehiculo(accionAdelanto.id);
                  setAccionAdelanto(null);
                },
                children: "Confirmar"
              }
            )
          ] })
        ] })
      }
    ),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: confirmBaja,
        title: "Confirmar baja",
        onClose: () => setConfirmBaja(false),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsxs("p", { className: "text-gray-600 text-sm", children: [
            "¿Seguro que deseas dar de baja a ",
            /* @__PURE__ */ jsx("strong", { children: vehiculo.nombre }),
            "? Se liquidará lo que tenga pendiente y dejará de aparecer en las pantallas. Su histórico de pagos se conserva."
          ] }),
          avisoBaja && /* @__PURE__ */ jsx("p", { className: "text-sm", style: { color: colors.danger }, children: avisoBaja }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "outline",
                onClick: () => {
                  setConfirmBaja(false);
                  setAvisoBaja(null);
                },
                children: "Cancelar"
              }
            ),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "danger",
                onClick: async () => {
                  try {
                    await actions2.darDeBajaVehiculo(id, Boolean(avisoBaja));
                    onBack();
                  } catch (e) {
                    if (avisoBaja) throw e;
                    setAvisoBaja(
                      `${e.message}. Pulsa otra vez para darla de baja igualmente.`
                    );
                  }
                },
                children: avisoBaja ? "DAR DE BAJA IGUALMENTE" : "SÍ, DAR DE BAJA"
              }
            )
          ] })
        ] })
      }
    ),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: confirmPago,
        title: "Confirmar pago",
        onClose: () => setConfirmPago(false),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsxs("p", { className: "text-gray-600 text-sm", children: [
            "¿Liquidar el ciclo quincenal de ",
            /* @__PURE__ */ jsx("strong", { children: vehiculo.nombre }),
            "?"
          ] }),
          /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 space-y-1 text-xs", children: [
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Devengado" }),
              /* @__PURE__ */ jsxs(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: colors.navyDark
                  },
                  children: [
                    "€",
                    calc.totalDevengado.toFixed(2)
                  ]
                }
              )
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-600", children: "Adelantos" }),
              /* @__PURE__ */ jsxs(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: colors.danger
                  },
                  children: [
                    "−€",
                    calc.totalAdelantos.toFixed(2)
                  ]
                }
              )
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "flex justify-between pt-1 border-t border-gray-200", children: [
              /* @__PURE__ */ jsx("span", { className: "text-gray-700 font-semibold", children: "Neto a pagar" }),
              /* @__PURE__ */ jsxs(
                "span",
                {
                  className: "font-semibold",
                  style: {
                    color: colors.primary
                  },
                  children: [
                    "€",
                    calc.totalPagar.toFixed(2)
                  ]
                }
              )
            ] })
          ] }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setConfirmPago(false), children: "Cancelar" }),
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "primary",
                onClick: () => {
                  actions2.pagarVehiculo(id);
                  setConfirmPago(false);
                },
                children: "Confirmar pago"
              }
            )
          ] })
        ] })
      }
    )
  ] });
}
function ConfigChoferModal({ open, onClose, state: state2, actions: actions2 }) {
  const [umbral, setUmbral] = useState(String(state2.umbralChofer)), [plus, setPlus] = useState(String(state2.plusChofer)), [guardando, setGuardando] = useState(false), [error, setError] = useState(null), valido = parseFloat(umbral) >= 0 && parseFloat(plus) >= 0;
  useEffect(() => {
    if (open) {
      setUmbral(String(state2.umbralChofer));
      setPlus(String(state2.plusChofer));
      setError(null);
    }
  }, [open, state2.umbralChofer, state2.plusChofer]);
  const guardar = async () => {
    setGuardando(true);
    setError(null);
    try {
      await actions2.setReglaChofer(parseFloat(umbral), parseFloat(plus));
      onClose();
    } catch (err) {
      setError(err.message);
    } finally {
      setGuardando(false);
    }
  };
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Configurar chofer", onClose, children: /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
    /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500", children: [
      "Quien cobre ",
      /* @__PURE__ */ jsx("strong", { children: "menos" }),
      " del umbral por hora se lleva el plus entero el día que conduce. Quien ya cobre el umbral o más, no."
    ] }),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Umbral: hasta cuánto por hora se cobra el plus (€/h)",
        type: "number",
        min: "0",
        step: "0.01",
        value: umbral,
        onChange: (o) => setUmbral(o.target.value)
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Plus por conducir, al día (€)",
        type: "number",
        min: "0",
        step: "0.01",
        value: plus,
        onChange: (o) => setPlus(o.target.value)
      }
    ),
    !valido && /* @__PURE__ */ jsx("p", { className: "text-[11px]", style: { color: colors.danger }, children: "Los dos tienen que ser 0 o más." }),
    error && /* @__PURE__ */ jsx("p", { className: "text-[11px]", style: { color: colors.danger }, children: error }),
    /* @__PURE__ */ jsx(
      Button,
      {
        variant: "primary",
        disabled: !valido || guardando,
        onClick: guardar,
        children: guardando ? "Guardando…" : "Guardar"
      }
    ),
    /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center", children: "Se aplica a partir de ahora — el plus se congela al registrar la jornada y lo ya fichado no se reescribe. Con el plus a 0 la regla queda apagada." })
  ] }) });
}
const fechaCorta = (iso) => {
  const d = iso ? new Date(iso) : null;
  return d && !Number.isNaN(d.getTime()) ? d.toLocaleDateString("es-ES", { day: "numeric", month: "short" }) : null;
};
function GenerarPinesModal({ open, onClose, state: state2, actions: actions2 }) {
  const { trabajadores, pinesEncargado } = state2;
  const [q, setQ] = useState("");
  const [seleccion, setSeleccion] = useState(/* @__PURE__ */ new Set());
  const [generados, setGenerados] = useState(null);
  const [copiado, setCopiado] = useState(null);
  const [generando, setGenerando] = useState(false);
  const filtrados = useMemo(() => {
    const texto = q.trim().toLowerCase();
    return trabajadores.filter(
      (t) => !texto || `${t.nombre} ${t.apellido}`.toLowerCase().includes(texto)
    );
  }, [trabajadores, q]);
  const toggleSeleccion = (id) => setSeleccion((prev) => {
    const s = new Set(prev);
    s.has(id) ? s.delete(id) : s.add(id);
    return s;
  });
  const generar = async () => {
    const ids = [...seleccion];
    if (!ids.length) return;
    setGenerando(true);
    try {
      setGenerados(await actions2.generarPinesEncargado(ids));
      setSeleccion(/* @__PURE__ */ new Set());
    } catch {
    } finally {
      setGenerando(false);
    }
  };
  const copiar = (id, texto) => {
    var _a;
    try {
      (_a = navigator.clipboard) == null ? void 0 : _a.writeText(texto);
    } catch {
    }
    setCopiado(id);
    setTimeout(() => setCopiado(null), 1200);
  };
  const nombreDe = (id) => {
    const t = trabajadores.find((x) => x.id === id);
    return t ? `${t.nombre} ${t.apellido}` : "—";
  };
  const cerrar = () => {
    setQ("");
    setSeleccion(/* @__PURE__ */ new Set());
    setGenerados(null);
    onClose();
  };
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Generar PIN de encargados", onClose: cerrar, children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
    generados && /* @__PURE__ */ jsxs(
      "div",
      {
        className: "rounded-xl p-3 space-y-2",
        style: {
          background: hexToRgba(colors.gold, 0.1),
          border: `1px solid ${hexToRgba(colors.gold, 0.3)}`
        },
        children: [
          /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-600", children: "PIN generado" }),
          /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-600 -mt-1", children: "Queda a la vista en «PINs activos». Si hace falta otro, se genera y el anterior deja de valer." }),
          generados.map(({ empleado_id, pin }) => {
            const t = trabajadores.find((x) => x.id === empleado_id);
            return /* @__PURE__ */ jsxs(
              "div",
              {
                className: "flex items-center justify-between bg-white rounded-lg px-3 py-2",
                children: [
                  /* @__PURE__ */ jsxs("div", { className: "min-w-0", children: [
                    /* @__PURE__ */ jsxs(
                      "p",
                      {
                        className: "text-xs font-semibold truncate flex items-center gap-1.5",
                        style: { color: colors.navyDark },
                        children: [
                          nombreDe(empleado_id),
                          t && /* @__PURE__ */ jsx(
                            CodeBadge,
                            {
                              code: t.payment_period === "mensual" ? "M" : "Q",
                              size: 14
                            }
                          )
                        ]
                      }
                    ),
                    /* @__PURE__ */ jsx(
                      "p",
                      {
                        className: "text-lg font-semibold tracking-widest cifra",
                        style: { color: colors.navyDark },
                        children: pin
                      }
                    )
                  ] }),
                  /* @__PURE__ */ jsxs(
                    "button",
                    {
                      onClick: () => copiar(empleado_id, pin),
                      className: "flex items-center gap-1 text-xs font-semibold flex-shrink-0",
                      style: { color: colors.primary },
                      children: [
                        copiado === empleado_id ? /* @__PURE__ */ jsx(Check, { className: "w-4 h-4" }) : /* @__PURE__ */ jsx(Copy, { className: "w-4 h-4" }),
                        copiado === empleado_id ? "Copiado" : "Copiar"
                      ]
                    }
                  )
                ]
              },
              empleado_id
            );
          }),
          /* @__PURE__ */ jsx(
            "button",
            {
              onClick: () => setGenerados(null),
              className: "w-full text-gray-600 text-xs pt-1",
              children: "Generar más"
            }
          )
        ]
      }
    ),
    !generados && /* @__PURE__ */ jsxs(Fragment, { children: [
      /* @__PURE__ */ jsxs("div", { className: "relative", children: [
        /* @__PURE__ */ jsx(Search, { className: "w-4 h-4 text-gray-500 absolute left-3 top-1/2 -translate-y-1/2" }),
        /* @__PURE__ */ jsx(
          Input,
          {
            type: "text",
            placeholder: "Buscar en el padrón…",
            value: q,
            onChange: (e) => setQ(e.target.value),
            className: "!pl-9"
          }
        )
      ] }),
      filtrados.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-6", children: q ? "Sin coincidencias." : "No hay trabajadores en el padrón." }) : /* @__PURE__ */ jsx("div", { className: "border border-gray-200 rounded-xl overflow-hidden max-h-56 overflow-y-auto", children: filtrados.map((t, i) => {
        const yaTiene = pinesEncargado.some(
          (p) => p.empleado_id === t.id
        );
        return /* @__PURE__ */ jsxs(
          "label",
          {
            className: "grid grid-cols-[auto_1fr_auto] gap-2 p-2 border-t border-gray-100 first:border-t-0 items-center text-xs",
            style: {
              background: seleccion.has(t.id) ? hexToRgba(colors.primary, 0.08) : i % 2 ? "#F8F8F6" : "#fff"
            },
            children: [
              /* @__PURE__ */ jsx(
                "input",
                {
                  type: "checkbox",
                  checked: seleccion.has(t.id),
                  onChange: () => toggleSeleccion(t.id)
                }
              ),
              /* @__PURE__ */ jsxs(
                "span",
                {
                  className: "truncate flex items-center gap-1.5",
                  style: { color: colors.navyDark },
                  children: [
                    t.nombre,
                    " ",
                    t.apellido,
                    /* @__PURE__ */ jsx(
                      CodeBadge,
                      {
                        code: t.payment_period === "mensual" ? "M" : "Q",
                        size: 14
                      }
                    )
                  ]
                }
              ),
              yaTiene && /* @__PURE__ */ jsx(
                "span",
                {
                  className: "text-[11px] font-semibold",
                  style: { color: "#3C403E" },
                  children: "ya tiene PIN"
                }
              )
            ]
          },
          t.id
        );
      }) }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          icon: /* @__PURE__ */ jsx(KeyRound, { className: "w-4 h-4" }),
          disabled: seleccion.size === 0 || generando,
          onClick: generar,
          children: generando ? "GENERANDO…" : `GENERAR PIN (${seleccion.size})`
        }
      ),
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center -mt-1", children: "Generar un PIN nuevo anula el anterior de esa persona." })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3", children: [
      /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500 mb-2", children: "PINs activos" }),
      pinesEncargado.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: "No hay PINs activos." }) : /* @__PURE__ */ jsx("div", { className: "space-y-1", children: pinesEncargado.map((p) => {
        const t = trabajadores.find((x) => x.id === p.empleado_id);
        return /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-[1fr_auto_auto] gap-2 py-1.5 border-b border-gray-100 last:border-0 items-center",
            children: [
              /* @__PURE__ */ jsxs(
                "p",
                {
                  className: "text-[11px] font-semibold truncate flex items-center gap-1.5",
                  style: { color: colors.navyDark },
                  children: [
                    p.nombre ?? nombreDe(p.empleado_id),
                    t && /* @__PURE__ */ jsx(
                      CodeBadge,
                      {
                        code: t.payment_period === "mensual" ? "M" : "Q",
                        size: 14
                      }
                    )
                  ]
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-[11px] font-semibold tracking-widest cifra",
                  style: { color: colors.navyDark },
                  title: fechaCorta(p.expira_at) ? `Caduca el ${fechaCorta(p.expira_at)}` : "No caduca",
                  children: p.pin
                }
              ),
              /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                fechaCorta(p.expira_at) && /* @__PURE__ */ jsxs(
                  "span",
                  {
                    className: "text-[10px]",
                    style: { color: colors.muted },
                    children: [
                      "cad. ",
                      fechaCorta(p.expira_at)
                    ]
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => actions2.eliminarPinEncargado(p.empleado_id),
                    "aria-label": `Revocar el PIN de ${p.nombre ?? nombreDe(p.empleado_id)}`,
                    className: "text-gray-500 hover:text-red-500",
                    children: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" })
                  }
                )
              ] })
            ]
          },
          p.id
        );
      }) })
    ] })
  ] }) });
}
function NuevoTrabajadorModal({ open, onClose, actions: actions2 }) {
  const [form, setForm] = useState({
    nombre: "",
    apellido: "",
    telefono: "",
    cuenta: "",
    payment_period: "mensual",
    tarifa_hora: "0"
  }), campo = (i) => (c) => setForm({
    ...form,
    [i]: c.target.value
  }), guardar = () => {
    actions2.crearTrabajador({
      nombre: form.nombre.trim(),
      apellido: form.apellido.trim(),
      telefono: form.telefono.trim(),
      cuenta: form.cuenta.trim(),
      payment_period: form.payment_period,
      tarifa_hora: parseFloat(form.tarifa_hora) || 0
    });
    setForm({
      nombre: "",
      apellido: "",
      telefono: "",
      cuenta: "",
      payment_period: "mensual",
      tarifa_hora: "0"
    });
    onClose();
  };
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Nuevo Trabajador", onClose, children: /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
    /* @__PURE__ */ jsx(Input, { label: "Nombre", value: form.nombre, onChange: campo("nombre") }),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Apellido",
        value: form.apellido,
        onChange: campo("apellido")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Número (teléfono)",
        value: form.telefono,
        onChange: campo("telefono")
      }
    ),
    /* @__PURE__ */ jsxs("div", { children: [
      /* @__PURE__ */ jsx("label", { className: "eyebrow text-gray-600", children: "Ciclo *" }),
      /* @__PURE__ */ jsxs(
        "select",
        {
          value: form.payment_period,
          onChange: campo("payment_period"),
          className: "w-full mt-1.5 px-4 py-3 bg-gray-50 border border-gray-200 rounded-lg text-sm outline-none focus:border-primary transition-colors",
          style: {
            color: colors.navyDark
          },
          children: [
            /* @__PURE__ */ jsx("option", { value: "mensual", children: "Mensual" }),
            /* @__PURE__ */ jsx("option", { value: "quincenal", children: "Quincenal" })
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Cuenta bancaria",
        placeholder: "ES00 0000 0000 0000 0000",
        value: form.cuenta,
        onChange: campo("cuenta")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Pago por hora (€) *",
        type: "number",
        min: "0",
        value: form.tarifa_hora,
        onChange: campo("tarifa_hora")
      }
    ),
    /* @__PURE__ */ jsx(
      Button,
      {
        variant: "primary",
        disabled: !form.nombre || !form.apellido || !(parseFloat(form.tarifa_hora) > 0),
        onClick: guardar,
        children: "Guardar"
      }
    )
  ] }) });
}
function NuevoVehiculoModal({ open, onClose, onSave }) {
  const [form, setForm] = useState({
    nombre: "",
    matricula: "",
    plazas_totales: "",
    tarifa_plaza: ""
  }), campo = (i) => (c) => setForm({
    ...form,
    [i]: c.target.value
  }), tarifaValida = parseFloat(form.tarifa_plaza) > 0, guardar = () => {
    onSave({
      nombre: form.nombre.trim(),
      matricula: form.matricula.trim() || null,
      plazas_totales: parseInt(form.plazas_totales, 10) || 0,
      tarifa_plaza: parseFloat(form.tarifa_plaza) || 0
    });
    setForm({
      nombre: "",
      matricula: "",
      plazas_totales: "",
      tarifa_plaza: ""
    });
    onClose();
  };
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Nuevo Vehículo", onClose, children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Nombre *",
        value: form.nombre,
        onChange: campo("nombre")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Matrícula (opcional)",
        value: form.matricula,
        onChange: campo("matricula")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Plazas totales",
        type: "number",
        min: "0",
        value: form.plazas_totales,
        onChange: campo("plazas_totales")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Tarifa por plaza (€) *",
        type: "number",
        min: "0.01",
        step: "0.01",
        value: form.tarifa_plaza,
        onChange: campo("tarifa_plaza")
      }
    ),
    form.tarifa_plaza !== "" && !tarifaValida && /* @__PURE__ */ jsx("p", { className: "text-[11px] -mt-2", style: { color: colors.danger }, children: "Debe ser mayor a 0." }),
    /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 -mt-2", children: "Ciclo de pago: Quincenal (fijo, no editable)." }),
    /* @__PURE__ */ jsx(
      Button,
      {
        variant: "primary",
        disabled: !form.nombre || !tarifaValida,
        onClick: guardar,
        children: "Guardar"
      }
    )
  ] }) });
}
function TemporalesModal({ open, onClose, state: state2, actions: actions2 }) {
  const { temporales, tarifaTemporal } = state2, [tarifaDe, setTarifaDe] = useState(null), [tarifaValor, setTarifaValor] = useState(""), [editando, setEditando] = useState(false), [valor, setValor] = useState(String(tarifaTemporal)), [guardado, setGuardado] = useState(false), [dia, setDia] = useState(""), listado = useMemo(
    () => (temporales ?? []).filter((t) => !dia || t.fecha === dia).sort(
      (a, b) => String(b.fecha ?? "").localeCompare(String(a.fecha ?? ""))
    ),
    [temporales, dia]
  ), totalHoras = listado.reduce(
    (n, t) => n + Number(t.horas_trabajadas || 0),
    0
  ), totalDestajo = listado.reduce((n, t) => n + Number(t.destajo || 0), 0), valido = parseFloat(valor) > 0, guardar = () => {
    actions2.setTarifaTemporal(parseFloat(valor) || 0);
    setEditando(false);
    setGuardado(true);
    setTimeout(() => setGuardado(false), 1500);
  };
  return /* @__PURE__ */ jsxs(Sheet, { open, title: "Ver temporales", onClose, children: [
    /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3 mb-4", children: [
      guardado && /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-[11px] mb-2",
          style: {
            color: colors.primary
          },
          children: "Tarifa actualizada."
        }
      ),
      editando ? /* @__PURE__ */ jsxs("div", { className: "space-y-2", children: [
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Tarifa por hora (€)",
            type: "number",
            min: "0.01",
            step: "0.01",
            value: valor,
            onChange: (k) => setValor(k.target.value)
          }
        ),
        valor !== "" && !valido && /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-[11px]",
            style: {
              color: colors.danger
            },
            children: "Debe ser mayor a 0."
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2", children: [
          /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setEditando(false), children: "Cancelar" }),
          /* @__PURE__ */ jsx(Button, { variant: "primary", disabled: !valido, onClick: guardar, children: "Guardar" })
        ] })
      ] }) : /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-between", children: [
        /* @__PURE__ */ jsxs("div", { children: [
          /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500", children: "Tarifa de temporales" }),
          /* @__PURE__ */ jsxs(
            "p",
            {
              className: "text-sm font-semibold",
              style: {
                color: colors.navyDark
              },
              children: [
                "€",
                Number(tarifaTemporal || 0).toFixed(2),
                "/h"
              ]
            }
          )
        ] }),
        /* @__PURE__ */ jsx(
          "button",
          {
            onClick: () => {
              setValor(String(tarifaTemporal));
              setEditando(true);
            },
            className: "text-gray-500 hover:text-gray-700",
            children: /* @__PURE__ */ jsx(Settings, { className: "w-4 h-4" })
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-5 gap-1 pt-2 mt-1 border-t border-gray-200", children: [
          /* @__PURE__ */ jsx("p", { className: "eyebrow", style: { color: colors.muted }, children: dia ? "Ese día" : "Total" }),
          /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-center font-semibold cifra", children: [
            totalHoras,
            "h"
          ] }),
          /* @__PURE__ */ jsx("p", { className: "text-[11px] text-center font-semibold cifra", children: eur(totalDestajo) }),
          /* @__PURE__ */ jsx("p", {}),
          /* @__PURE__ */ jsx("p", {})
        ] })
      ] })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3", children: [
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3", children: "El listado es informativo — el encargado anota horas y destajo, el sistema no calcula ningún pago. Se conservan hasta que la limpieza de los 60 días se los lleva, o hasta que los elimines aquí." }),
      /* @__PURE__ */ jsxs("div", { className: "flex items-end gap-2 mb-3", children: [
        /* @__PURE__ */ jsx("div", { className: "flex-1", children: /* @__PURE__ */ jsx(
          Input,
          {
            label: "Día",
            type: "date",
            value: dia,
            max: hoy(),
            onChange: (e) => setDia(e.target.value)
          }
        ) }),
        dia && /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            className: "!w-auto px-3",
            onClick: () => setDia(""),
            children: "Todos"
          }
        )
      ] }),
      listado.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: dia ? "Sin temporales ese día." : "Sin temporales registrados." }) : /* @__PURE__ */ jsxs("div", { className: "space-y-1", children: [
        /* @__PURE__ */ jsx("div", { className: "grid grid-cols-5 gap-1 pb-2 border-b border-gray-100", children: ["Nombre", "Horas", "Destajo", "Tarifa", ""].map((k, N) => /* @__PURE__ */ jsx(
          "p",
          {
            className: "eyebrow text-gray-500 text-center first:text-left",
            children: k
          },
          N
        )) }),
        listado.map((temporal) => {
          var _a, _b;
          return /* @__PURE__ */ jsxs(
            "div",
            {
              className: "grid grid-cols-5 gap-1 py-1.5 border-b border-gray-50 last:border-0 items-center",
              children: [
                /* @__PURE__ */ jsxs("div", { className: "min-w-0", children: [
                  /* @__PURE__ */ jsx(
                    "p",
                    {
                      className: "text-[11px] font-semibold truncate",
                      style: {
                        color: colors.navyDark
                      },
                      children: temporal.nombre_completo
                    }
                  ),
                  temporal.fecha && /* @__PURE__ */ jsxs("p", { className: "text-[10px] text-gray-500 flex items-center gap-1", children: [
                    /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "eyebrow",
                        style: {
                          color: ((_a = diaSemana(temporal.fecha)) == null ? void 0 : _a.finde) ? colors.danger : colors.muted
                        },
                        children: (_b = diaSemana(temporal.fecha)) == null ? void 0 : _b.letra
                      }
                    ),
                    temporal.fecha
                  ] })
                ] }),
                /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      temporal.horas_trabajadas,
                      "h"
                    ]
                  }
                ),
                /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      "€",
                      Number(temporal.destajo).toFixed(2)
                    ]
                  }
                ),
                tarifaDe === temporal.id ? /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    min: "0",
                    step: "0.01",
                    autoFocus: true,
                    value: tarifaValor,
                    onChange: (k) => setTarifaValor(k.target.value),
                    onBlur: () => {
                      const n = parseFloat(tarifaValor);
                      if (n >= 0 && n !== temporal.tarifa_hora) {
                        actions2.editarTarifaTemporal(temporal.id, n);
                      }
                      setTarifaDe(null);
                    },
                    className: "text-[11px] text-center w-full border border-gray-200 rounded px-1 py-0.5"
                  }
                ) : /* @__PURE__ */ jsxs(
                  "button",
                  {
                    onClick: () => {
                      setTarifaDe(temporal.id);
                      setTarifaValor(String(temporal.tarifa_hora ?? 0));
                    },
                    className: "text-[11px] text-center underline decoration-dotted",
                    style: { color: colors.navyDark },
                    title: "Editar la tarifa de este temporal",
                    children: [
                      "€",
                      Number(temporal.tarifa_hora ?? 0).toFixed(2)
                    ]
                  }
                ),
                /* @__PURE__ */ jsx(
                  "button",
                  {
                    onClick: () => actions2.eliminarTemporal(temporal.id),
                    className: "flex justify-end text-gray-500 hover:text-red-500",
                    children: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" })
                  }
                )
              ]
            },
            temporal.id
          );
        })
      ] }),
      temporales.length > 0 && /* @__PURE__ */ jsx(
        Button,
        {
          variant: "danger",
          className: "mt-3",
          onClick: actions2.eliminarTodosLosTemporales,
          children: "Eliminar todos"
        }
      )
    ] })
  ] });
}
function ConfigTab({ actions: actions2 }) {
  const [pass, setPass] = useState("");
  const [pass2, setPass2] = useState("");
  const [error, setError] = useState(null);
  const [ok2, setOk] = useState(false);
  const [guardando, setGuardando] = useState(false);
  const guardar = async (e) => {
    e.preventDefault();
    setError(null);
    if (pass.length < 6)
      return setError("La contraseña debe tener al menos 6 caracteres.");
    if (pass !== pass2) return setError("Las contraseñas no coinciden.");
    setGuardando(true);
    try {
      await actions2.cambiarPassword(pass);
      setPass("");
      setPass2("");
      setOk(true);
      setTimeout(() => setOk(false), 2500);
    } catch (err) {
      setError(err.message);
    } finally {
      setGuardando(false);
    }
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-3 mb-4", children: [
        /* @__PURE__ */ jsx(
          "div",
          {
            className: "w-10 h-10 rounded-full flex items-center justify-center",
            style: {
              background: hexToRgba(colors.navyDark, 0.06)
            },
            children: /* @__PURE__ */ jsx(
              KeyRound,
              {
                className: "w-4 h-4",
                style: {
                  color: colors.navyDark
                }
              }
            )
          }
        ),
        /* @__PURE__ */ jsx(SectionTitle, { color: "green", className: "mb-0", children: "Cambiar contraseña" })
      ] }),
      error && /* @__PURE__ */ jsx("div", { className: "p-3 mb-3 border border-red-200 bg-red-50 rounded-xl", children: /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-xs font-medium text-center",
          style: {
            color: colors.danger
          },
          children: error
        }
      ) }),
      ok2 && /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-center gap-2 p-3 mb-3 border border-green-200 bg-green-50 rounded-xl", children: [
        /* @__PURE__ */ jsx(
          Check,
          {
            className: "w-4 h-4",
            style: {
              color: colors.primary
            }
          }
        ),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-xs font-semibold",
            style: {
              color: colors.primary
            },
            children: "Contraseña actualizada"
          }
        )
      ] }),
      /* @__PURE__ */ jsxs("form", { onSubmit: guardar, className: "space-y-3", children: [
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Nueva contraseña",
            type: "password",
            value: pass,
            onChange: (h) => setPass(h.target.value)
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Confirmar contraseña",
            type: "password",
            value: pass2,
            onChange: (h) => setPass2(h.target.value)
          }
        ),
        /* @__PURE__ */ jsx(Button, { variant: "dark", type: "submit", children: "Guardar contraseña" })
      ] })
    ] }),
    /* @__PURE__ */ jsx(PanicoCard, { actions: actions2 })
  ] });
}
function PanicoCard({ actions: actions2 }) {
  const [fase, setFase] = useState("idle");
  const [password, setPassword] = useState("");
  const [actual, setActual] = useState("");
  const [nueva, setNueva] = useState("");
  const [error, setError] = useState(null);
  const [ok2, setOk] = useState(false);
  const [ocupado, setOcupado] = useState(false);
  const activar = async (e) => {
    e.preventDefault();
    setError(null);
    setOcupado(true);
    try {
      await actions2.activarPanico(password);
      marcarCorte();
      window.location.reload();
    } catch (err) {
      setError(err.message);
      setOcupado(false);
    }
  };
  const cambiar = async (e) => {
    e.preventDefault();
    setError(null);
    if (nueva.length < 8)
      return setError("La nueva contraseña necesita al menos 8 caracteres.");
    setOcupado(true);
    try {
      await actions2.cambiarPasswordPanico(actual, nueva);
      setActual("");
      setNueva("");
      setFase("idle");
      setOk(true);
      setTimeout(() => setOk(false), 2500);
    } catch (err) {
      setError(err.message);
    } finally {
      setOcupado(false);
    }
  };
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-3 mb-4", children: [
      /* @__PURE__ */ jsx(
        "div",
        {
          className: "w-10 h-10 rounded-full flex items-center justify-center",
          style: { background: hexToRgba(colors.danger, 0.08) },
          children: /* @__PURE__ */ jsx(ShieldAlert, { className: "w-4 h-4", style: { color: colors.danger } })
        }
      ),
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", className: "mb-0", children: "Corte de emergencia" })
    ] }),
    /* @__PURE__ */ jsxs("p", { className: "text-[12px] mb-3", style: { color: colors.muted }, children: [
      "Desconecta la aplicación de la base de datos al instante, para todo el mundo. Úsalo si crees que alguien está accediendo a los datos sin permiso.",
      " ",
      /* @__PURE__ */ jsx("strong", { style: { color: colors.danger }, children: "No se puede deshacer desde aquí" }),
      ": para volver a abrir hay que ejecutar los permisos a mano en Supabase."
    ] }),
    error && /* @__PURE__ */ jsx("div", { className: "p-3 mb-3 border border-red-200 bg-red-50 rounded-xl", children: /* @__PURE__ */ jsx(
      "p",
      {
        className: "text-xs font-medium text-center",
        style: { color: colors.danger },
        children: error
      }
    ) }),
    ok2 && /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-center gap-2 p-3 mb-3 border border-green-200 bg-green-50 rounded-xl", children: [
      /* @__PURE__ */ jsx(Check, { className: "w-4 h-4", style: { color: colors.primary } }),
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "text-xs font-semibold",
          style: { color: colors.primary },
          children: "Contraseña de emergencia actualizada"
        }
      )
    ] }),
    fase === "idle" && /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
      /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setFase("cambiar"), children: "Cambiar contraseña" }),
      /* @__PURE__ */ jsx(Button, { variant: "danger", onClick: () => setFase("confirmar"), children: "Cortar acceso" })
    ] }),
    fase === "confirmar" && /* @__PURE__ */ jsxs("form", { onSubmit: activar, className: "space-y-3", children: [
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Contraseña de emergencia",
          type: "password",
          autoComplete: "off",
          value: password,
          onChange: (h) => setPassword(h.target.value)
        }
      ),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            type: "button",
            onClick: () => {
              setFase("idle");
              setPassword("");
              setError(null);
            },
            children: "Cancelar"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "danger",
            type: "submit",
            disabled: !password || ocupado,
            children: ocupado ? "Cortando…" : "Cortar ahora"
          }
        )
      ] })
    ] }),
    fase === "cambiar" && /* @__PURE__ */ jsxs("form", { onSubmit: cambiar, className: "space-y-3", children: [
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Contraseña actual",
          type: "password",
          autoComplete: "off",
          value: actual,
          onChange: (h) => setActual(h.target.value)
        }
      ),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Nueva contraseña (mínimo 8)",
          type: "password",
          autoComplete: "off",
          value: nueva,
          onChange: (h) => setNueva(h.target.value)
        }
      ),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            type: "button",
            onClick: () => {
              setFase("idle");
              setActual("");
              setNueva("");
              setError(null);
            },
            children: "Cancelar"
          }
        ),
        /* @__PURE__ */ jsx(Button, { variant: "dark", type: "submit", disabled: ocupado, children: "Guardar" })
      ] })
    ] })
  ] });
}
function EscanearTab({ state: state2, actions: actions2 }) {
  var _a, _b;
  const { trabajadores } = state2, [seleccionado, setSeleccionado] = useState(null), [modo, setModo] = useState("menu"), [q, setQ] = useState(""), conSaldo = useMemo(
    () => trabajadores.map((N) => ({
      ...N,
      ...calcEmpleado(state2, N.id),
      estado: estadoPago(state2, N.id)
    })),
    [trabajadores, state2]
  ), lista = useMemo(() => {
    const N = q.trim().toLowerCase();
    return [
      ...N ? conSaldo.filter((p) => {
        var d;
        return `${p.nombre} ${p.apellido}`.toLowerCase().includes(N) || ((d = p.telefono) == null ? void 0 : d.toLowerCase().includes(N));
      }) : conSaldo
      // Quien tiene algo pendiente sube primero; "pagado" y "sin movimientos"
      // se quedan abajo revueltos, que entre esos dos no hay nada que priorizar.
    ].sort(
      (p, d) => Number(p.estado === "pendiente" ? 0 : 1) - Number(d.estado === "pendiente" ? 0 : 1)
    );
  }, [q, conSaldo]), trabajador = trabajadores.find((N) => N.id === seleccionado), pend = seleccionado ? calcEmpleado(state2, seleccionado) : null, estado = seleccionado ? estadoPago(state2, seleccionado) : null, esPagado = estado === "pagado", reset = () => {
    setSeleccionado(null);
    setModo("menu");
    setQ("");
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    !trabajador && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Buscar trabajador" }),
      /* @__PURE__ */ jsxs("div", { className: "flex flex-col items-center py-4", children: [
        /* @__PURE__ */ jsx(IconBubble, { icon: Search, size: "xl", shape: "square" }),
        /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-xs text-center mt-4", children: "Busca por nombre o teléfono para ver las opciones del trabajador." })
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "relative mb-3", children: [
        /* @__PURE__ */ jsx(Search, { className: "w-4 h-4 text-gray-500 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" }),
        /* @__PURE__ */ jsx(
          "input",
          {
            value: q,
            onChange: (N) => setQ(N.target.value),
            placeholder: "Nombre o teléfono del trabajador",
            className: "w-full pl-9 pr-3 py-2 bg-gray-50 border border-gray-200 rounded-lg text-xs focus:outline-none focus:ring-2 focus:ring-primary"
          }
        )
      ] }),
      /* @__PURE__ */ jsx("div", { className: "space-y-1 max-h-80 overflow-y-auto", children: lista.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin coincidencias." }) : lista.map((N) => /* @__PURE__ */ jsxs(
        "button",
        {
          onClick: () => setSeleccionado(N.id),
          className: "w-full flex items-center justify-between gap-2 px-3 py-2.5 rounded-xl text-left transition-colors active:scale-95",
          style: {
            background: N.estado === "pendiente" ? "#F8F8F6" : "#F0F4F1"
          },
          children: [
            /* @__PURE__ */ jsxs("div", { className: "min-w-0", children: [
              /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1.5", children: [
                /* @__PURE__ */ jsxs(
                  "p",
                  {
                    className: "text-sm font-semibold truncate",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      N.nombre,
                      " ",
                      N.apellido
                    ]
                  }
                ),
                /* @__PURE__ */ jsx(
                  CodeBadge,
                  {
                    code: N.payment_period === "mensual" ? "M" : "Q",
                    size: 14
                  }
                )
              ] }),
              /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500", children: N.telefono })
            ] }),
            N.estado === "pagado" && /* @__PURE__ */ jsx("span", { className: "shrink-0 px-2 py-0.5 rounded-full text-[11px] font-medium bg-green-100 text-green-700", children: "Pagado" }),
            N.estado === "sin_movimientos" && /* @__PURE__ */ jsx("span", { className: "shrink-0 px-2 py-0.5 rounded-full text-[11px] font-medium bg-gray-100 text-gray-500", children: "Sin movimientos" })
          ]
        },
        N.id
      )) })
    ] }),
    trabajador && /* @__PURE__ */ jsxs(Fragment, { children: [
      /* @__PURE__ */ jsxs(Card, { children: [
        /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-3", children: [
          /* @__PURE__ */ jsx(IconBubble, { icon: CircleUser, size: "lg" }),
          /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0", children: [
            /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
              /* @__PURE__ */ jsxs(
                "p",
                {
                  className: "font-semibold text-sm truncate",
                  style: {
                    color: colors.navyDark
                  },
                  children: [
                    trabajador.nombre,
                    " ",
                    trabajador.apellido
                  ]
                }
              ),
              /* @__PURE__ */ jsx(
                CodeBadge,
                {
                  code: trabajador.payment_period === "mensual" ? "M" : "Q"
                }
              )
            ] }),
            /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-[11px]", children: trabajador.telefono }),
            /* @__PURE__ */ jsxs("p", { className: "text-gray-500 text-[11px]", children: [
              "Ciclo: ",
              trabajador.payment_period === "mensual" ? "Mensual" : "Quincenal"
            ] })
          ] })
        ] }),
        esPagado && /* @__PURE__ */ jsx("div", { className: "mt-3 p-2 bg-green-100 border border-green-300 rounded-lg text-center text-green-700 font-semibold text-xs", children: "Pagado en este ciclo" }),
        estado === "sin_movimientos" && /* @__PURE__ */ jsx("div", { className: "mt-3 p-2 bg-gray-100 border border-gray-200 rounded-lg text-center text-gray-500 font-semibold text-xs", children: "Sin movimientos en este ciclo" })
      ] }),
      modo === "menu" && /* @__PURE__ */ jsxs(Card, { children: [
        /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "¿Qué deseas hacer?" }),
        /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
          /* @__PURE__ */ jsx(Button, { variant: "primary", onClick: () => setModo("adelanto"), children: "Dar adelanto" }),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "dark",
              icon: /* @__PURE__ */ jsx(Wallet, { className: "w-4 h-4" }),
              onClick: () => setModo("pagar"),
              children: "Pagar empleado"
            }
          ),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "outline",
              icon: /* @__PURE__ */ jsx(Clock, { className: "w-4 h-4" }),
              onClick: () => setModo("horas"),
              children: "Agregar horas"
            }
          ),
          /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: reset, children: "Cancelar" })
        ] })
      ] }),
      modo === "adelanto" && /* @__PURE__ */ jsx(
        AdelantosView,
        {
          trabajadorId: trabajador.id,
          adelantos: pend.adelantos,
          pendiente: pend.totalPagar,
          inicioCiclo: ((_b = (_a = state2.periodos) == null ? void 0 : _a[trabajador.payment_period ?? "quincenal"]) == null ? void 0 : _b.inicio) || "",
          actions: actions2,
          onBack: () => setModo("menu")
        }
      ),
      modo === "pagar" && /* @__PURE__ */ jsx(
        LiquidacionView,
        {
          trabajador,
          pend,
          estado,
          actions: actions2,
          onBack: () => setModo("menu"),
          onPaid: reset
        }
      ),
      modo === "horas" && /* @__PURE__ */ jsx(
        AgregarHorasView,
        {
          trabajadorId: trabajador.id,
          actions: actions2,
          onBack: () => setModo("menu")
        }
      )
    ] })
  ] });
}
function AdelantosView({
  trabajadorId,
  adelantos,
  actions: actions2,
  onBack,
  pendiente = 0,
  inicioCiclo = ""
}) {
  const [monto, setMonto] = useState(""), [fecha, setFecha] = useState(hoy), total = adelantos.reduce((i, adelanto) => i + Number(adelanto.monto), 0), registrar = () => {
    const importe = parseFloat(monto) || 0;
    if (importe > pendiente && !window.confirm(
      "El monto a pagar es mayor al trabajado, ¿Proceder con el pago?"
    )) {
      return;
    }
    actions2.registrarAdelanto(trabajadorId, importe, fecha);
    setMonto("");
    setFecha(hoy());
    onBack();
  };
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Dar adelanto" }),
    /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-xl overflow-hidden mb-4", children: [
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 bg-gray-50 p-2 eyebrow text-gray-600", children: [
        /* @__PURE__ */ jsx("span", { children: "Fecha" }),
        /* @__PURE__ */ jsx("span", { className: "text-right", children: "Monto" })
      ] }),
      adelantos.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: "Sin adelantos en este ciclo." }) : adelantos.map((adelanto) => /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-2 p-2 border-t border-gray-100 text-xs",
          style: {
            color: colors.navyDark
          },
          children: [
            /* @__PURE__ */ jsx("span", { children: adelanto.fecha }),
            /* @__PURE__ */ jsx("span", { className: "text-right font-semibold", children: eur(adelanto.monto) })
          ]
        },
        adelanto.id
      )),
      adelantos.length > 0 && /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-2 p-2 bg-gray-50 border-t border-gray-200 text-xs font-semibold",
          style: {
            color: colors.navyDark
          },
          children: [
            /* @__PURE__ */ jsx("span", { children: "Total" }),
            /* @__PURE__ */ jsx("span", { className: "text-right", children: eur(total) })
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Monto del adelanto (€)",
          type: "number",
          min: "0.01",
          step: "0.01",
          value: monto,
          onChange: (i) => setMonto(i.target.value)
        }
      ),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Fecha del adelanto",
          type: "date",
          min: inicioCiclo || void 0,
          max: hoy(),
          value: fecha,
          onChange: (i) => setFecha(i.target.value)
        }
      ),
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center", children: "La fecha decide en qué ciclo se descuenta. No se puede anotar en un ciclo ya cerrado." }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }),
            onClick: onBack,
            children: "Volver"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "primary",
            disabled: !monto || !(parseFloat(monto) > 0) || !fecha,
            onClick: registrar,
            children: "Registrar"
          }
        )
      ] })
    ] })
  ] });
}
function LiquidacionView({
  trabajador,
  pend,
  estado,
  actions: actions2,
  onBack,
  onPaid
}) {
  const esPagado = estado === "pagado", sinMovimientos = estado === "sin_movimientos";
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Liquidación · Ciclo activo" }),
    /* @__PURE__ */ jsxs("div", { className: "relative border border-gray-200 rounded-xl overflow-hidden", children: [
      esPagado && /* @__PURE__ */ jsx(
        "span",
        {
          className: "absolute inset-0 flex items-center justify-center text-4xl sm:text-5xl font-extrabold uppercase tracking-wider text-green-600/20 -rotate-[20deg] pointer-events-none select-none z-10",
          "aria-hidden": "true",
          children: "Pagado"
        }
      ),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-4 gap-2 bg-gray-50 p-2 eyebrow text-gray-600", children: [
        /* @__PURE__ */ jsx("span", { children: "Fecha" }),
        /* @__PURE__ */ jsx("span", { children: "Horas" }),
        /* @__PURE__ */ jsx("span", { children: "Destajo" }),
        /* @__PURE__ */ jsx("span", { className: "text-right", children: "Total" })
      ] }),
      pend.jornadas.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: "Sin días pendientes en este ciclo." }) : pend.jornadas.map((jornada) => /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-100 text-xs",
          style: {
            color: colors.navyDark
          },
          children: [
            /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1.5", children: [
              /* @__PURE__ */ jsx(DiaSemana, { fecha: jornada.fecha }),
              jornada.fecha
            ] }),
            /* @__PURE__ */ jsx("span", { children: jornada.horas }),
            /* @__PURE__ */ jsxs("span", { children: [
              "€",
              jornada.destajo
            ] }),
            /* @__PURE__ */ jsxs("span", { className: "text-right font-semibold", children: [
              "€",
              (jornada.horas * jornada.tarifa + Number(jornada.destajo)).toFixed(2)
            ] })
          ]
        },
        jornada.id
      )),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-4 gap-2 p-2 bg-gray-50 border-t border-gray-200 text-xs font-semibold",
          style: {
            color: colors.navyDark
          },
          children: [
            /* @__PURE__ */ jsx("span", { className: "col-span-3 text-right", children: "Días trabajados:" }),
            /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
              "€",
              pend.totalDevengado.toFixed(2)
            ] })
          ]
        }
      ),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-100 text-xs",
          style: {
            color: colors.danger
          },
          children: [
            /* @__PURE__ */ jsx("span", { className: "col-span-3 text-right", children: "Adelantos del ciclo:" }),
            /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
              "−€",
              pend.totalAdelantos.toFixed(2)
            ] })
          ]
        }
      ),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "grid grid-cols-4 gap-2 p-2 border-t border-gray-200 text-xs font-semibold",
          style: {
            background: hexToRgba(colors.primary, 0.1),
            color: colors.primary
          },
          children: [
            /* @__PURE__ */ jsx("span", { className: "col-span-3 text-right", children: "Total a pagar:" }),
            /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
              "€",
              pend.totalPagar.toFixed(2)
            ] })
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3 mt-4", children: [
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "outline",
          icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }),
          onClick: onBack,
          children: "Volver"
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          disabled: esPagado || sinMovimientos || pend.jornadas.length === 0,
          onClick: () => {
            actions2.pagarEmpleado(trabajador.id);
            onPaid();
          },
          children: esPagado ? "YA PAGADO" : sinMovimientos ? "NADA QUE PAGAR" : "CONFIRMAR PAGO"
        }
      )
    ] })
  ] });
}
function AgregarHorasView({ trabajadorId, actions: actions2, onBack }) {
  const HOY2 = hoy();
  const [fecha, setFecha] = useState(HOY2), [estado, setEstado] = useState({ cargando: true }), [horas, setHoras] = useState(""), [destajo, setDestajo] = useState(""), [error, setError] = useState(null), [confirmando, setConfirmando] = useState(false), [guardando, setGuardando] = useState(false);
  useEffect(() => {
    let vivo = true;
    setEstado({ cargando: true });
    setError(null);
    setConfirmando(false);
    setHoras("");
    setDestajo("");
    actions2.estadoJornada(trabajadorId, fecha).then((jornada2) => vivo && setEstado({ cargando: false, jornada: jornada2 })).catch((e) => {
      if (!vivo) return;
      setEstado({ cargando: false, jornada: null });
      setError(e.message);
    });
    return () => {
      vivo = false;
    };
  }, [trabajadorId, fecha]);
  const jornada = estado.jornada, esPasada = fecha !== HOY2, dia = diaSemana(fecha), hayAlgo = (parseFloat(horas) || 0) > 0 || (parseFloat(destajo) || 0) > 0, negativo = parseFloat(horas) < 0 || parseFloat(destajo) < 0, puedeGuardar = hayAlgo && !negativo && !guardando && !estado.cargando;
  const guardar = async () => {
    if (esPasada && !confirmando) {
      setConfirmando(true);
      return;
    }
    setError(null);
    setGuardando(true);
    try {
      await actions2.registrarHorasCentral(
        trabajadorId,
        parseFloat(horas) || 0,
        parseFloat(destajo) || 0,
        fecha
      );
      onBack();
    } catch (e) {
      setError(e.message);
      setConfirmando(false);
    } finally {
      setGuardando(false);
    }
  };
  const selectorFecha = /* @__PURE__ */ jsx(
    Input,
    {
      label: "Día trabajado",
      type: "date",
      value: fecha,
      max: HOY2,
      onChange: (i) => setFecha(i.target.value || HOY2),
      hint: dia ? `${dia.letra} · ${esPasada ? "día pasado" : "hoy"}` : void 0
    }
  );
  const aviso = (texto, tono) => /* @__PURE__ */ jsx(
    "p",
    {
      className: "text-[12px] rounded-lg px-3 py-2",
      style: { color: tono, background: hexToRgba(tono, 0.09) },
      children: texto
    }
  );
  if (estado.cargando) {
    return /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Agregar horas" }),
      /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
        selectorFecha,
        /* @__PURE__ */ jsx("p", { className: "text-[13px]", style: { color: colors.muted }, children: "Comprobando qué tiene ese día…" }),
        /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onBack, children: "Cancelar" })
      ] })
    ] });
  }
  if (jornada == null ? void 0 : jornada.liquidada) {
    return /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Agregar horas" }),
      /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
        selectorFecha,
        /* @__PURE__ */ jsx(ResumenJornada, { jornada }),
        aviso(
          "Esa jornada ya está pagada. No se le puede añadir nada ni corregirla desde aquí.",
          colors.danger
        ),
        /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onBack, children: "Volver" })
      ] })
    ] });
  }
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: jornada ? "Añadir a la jornada" : "Agregar horas" }),
    /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
      selectorFecha,
      jornada && /* @__PURE__ */ jsx(ResumenJornada, { jornada }),
      esPasada && aviso(
        "Día pasado: nadie confirmó en campo que esa persona estuviera ahí. Queda a tu criterio.",
        colors.primary
      ),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: jornada ? "Horas a añadir" : "Horas trabajadas",
          type: "number",
          min: "0",
          max: "24",
          inputMode: "decimal",
          value: horas,
          onChange: (i) => setHoras(i.target.value)
        }
      ),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: jornada ? "Destajo a añadir (€)" : "Destajo (€)",
          type: "number",
          min: "0",
          inputMode: "decimal",
          value: destajo,
          onChange: (i) => setDestajo(i.target.value)
        }
      ),
      negativo && aviso(
        "Ni las horas ni el destajo pueden ser negativos.",
        colors.danger
      ),
      error && aviso(error, colors.danger),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            onClick: () => confirmando ? setConfirmando(false) : onBack(),
            children: confirmando ? "Volver atrás" : "Cancelar"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: confirmando ? "danger" : "primary",
            disabled: !puedeGuardar,
            onClick: guardar,
            children: confirmando ? "¿Confirmar?" : jornada ? "Añadir" : "Registrar"
          }
        )
      ] })
    ] })
  ] });
}
function DiaSemana({ fecha }) {
  const dia = diaSemana(fecha);
  if (!dia) return null;
  return /* @__PURE__ */ jsx(
    "span",
    {
      className: "eyebrow shrink-0 w-4 text-center",
      style: { color: dia.finde ? colors.danger : colors.muted },
      title: fecha,
      children: dia.letra
    }
  );
}
function ResumenJornada({ jornada }) {
  const horas = Number(jornada.horas) + Number(jornada.horas_central || 0), destajo = Number(jornada.destajo) + Number(jornada.destajo_central || 0);
  return /* @__PURE__ */ jsxs(
    "div",
    {
      className: "rounded-lg px-3 py-2.5",
      style: { background: "#F5F6F4", border: `1px solid ${colors.line}` },
      children: [
        /* @__PURE__ */ jsx("p", { className: "eyebrow", style: { color: colors.muted }, children: "Ya tiene ese día" }),
        /* @__PURE__ */ jsxs(
          "p",
          {
            className: "text-[15px] font-semibold mt-0.5",
            style: { color: colors.navyDark },
            children: [
              /* @__PURE__ */ jsx("span", { className: "cifra", children: horas }),
              " h · ",
              /* @__PURE__ */ jsx("span", { className: "cifra", children: eur(destajo) })
            ]
          }
        ),
        /* @__PURE__ */ jsx("p", { className: "text-[11px] mt-0.5", style: { color: colors.muted }, children: jornada.vehiculo ? `Fichada en ${jornada.vehiculo}` : "Apuntada desde Central" })
      ]
    }
  );
}
function WorkerRow({ worker, onClick, modoEncargados = false }) {
  const {
    nombre,
    telefono,
    paymentPeriod,
    balance = 0,
    es_encargado: esEncargado,
    pin
  } = worker, tieneSaldo = Number(balance) > 0;
  return /* @__PURE__ */ jsxs(
    "button",
    {
      onClick: () => onClick == null ? void 0 : onClick(worker),
      className: "w-full bg-white rounded-xl px-4 py-3.5 border text-left transition-shadow flex items-center gap-3 active:scale-[0.99] card-interactiva",
      style: {
        borderColor: colors.line
      },
      children: [
        /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0", children: [
          /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1.5 flex-wrap", children: [
            /* @__PURE__ */ jsx(
              "p",
              {
                className: "font-medium text-[15px] truncate",
                style: {
                  color: colors.navyDark
                },
                children: nombre
              }
            ),
            /* @__PURE__ */ jsx(CodeBadge, { code: paymentPeriod === "mensual" ? "M" : "Q", size: 16 }),
            esEncargado && /* @__PURE__ */ jsx(CodeBadge, { code: "E", size: 16 })
          ] }),
          /* @__PURE__ */ jsxs(
            "p",
            {
              className: "text-[11px] cifra mt-1",
              style: {
                color: colors.muted
              },
              children: [
                telefono,
                pin && /* @__PURE__ */ jsxs(Fragment, { children: [
                  " · PIN ",
                  pin
                ] })
              ]
            }
          )
        ] }),
        /* @__PURE__ */ jsx("div", { className: "text-right flex-shrink-0", children: modoEncargados ? /* @__PURE__ */ jsxs(Fragment, { children: [
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "cifra text-[15px] font-medium",
              style: {
                color: colors.navyDark
              },
              children: pin ?? "—"
            }
          ),
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "text-[11px]",
              style: {
                color: colors.muted
              },
              children: "PIN de acceso"
            }
          )
        ] }) : /* @__PURE__ */ jsxs(Fragment, { children: [
          /* @__PURE__ */ jsxs(
            "p",
            {
              className: "cifra text-[15px] font-medium",
              style: {
                color: tieneSaldo ? colors.navyDark : "#9DA19C"
              },
              children: [
                "€",
                Number(balance).toFixed(0)
              ]
            }
          ),
          /* @__PURE__ */ jsx(
            "p",
            {
              className: "text-[11px]",
              style: {
                color: colors.muted
              },
              children: tieneSaldo ? "por pagar" : "al día"
            }
          )
        ] }) }),
        /* @__PURE__ */ jsx(
          ChevronRight,
          {
            className: "w-4 h-4 flex-shrink-0",
            style: {
              color: "#CFD1CC"
            }
          }
        )
      ]
    }
  );
}
const FILTROS_REGISTROS = [
  {
    key: "todos",
    label: "Todos"
  },
  {
    key: "mensual",
    label: "Mensual"
  },
  {
    key: "quincenal",
    label: "Quincenal"
  },
  {
    key: "encargados",
    label: "Encargados"
  }
];
function RegistrosTab({ state: state2, actions: actions2, onVerFicha }) {
  const { trabajadores, pinesEncargado } = state2, [filtro, setFiltro] = useState("todos"), [q, setQ] = useState(""), [modalTrabajador, setModalTrabajador] = useState(false), [modalTemporales, setModalTemporales] = useState(false), [modalChofer, setModalChofer] = useState(false), [modalPines, setModalPines] = useState(false), lista = useMemo(() => {
    const d = q.trim().toLowerCase();
    return trabajadores.filter(
      (trabajador) => filtro === "todos" ? true : filtro === "encargados" ? trabajador.es_encargado : trabajador.payment_period === filtro
    ).filter(
      (m) => !d || `${m.nombre} ${m.apellido}`.toLowerCase().includes(d)
    ).map((m) => {
      const pin = pinesEncargado.find((p) => p.empleado_id === m.id);
      return {
        ...m,
        nombre: `${m.nombre} ${m.apellido}`,
        paymentPeriod: m.payment_period,
        balance: saldoEmpleado(state2, m.id),
        pin: (pin == null ? void 0 : pin.pin) ?? null
      };
    });
  }, [trabajadores, filtro, q, state2, pinesEncargado]);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Registros" }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          icon: /* @__PURE__ */ jsx(Plus, { className: "w-4 h-4" }),
          onClick: () => setModalTrabajador(true),
          children: "Añadir trabajador"
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "dark",
          icon: /* @__PURE__ */ jsx(Eye, { className: "w-4 h-4" }),
          className: "mt-2",
          onClick: () => setModalTemporales(true),
          children: "Ver temporales"
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "dark",
          icon: /* @__PURE__ */ jsx(Settings, { className: "w-4 h-4" }),
          className: "mt-2",
          onClick: () => setModalChofer(true),
          children: "Configurar chofer"
        }
      ),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "dark",
          icon: /* @__PURE__ */ jsx(KeyRound, { className: "w-4 h-4" }),
          className: "mt-2",
          onClick: () => setModalPines(true),
          children: "Generar PIN de encargados"
        }
      )
    ] }),
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx("div", { className: "flex gap-2 overflow-x-auto -mx-1 px-1", children: FILTROS_REGISTROS.map((d) => /* @__PURE__ */ jsx(
        Button,
        {
          variant: "pill",
          active: filtro === d.key,
          onClick: () => setFiltro(d.key),
          children: d.label
        },
        d.key
      )) }),
      /* @__PURE__ */ jsxs("div", { className: "mt-4 relative", children: [
        /* @__PURE__ */ jsx(Search, { className: "w-4 h-4 text-gray-500 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" }),
        /* @__PURE__ */ jsx(
          Input,
          {
            placeholder: "Buscar...",
            value: q,
            onChange: (d) => setQ(d.target.value),
            className: "pl-9"
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsx("div", { className: "space-y-2", children: lista.length === 0 ? /* @__PURE__ */ jsx(Card, { children: /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-6", children: "No hay registros." }) }) : lista.map((d) => /* @__PURE__ */ jsx(
      WorkerRow,
      {
        worker: d,
        onClick: () => onVerFicha(d.id),
        modoEncargados: filtro === "encargados"
      },
      d.id
    )) }),
    /* @__PURE__ */ jsx(
      NuevoTrabajadorModal,
      {
        open: modalTrabajador,
        onClose: () => setModalTrabajador(false),
        actions: actions2
      }
    ),
    /* @__PURE__ */ jsx(
      TemporalesModal,
      {
        open: modalTemporales,
        onClose: () => setModalTemporales(false),
        state: state2,
        actions: actions2
      }
    ),
    /* @__PURE__ */ jsx(
      ConfigChoferModal,
      {
        open: modalChofer,
        onClose: () => setModalChofer(false),
        state: state2,
        actions: actions2
      }
    ),
    /* @__PURE__ */ jsx(
      GenerarPinesModal,
      {
        open: modalPines,
        onClose: () => setModalPines(false),
        state: state2,
        actions: actions2
      }
    )
  ] });
}
const COLUMNAS = "grid grid-cols-[1fr_2.5rem_3.5rem_4rem_1.75rem] gap-2";
const desglose = (j) => {
  const horas = Number(j.horas || 0) + Number(j.horas_central || 0), destajo = Number(j.destajo || 0) + Number(j.destajo_central || 0), partes = [`${horas}h × ${eur(j.tarifa)}`];
  if (destajo) partes.push(`destajo ${eur(destajo)}`);
  if (Number(j.plus_chofer)) partes.push(`plus chofer ${eur(j.plus_chofer)}`);
  return partes.join(" + ");
};
function ReporteDiarioTab({ state: state2, actions: actions2 }) {
  const {
    jornadas,
    trabajadores,
    vehiculos,
    temporales,
    trabajadoresBaja = []
  } = state2, [fecha, setFecha] = useState(hoy()), [editando, setEditando] = useState(null), [borrador, setBorrador] = useState({
    horas: "",
    destajo: ""
  }), [grupoAbierto, setGrupoAbierto] = useState(null), [seleccion, setSeleccion] = useState(/* @__PURE__ */ new Set()), [confirmarBorrado, setConfirmarBorrado] = useState(false);
  useEffect(() => {
    setGrupoAbierto(null);
    setSeleccion(/* @__PURE__ */ new Set());
  }, [fecha]);
  const toggleGrupo = (D) => {
    setGrupoAbierto((U) => U === D ? null : D);
    setSeleccion(/* @__PURE__ */ new Set());
  }, toggleSeleccion = (D) => setSeleccion((U) => {
    const $ = new Set(U);
    $.has(D) ? $.delete(D) : $.add(D);
    return $;
  }), infoEncargado = (D) => {
    if (!D) {
      return {
        nombre: "Sin encargado asignado"
      };
    }
    const U = trabajadores.find((trabajador) => trabajador.id === D);
    if (U) {
      return {
        nombre: `${U.nombre} ${U.apellido}`,
        payment_period: U.payment_period
      };
    }
    const B = trabajadoresBaja.find((trabajador) => trabajador.id === D);
    return {
      nombre: B ? `${B.nombre} ${B.apellido}` : "Encargado despedido",
      de_baja: true
    };
  }, infoVehiculo = (D) => vehiculos.find((vehiculo) => vehiculo.id === D) || {
    nombre: "Vehículo dado de baja"
  }, grupos = useMemo(() => {
    const D = jornadas.filter((jornada) => jornada.fecha === fecha), U = {};
    D.forEach(($) => {
      const T = $.origen === "central" ? "central" : `${$.registrado_por ?? "s/e"}-${$.vehiculo_id ?? "s/v"}`;
      U[T] || (U[T] = $.origen === "central" ? {
        key: T,
        esCentral: true,
        // Las horas que apunta la oficina no salen de ninguna
        // furgoneta, así que ocupan su sitio con nombre propio.
        encargado: { nombre: "Apuntado desde la oficina" },
        vehiculo: { nombre: "Registro Central" },
        empleados: []
      } : {
        key: T,
        esCentral: false,
        // Por QUIEN REGISTRÓ el parte, no por quien lleva la
        // insignia a bordo: ese rol ahora es opcional, y agrupar por
        // él metería en el mismo montón toda furgoneta sin encargado.
        encargado: infoEncargado($.registrado_por),
        vehiculo: infoVehiculo($.vehiculo_id),
        empleados: []
      });
      U[T].empleados.push($);
    });
    return Object.values(U).sort(
      (a, b) => Number(b.esCentral) - Number(a.esCentral)
    );
  }, [jornadas, fecha, trabajadores, vehiculos, trabajadoresBaja]), guardarEdicion = (D) => {
    actions2.editarJornada(D, {
      horas: parseFloat(borrador.horas) || 0,
      destajo: parseFloat(borrador.destajo) || 0
    });
    setEditando(null);
  }, grupoActivo = grupos.find((grupo) => grupo.key === grupoAbierto), nombresSeleccionados = useMemo(
    () => grupoActivo ? grupoActivo.empleados.filter((empleado) => seleccion.has(empleado.id)).map(
      (D) => trabajadores.find(
        (trabajador) => trabajador.id === D.empleado_id
      )
    ).map((D) => D ? `${D.nombre} ${D.apellido}` : "—") : [],
    [grupoActivo, seleccion, trabajadores]
  ), eliminarSeleccionados = () => {
    actions2.eliminarJornadas([...seleccion]);
    setSeleccion(/* @__PURE__ */ new Set());
    setGrupoAbierto(null);
    setConfirmarBorrado(false);
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Reporte Diario" }),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Fecha",
          type: "date",
          value: fecha,
          onChange: (D) => setFecha(D.target.value)
        }
      )
    ] }),
    /* @__PURE__ */ jsx("div", { className: "space-y-3", children: grupos.length === 0 ? /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Jornadas registradas" }),
      /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-8", children: "Sin datos para esta fecha." })
    ] }) : grupos.map((grupo) => {
      var $, T;
      const U = grupoAbierto === grupo.key;
      return /* @__PURE__ */ jsxs(
        "div",
        {
          className: "bg-white rounded-xl shadow-sm overflow-hidden",
          children: [
            /* @__PURE__ */ jsxs(
              "div",
              {
                className: "px-5 pt-4 pb-3 flex items-start justify-between gap-2 border-b",
                style: {
                  borderColor: colors.line
                },
                children: [
                  /* @__PURE__ */ jsxs("div", { className: "min-w-0", children: [
                    /* @__PURE__ */ jsx(
                      "p",
                      {
                        className: "font-semibold text-[17px] tracking-tight truncate",
                        style: {
                          color: colors.navyDark
                        },
                        children: ((T = grupo.vehiculo) == null ? void 0 : T.nombre) ?? "—"
                      }
                    ),
                    /* @__PURE__ */ jsxs(
                      "p",
                      {
                        className: "text-[11px] mt-1 flex items-center gap-1.5",
                        style: {
                          color: colors.muted
                        },
                        children: [
                          "Encargado: ",
                          (($ = grupo.encargado) == null ? void 0 : $.nombre) ?? "—",
                          grupo.encargado && grupo.encargado.de_baja && /* @__PURE__ */ jsx("span", { style: { color: colors.danger }, children: "· dado de baja" }),
                          grupo.encargado && grupo.encargado.payment_period && /* @__PURE__ */ jsx(
                            CodeBadge,
                            {
                              code: grupo.encargado.payment_period === "mensual" ? "M" : "Q",
                              size: 13
                            }
                          )
                        ]
                      }
                    )
                  ] }),
                  /* @__PURE__ */ jsx(
                    "button",
                    {
                      onClick: () => toggleGrupo(grupo.key),
                      className: "shrink-0 active:scale-90 transition-transform",
                      style: {
                        color: U ? colors.danger : colors.muted
                      },
                      children: U ? /* @__PURE__ */ jsx(X, { className: "w-4 h-4" }) : /* @__PURE__ */ jsx(Trash2, { className: "w-4 h-4" })
                    }
                  )
                ]
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "px-5 pt-3 pb-1 space-y-2", children: [
              /* @__PURE__ */ jsxs(
                "div",
                {
                  className: `${COLUMNAS} items-center pb-1 border-b eyebrow`,
                  style: {
                    borderColor: colors.line,
                    color: colors.muted
                  },
                  children: [
                    /* @__PURE__ */ jsx("span", { children: "Persona" }),
                    /* @__PURE__ */ jsx("span", { className: "text-right", children: "Horas" }),
                    /* @__PURE__ */ jsx("span", { className: "text-right border-l border-gray-300 pl-2", children: "Destajo" }),
                    /* @__PURE__ */ jsx("span", { className: "text-right border-l border-gray-300 pl-2", children: "Total" }),
                    /* @__PURE__ */ jsx("span", {})
                  ]
                }
              ),
              grupo.empleados.map((XVar) => {
                const we = trabajadores.find(
                  (trabajador) => trabajador.id === XVar.empleado_id
                ), A = editando === XVar.id;
                return /* @__PURE__ */ jsxs(
                  "div",
                  {
                    className: `${COLUMNAS} items-center border-b border-gray-100 py-1.5 text-sm`,
                    children: [
                      /* @__PURE__ */ jsxs("span", { className: "min-w-0 flex items-center gap-2", children: [
                        U && !XVar.fue_liquidado && /* @__PURE__ */ jsx(
                          "input",
                          {
                            type: "checkbox",
                            checked: seleccion.has(XVar.id),
                            onChange: () => toggleSeleccion(XVar.id),
                            className: "shrink-0 w-3.5 h-3.5",
                            style: {
                              accentColor: colors.danger
                            }
                          }
                        ),
                        /* @__PURE__ */ jsxs("span", { className: "min-w-0", children: [
                          /* @__PURE__ */ jsxs(
                            "span",
                            {
                              className: "truncate flex items-center gap-1",
                              style: {
                                color: XVar.fue_liquidado ? "#9DA19C" : colors.navyDark
                              },
                              children: [
                                we == null ? void 0 : we.nombre,
                                " ",
                                we == null ? void 0 : we.apellido,
                                we && /* @__PURE__ */ jsx(
                                  CodeBadge,
                                  {
                                    code: we.payment_period === "mensual" ? "M" : "Q",
                                    size: 14
                                  }
                                ),
                                XVar.chofer && /* @__PURE__ */ jsx(CodeBadge, { code: "C", size: 14 })
                              ]
                            }
                          ),
                          /* @__PURE__ */ jsx("span", { className: "flex items-center gap-1 flex-wrap", children: XVar.fue_liquidado && /* @__PURE__ */ jsx(
                            "span",
                            {
                              className: "text-[11px] font-semibold uppercase",
                              style: {
                                color: colors.primary
                              },
                              children: "Pagado"
                            }
                          ) })
                        ] })
                      ] }),
                      A ? /* @__PURE__ */ jsx(
                        "input",
                        {
                          type: "number",
                          min: "0",
                          autoFocus: true,
                          value: borrador.horas,
                          onChange: (H) => setBorrador({
                            ...borrador,
                            horas: H.target.value
                          }),
                          className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-xs text-center"
                        }
                      ) : /* @__PURE__ */ jsxs(
                        "span",
                        {
                          className: "text-right text-xs",
                          style: {
                            color: XVar.fue_liquidado ? "#9DA19C" : "#565A57"
                          },
                          children: [
                            XVar.horas,
                            /* @__PURE__ */ jsx(Anadido, { valor: XVar.horas_central }),
                            "h"
                          ]
                        }
                      ),
                      A ? /* @__PURE__ */ jsx(
                        "input",
                        {
                          type: "number",
                          min: "0",
                          value: borrador.destajo,
                          onChange: (H) => setBorrador({
                            ...borrador,
                            destajo: H.target.value
                          }),
                          className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-xs text-center"
                        }
                      ) : /* @__PURE__ */ jsxs(
                        "span",
                        {
                          className: "text-right text-xs border-l border-gray-300 pl-2",
                          style: {
                            color: XVar.fue_liquidado ? "#9DA19C" : "#565A57"
                          },
                          children: [
                            "€",
                            XVar.destajo,
                            /* @__PURE__ */ jsx(Anadido, { valor: XVar.destajo_central })
                          ]
                        }
                      ),
                      /* @__PURE__ */ jsx(
                        "span",
                        {
                          className: "text-right text-xs font-semibold border-l border-gray-300 pl-2",
                          title: desglose(XVar),
                          style: {
                            color: XVar.fue_liquidado ? "#9DA19C" : colors.navyDark
                          },
                          children: eur(importeJornada(XVar))
                        }
                      ),
                      XVar.fue_liquidado ? /* @__PURE__ */ jsx(
                        "span",
                        {
                          className: "flex justify-end",
                          style: {
                            color: colors.primary
                          },
                          children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                        }
                      ) : A ? /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-end -mr-1.5", children: [
                        /* @__PURE__ */ jsx(
                          "button",
                          {
                            onClick: () => guardarEdicion(XVar.id),
                            className: "p-1.5 active:scale-90",
                            style: {
                              color: colors.primary
                            },
                            children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                          }
                        ),
                        /* @__PURE__ */ jsx(
                          "button",
                          {
                            onClick: () => setEditando(null),
                            className: "p-1.5 text-gray-500 active:scale-90",
                            children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" })
                          }
                        )
                      ] }) : /* @__PURE__ */ jsx(
                        "button",
                        {
                          onClick: () => {
                            setEditando(XVar.id);
                            setBorrador({
                              horas: String(XVar.horas),
                              destajo: String(XVar.destajo)
                            });
                          },
                          className: "flex justify-end p-1.5 -mr-1.5 text-gray-400 hover:text-gray-700 active:scale-90",
                          children: /* @__PURE__ */ jsx(Pen, { className: "w-3.5 h-3.5" })
                        }
                      )
                    ]
                  },
                  XVar.id
                );
              }),
              U && seleccion.size > 0 && /* @__PURE__ */ jsxs(
                Button,
                {
                  variant: "danger",
                  icon: /* @__PURE__ */ jsx(Trash2, { className: "w-3.5 h-3.5" }),
                  className: "!mt-2 !py-2 !text-xs",
                  onClick: () => setConfirmarBorrado(true),
                  children: [
                    "ELIMINAR SELECCIONADOS (",
                    seleccion.size,
                    ")"
                  ]
                }
              )
            ] }),
            grupo.vehiculo && temporales.filter(
              (temporal) => temporal.fecha === fecha && temporal.vehiculo_id === grupo.vehiculo.id
            ).length > 0 && /* @__PURE__ */ jsxs(
              "div",
              {
                className: "px-5 pb-3 pt-2 space-y-1.5 border-t",
                style: {
                  borderColor: colors.line
                },
                children: [
                  /* @__PURE__ */ jsx(
                    "p",
                    {
                      className: "eyebrow",
                      style: {
                        color: colors.muted
                      },
                      children: "Temporales"
                    }
                  ),
                  temporales.filter(
                    (temporal) => temporal.fecha === fecha && temporal.vehiculo_id === grupo.vehiculo.id
                  ).map((z) => /* @__PURE__ */ jsxs(
                    "div",
                    {
                      className: `${COLUMNAS} items-center text-sm py-1`,
                      children: [
                        /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1.5 min-w-0", children: [
                          /* @__PURE__ */ jsx(
                            "span",
                            {
                              className: "truncate",
                              style: {
                                color: colors.navyDark
                              },
                              children: z.nombre_completo
                            }
                          ),
                          /* @__PURE__ */ jsx(
                            "span",
                            {
                              className: "text-[10px] font-semibold uppercase px-1.5 py-0.5 rounded-full flex-shrink-0",
                              style: {
                                color: colors.muted,
                                background: "#F1F1EE"
                              },
                              children: "Temporal"
                            }
                          )
                        ] }),
                        /* @__PURE__ */ jsx(
                          "span",
                          {
                            className: "text-right text-xs",
                            style: { color: "#565A57" },
                            children: Number(z.horas_trabajadas) ? `${z.horas_trabajadas}h` : ""
                          }
                        ),
                        /* @__PURE__ */ jsx(
                          "span",
                          {
                            className: "text-right text-xs border-l border-gray-300 pl-2",
                            style: { color: "#565A57" },
                            children: Number(z.destajo) ? `€${z.destajo}` : ""
                          }
                        ),
                        /* @__PURE__ */ jsx(
                          "span",
                          {
                            className: "text-right text-xs font-semibold border-l border-gray-300 pl-2",
                            title: `${z.horas_trabajadas}h × ${eur(z.tarifa_hora)}${Number(z.destajo) ? ` + destajo ${eur(z.destajo)}` : ""}`,
                            style: { color: colors.navyDark },
                            children: eur(importeTemporal(z))
                          }
                        ),
                        /* @__PURE__ */ jsx("span", {})
                      ]
                    },
                    z.id
                  ))
                ]
              }
            )
          ]
        },
        grupo.key
      );
    }) }),
    /* @__PURE__ */ jsx(
      Sheet,
      {
        open: confirmarBorrado,
        title: "Eliminar registros seleccionados",
        onClose: () => setConfirmarBorrado(false),
        children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
          /* @__PURE__ */ jsxs(
            "p",
            {
              className: "text-sm",
              style: {
                color: colors.navyDark
              },
              children: [
                "Se eliminarán ",
                /* @__PURE__ */ jsx("strong", { children: seleccion.size }),
                " registro(s) del ",
                /* @__PURE__ */ jsx("strong", { children: fecha }),
                ":"
              ]
            }
          ),
          /* @__PURE__ */ jsx("ul", { className: "text-xs list-disc list-inside space-y-0.5 text-gray-600 max-h-32 overflow-y-auto", children: nombresSeleccionados.map((nombresSeleccionado, U) => /* @__PURE__ */ jsx("li", { children: nombresSeleccionado }, U)) }),
          /* @__PURE__ */ jsx("p", { className: "text-xs text-gray-600", children: "Esta acción no se puede deshacer." }),
          /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
            /* @__PURE__ */ jsx(
              Button,
              {
                variant: "outline",
                onClick: () => setConfirmarBorrado(false),
                children: "Cancelar"
              }
            ),
            /* @__PURE__ */ jsx(Button, { variant: "danger", onClick: eliminarSeleccionados, children: "Eliminar" })
          ] })
        ] })
      }
    )
  ] });
}
function descargarCSV(nombreArchivo, filas) {
  const csv = filas.map(
    (fila) => fila.map((celda) => `"${String(celda).replace(/"/g, '""')}"`).join(",")
  ).join("\n");
  const blob = new Blob(["\uFEFF" + csv], { type: "text/csv;charset=utf-8;" });
  const url2 = URL.createObjectURL(blob);
  const enlace = document.createElement("a");
  enlace.href = url2;
  enlace.download = nombreArchivo;
  document.body.appendChild(enlace);
  enlace.click();
  document.body.removeChild(enlace);
  URL.revokeObjectURL(url2);
}
const esc = (t) => String(t ?? "").replace(
  /[&<>]/g,
  (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c]
);
const fechaEmision = () => (/* @__PURE__ */ new Date()).toLocaleString("es-ES", {
  day: "numeric",
  month: "long",
  year: "numeric",
  hour: "2-digit",
  minute: "2-digit"
});
const documento = ({
  titulo,
  subtitulo,
  columnas,
  filas,
  total
}) => {
  const emitido = fechaEmision();
  return `<!doctype html>
<html lang="es"><head><meta charset="utf-8"><title>${esc(titulo)}</title>
<style>
  @page { size: A4; margin: 14mm; }
  * { box-sizing: border-box; }
  body { font: 12px/1.45 system-ui, -apple-system, "Segoe UI", sans-serif; color: #191B1A; margin: 0; }
  .membrete { display: flex; justify-content: space-between; align-items: baseline;
              padding-bottom: 8px; margin-bottom: 18px; border-bottom: 2px solid #191B1A; }
  .marca { font-weight: 700; font-size: 13px; letter-spacing: .24em; }
  .emitido { font-size: 10px; color: #6E7370; }
  h1 { font-size: 15px; letter-spacing: .18em; text-transform: uppercase; margin: 0 0 4px; }
  p.sub { margin: 0 0 16px; color: #6E7370; font-size: 12px; }
  table { width: 100%; border-collapse: collapse; border: 1px solid #191B1A; }
  th { text-align: left; font-size: 10px; letter-spacing: .08em; text-transform: uppercase;
       color: #6E7370; background: #F5F6F4; border-bottom: 1px solid #191B1A;
       border-right: 1px solid #D7DEE5; padding: 7px 8px; }
  th:last-child { border-right: none; }
  td { padding: 9px 8px; border-bottom: 1px solid #E3E4E1; border-right: 1px solid #E3E4E1; }
  td:last-child { border-right: none; }
  th.num, td.num { text-align: right; }
  td.firma { width: 34%; }
  tfoot td { font-weight: 600; border-top: 1px solid #191B1A; border-bottom: none; background: #F5F6F4; }
  tr { break-inside: avoid; }
  .pie { margin-top: 22px; padding-top: 8px; border-top: 1px solid #E3E4E1;
         font-size: 9px; color: #9DA19C; text-align: center; }
</style></head><body>
<div class="membrete">
  <span class="marca">ESTAJOS</span>
  <span class="emitido">Generado el ${esc(emitido)}</span>
</div>
<h1>${esc(titulo)}</h1>
<p class="sub">${esc(subtitulo)}</p>
<table>
  <thead><tr>${columnas.map(
    (c, i) => `<th class="${i && c !== "Firma" ? "num" : ""}">${esc(c)}</th>`
  ).join("")}</tr></thead>
  <tbody>${filas.map(
    (f) => `<tr>${f.map(
      (celda, i) => columnas[i] === "Firma" ? `<td class="firma"></td>` : `<td class="${i ? "num" : ""}">${esc(celda)}</td>`
    ).join("")}</tr>`
  ).join("")}</tbody>
  <tfoot><tr>
    <td>Total (${filas.length})</td>
    <td class="num" colspan="${Math.max(1, columnas.length - (columnas.at(-1) === "Firma" ? 2 : 1))}">${esc(eur(total))}</td>
    ${columnas.at(-1) === "Firma" ? "<td></td>" : ""}
  </tr></tfoot>
</table>
<p class="pie">Documento generado automáticamente por Estajos Central · ${esc(emitido)}</p>
<script>window.onload = () => { window.focus(); window.print(); };<\/script>
</body></html>`;
};
function abrirPlanilla({
  titulo,
  subtitulo = "",
  columnas,
  filas,
  total = 0
}) {
  const html = documento({ titulo, subtitulo, columnas, filas, total });
  const ventana = window.open("", "_blank");
  if (ventana) {
    ventana.document.write(html);
    ventana.document.close();
    return;
  }
  const url2 = URL.createObjectURL(
    new Blob([html], { type: "text/html;charset=utf-8" })
  );
  const enlace = document.createElement("a");
  enlace.href = url2;
  enlace.download = `${titulo.replace(/[^\w\s-]/g, "").trim()}.html`;
  document.body.appendChild(enlace);
  enlace.click();
  document.body.removeChild(enlace);
  URL.revokeObjectURL(url2);
}
function ResumenTab({ state: state2, actions: actions2 }) {
  const { trabajadores, vehiculos } = state2, totalPorCiclo = (u) => trabajadores.filter((trabajador) => trabajador.payment_period === u).reduce((x, h) => x + calcEmpleado(state2, h.id).totalPagar, 0), totalVehiculos = vehiculos.reduce(
    (u, vehiculo) => u + calcVehiculo(state2, vehiculo.id).totalPagar,
    0
  ), fondos = {
    quincenal: hexToRgba("#6E7370", 0.08),
    mensual: hexToRgba("#3C403E", 0.08)
  }, textos = {
    quincenal: "#6E7370",
    mensual: "#3C403E"
  };
  const [abierto, setAbierto] = useState(false);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Resumen General" }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 mb-3", children: [
        /* @__PURE__ */ jsxs(
          "div",
          {
            className: "rounded-lg px-3 py-2",
            style: {
              background: fondos.quincenal
            },
            children: [
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "eyebrow opacity-70",
                  style: {
                    color: textos.quincenal
                  },
                  children: "Quincenal"
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-xs font-semibold",
                  style: {
                    color: textos.quincenal
                  },
                  children: state2.periodos.quincenal.label
                }
              )
            ]
          }
        ),
        /* @__PURE__ */ jsxs(
          "div",
          {
            className: "rounded-lg px-3 py-2",
            style: {
              background: fondos.mensual
            },
            children: [
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "eyebrow opacity-70",
                  style: {
                    color: textos.mensual
                  },
                  children: "Mensual"
                }
              ),
              /* @__PURE__ */ jsx(
                "p",
                {
                  className: "text-xs font-semibold",
                  style: {
                    color: textos.mensual
                  },
                  children: state2.periodos.mensual.label
                }
              )
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          StatCard,
          {
            value: `€${totalPorCiclo("quincenal").toFixed(2)}`,
            label: "Quincenales",
            color: "gold"
          }
        ),
        /* @__PURE__ */ jsx(
          StatCard,
          {
            value: `€${totalPorCiclo("mensual").toFixed(2)}`,
            label: "Mensuales",
            color: "navy"
          }
        )
      ] })
    ] }),
    /* @__PURE__ */ jsxs(
      Card,
      {
        onClick: () => setAbierto((v) => !v),
        className: "cursor-pointer select-none",
        children: [
          /* @__PURE__ */ jsxs("div", { className: "flex items-center justify-between mb-4", children: [
            /* @__PURE__ */ jsx(SectionTitle, { color: "gold", className: "!mb-0", children: "Resumen Furgonetas" }),
            /* @__PURE__ */ jsx(
              ChevronDown,
              {
                className: `w-4 h-4 transition-transform ${abierto ? "rotate-180" : ""}`,
                style: {
                  color: colors.navyDark
                }
              }
            )
          ] }),
          /* @__PURE__ */ jsxs(
            "div",
            {
              className: "rounded-lg px-3 py-2 mb-3",
              style: {
                background: fondos.quincenal
              },
              children: [
                /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "eyebrow opacity-70",
                    style: {
                      color: textos.quincenal
                    },
                    children: "Quincenal (único ciclo de furgonetas)"
                  }
                ),
                /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-xs font-semibold",
                    style: {
                      color: textos.quincenal
                    },
                    children: state2.periodos.quincenal.label
                  }
                )
              ]
            }
          ),
          /* @__PURE__ */ jsx(
            StatCard,
            {
              value: `€${totalVehiculos.toFixed(2)}`,
              label: "Pendiente quincenal",
              color: "gold"
            }
          )
        ]
      }
    ),
    abierto && /* @__PURE__ */ jsxs(Fragment, { children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 pt-2", children: [
        /* @__PURE__ */ jsx(
          Truck,
          {
            className: "w-3.5 h-3.5",
            style: {
              color: colors.navyDark
            }
          }
        ),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "eyebrow",
            style: {
              color: colors.navyDark
            },
            children: "Furgonetas"
          }
        ),
        /* @__PURE__ */ jsx("div", { className: "flex-1 h-px bg-gray-200" })
      ] }),
      /* @__PURE__ */ jsx(ListasPago, { tipo: "furgoneta", state: state2, actions: actions2 })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 pt-2", children: [
      /* @__PURE__ */ jsx(
        Users,
        {
          className: "w-3.5 h-3.5",
          style: {
            color: colors.navyDark
          }
        }
      ),
      /* @__PURE__ */ jsx(
        "p",
        {
          className: "eyebrow",
          style: {
            color: colors.navyDark
          },
          children: "Empleados"
        }
      ),
      /* @__PURE__ */ jsx("div", { className: "flex-1 h-px bg-gray-200" })
    ] }),
    /* @__PURE__ */ jsx(ListasPago, { tipo: "empleado", state: state2, actions: actions2 })
  ] });
}
function ListasPago({ tipo, state: state2, actions: actions2 }) {
  const esEmpleado = tipo === "empleado", { trabajadores, vehiculos, listasEmpleados, listasFurgonetas } = state2, [ciclo, setCiclo] = useState("quincenal"), [fase, setFase] = useState("idle"), [q, setQ] = useState(""), [seleccion, setSeleccion] = useState(/* @__PURE__ */ new Set()), [encargado, setEncargado] = useState(""), [listaAbierta, setListaAbierta] = useState(null), fuente = esEmpleado ? trabajadores : vehiculos, base = esEmpleado ? fuente.filter((A) => A.payment_period === ciclo) : fuente, calculos = useMemo(() => {
    const A = {};
    base.forEach((H) => {
      A[H.id] = esEmpleado ? calcEmpleado(state2, H.id) : calcVehiculo(state2, H.id);
    });
    return A;
  }, [base, state2, esEmpleado]), elegible = (id) => esEmpleado ? calculos[id].jornadas.length > 0 : calculos[id].totalPagar > 0, filtrados = useMemo(() => {
    const A = q.trim().toLowerCase();
    return base.filter((H) => elegible(H.id)).filter((H) => {
      const v = esEmpleado ? `${H.nombre} ${H.apellido}` : H.nombre;
      return !A || v.toLowerCase().includes(A);
    });
  }, [base, calculos, q, esEmpleado]), seleccionados = base.filter((A) => seleccion.has(A.id)), totalSeleccionado = seleccionados.reduce(
    (A, seleccionado) => A + calculos[seleccionado.id].totalPagar,
    0
  ), listas = esEmpleado ? listasEmpleados.filter(
    (listasEmpleado) => listasEmpleado.ciclo === ciclo
  ) : listasFurgonetas, toggleSeleccion = (A) => setSeleccion((H) => {
    const v = new Set(H);
    v.has(A) ? v.delete(A) : v.add(A);
    return v;
  }), generarLista = () => {
    if (!encargado.trim()) {
      return;
    }
    const ids = [...seleccion];
    const enviar = esEmpleado ? actions2.generarListaEmpleados({ encargado, empleadoIds: ids, ciclo }) : actions2.generarListaFurgonetas({ encargado, vehiculoIds: ids });
    Promise.resolve(enviar).then(() => {
      setSeleccion(/* @__PURE__ */ new Set());
      setEncargado("");
      setFase("idle");
    }).catch(() => window.scrollTo({ top: 0, behavior: "smooth" }));
  }, conSaldo = base.filter((A) => elegible(A.id)), exportarCSV = () => {
    if (conSaldo.length === 0) {
      return;
    }
    const A = conSaldo.map((H) => [
      esEmpleado ? `${H.nombre} ${H.apellido}` : H.nombre,
      calculos[H.id].totalPagar.toFixed(2)
    ]);
    descargarCSV(`Ciclo_${esEmpleado ? "Empleados" : "Furgonetas"}.csv`, [
      ["Nombre", "A pagar (€)"],
      ...A
    ]);
  }, periodo = esEmpleado ? state2.periodos[ciclo] : state2.periodos.quincenal, desdeReal = conSaldo.reduce((minimo, h) => {
    const calculo = calculos[h.id], fechas = [
      ...calculo.jornadas ?? calculo.dias ?? [],
      ...calculo.adelantos
    ].map((fila) => fila.fecha).filter(Boolean);
    if (fechas.length === 0) {
      return minimo;
    }
    const masAntigua = fechas.reduce((a, b) => a < b ? a : b);
    return !minimo || masAntigua < minimo ? masAntigua : minimo;
  }, null), exportarPlanilla = () => {
    if (conSaldo.length === 0) {
      return;
    }
    abrirPlanilla({
      titulo: esEmpleado ? "Planilla de empleados" : "Planilla de furgonetas",
      subtitulo: `${esEmpleado && ciclo === "mensual" ? "Mensual" : "Quincenal"} · Del ${ddmm(desdeReal ?? periodo.inicio)} al ${ddmm(periodo.fin)}`,
      columnas: ["Nombre", "Total antes de adelantos", "Adelantos", "A pagar"],
      filas: conSaldo.map((h) => [
        esEmpleado ? `${h.nombre} ${h.apellido}` : h.nombre,
        eur(calculos[h.id].totalDevengado),
        eur(calculos[h.id].totalAdelantos),
        eur(calculos[h.id].totalPagar)
      ]),
      total: conSaldo.reduce(
        (suma, h) => suma + calculos[h.id].totalPagar,
        0
      )
    });
  };
  return /* @__PURE__ */ jsxs(Fragment, { children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Ciclo de pago" }),
      esEmpleado ? /* @__PURE__ */ jsxs("div", { className: "flex gap-2 mb-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "pill",
            active: ciclo === "quincenal",
            onClick: () => {
              setCiclo("quincenal");
              setFase("idle");
            },
            children: "Quincenal"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "pill",
            active: ciclo === "mensual",
            onClick: () => {
              setCiclo("mensual");
              setFase("idle");
            },
            children: "Mensual"
          }
        )
      ] }) : /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3", children: "Las furgonetas solo tienen ciclo quincenal — no hay selector." }),
      /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 mb-1", children: [
        "Período activo: ",
        periodo.label,
        periodo.cerrado ? " · cerrado, listo para pagar" : " · todavía en curso"
      ] }),
      periodo.cerrado && /* @__PURE__ */ jsxs("div", { className: "mb-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            icon: /* @__PURE__ */ jsx(Check, { className: "w-4 h-4" }),
            onClick: () => actions2.confirmarCiclo(esEmpleado ? ciclo : "quincenal"),
            children: "Confirmar ciclo cerrado"
          }
        ),
        /* @__PURE__ */ jsx("p", { className: "mt-1.5 text-[11px] text-gray-500", children: "Avanza al ciclo siguiente. Sólo funciona cuando no queda nadie sin liquidar." })
      ] }),
      esEmpleado && ciclo === "mensual" && /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3", children: "Las listas de pago en efectivo son solo del ciclo quincenal. A los mensuales se les paga desde Escanear, uno a uno." }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "outline",
            icon: /* @__PURE__ */ jsx(Download, { className: "w-4 h-4" }),
            disabled: conSaldo.length === 0,
            onClick: exportarCSV,
            children: "Exportar a Excel"
          }
        ),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "dark",
            icon: /* @__PURE__ */ jsx(FileSpreadsheet, { className: "w-4 h-4" }),
            disabled: conSaldo.length === 0,
            onClick: exportarPlanilla,
            children: "Exportar planilla"
          }
        )
      ] }),
      conSaldo.length === 0 && /* @__PURE__ */ jsx("p", { className: "mt-2 text-[11px] text-gray-500 text-center", children: "sin datos para exportar" })
    ] }),
    esEmpleado && ciclo === "quincenal" && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Lista de pago quincenal" }),
      fase === "idle" && /* @__PURE__ */ jsxs(Fragment, { children: [
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "primary",
            icon: /* @__PURE__ */ jsx(Plus, { className: "w-4 h-4" }),
            onClick: () => {
              setQ("");
              setSeleccion(/* @__PURE__ */ new Set());
              setFase("seleccion");
            },
            children: "Generar lista"
          }
        ),
        /* @__PURE__ */ jsx("p", { className: "mt-2 text-[11px] text-gray-500 text-center", children: "Selecciona a los empleados con saldo pendiente y ejecuta el pago en efectivo." })
      ] }),
      fase === "seleccion" && /* @__PURE__ */ jsxs(Fragment, { children: [
        /* @__PURE__ */ jsxs("div", { className: "relative mb-3", children: [
          /* @__PURE__ */ jsx(Search, { className: "w-4 h-4 text-gray-500 absolute left-3 top-1/2 -translate-y-1/2" }),
          /* @__PURE__ */ jsx(
            Input,
            {
              type: "text",
              placeholder: "Buscar empleado…",
              value: q,
              onChange: (A) => setQ(A.target.value),
              className: "!pl-9"
            }
          )
        ] }),
        filtrados.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-6", children: q ? "Sin coincidencias." : "No hay empleados con pago pendiente." }) : /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-xl overflow-hidden", children: [
          /* @__PURE__ */ jsxs(
            "div",
            {
              className: "grid grid-cols-[auto_1fr_auto] gap-2 p-2 eyebrow text-gray-500",
              style: {
                background: colors.navyDark
              },
              children: [
                /* @__PURE__ */ jsx("span", {}),
                /* @__PURE__ */ jsx("span", { children: "Nombre" }),
                /* @__PURE__ */ jsx("span", { className: "text-right", children: "A pagar" })
              ]
            }
          ),
          filtrados.map((filtrado, H) => /* @__PURE__ */ jsxs(
            "label",
            {
              className: "grid grid-cols-[auto_1fr_auto] gap-2 p-2 border-t border-gray-100 items-center text-xs",
              style: {
                background: seleccion.has(filtrado.id) ? hexToRgba(colors.primary, 0.08) : H % 2 ? "#F8F8F6" : "#fff"
              },
              children: [
                /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "checkbox",
                    checked: seleccion.has(filtrado.id),
                    onChange: () => toggleSeleccion(filtrado.id)
                  }
                ),
                /* @__PURE__ */ jsxs(
                  "span",
                  {
                    className: "truncate flex items-center gap-1.5",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      esEmpleado ? `${filtrado.nombre} ${filtrado.apellido}` : filtrado.nombre,
                      esEmpleado && /* @__PURE__ */ jsx(
                        CodeBadge,
                        {
                          code: ciclo === "mensual" ? "M" : "Q",
                          size: 14
                        }
                      )
                    ]
                  }
                ),
                /* @__PURE__ */ jsxs(
                  "span",
                  {
                    className: "text-right font-semibold",
                    style: {
                      color: colors.navyDark
                    },
                    children: [
                      "€",
                      calculos[filtrado.id].totalPagar.toFixed(2)
                    ]
                  }
                )
              ]
            },
            filtrado.id
          ))
        ] }),
        /* @__PURE__ */ jsxs(
          "div",
          {
            className: "mt-3 grid grid-cols-[1fr_auto] gap-2 p-2 rounded-xl text-xs font-semibold",
            style: {
              background: hexToRgba(colors.primary, 0.1),
              color: colors.primary
            },
            children: [
              /* @__PURE__ */ jsxs("span", { children: [
                "Seleccionados (",
                seleccionados.length,
                ")"
              ] }),
              /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
                "€",
                totalSeleccionado.toFixed(2)
              ] })
            ]
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3 mt-4", children: [
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "outline",
              icon: /* @__PURE__ */ jsx(X, { className: "w-4 h-4" }),
              onClick: () => setFase("idle"),
              children: "Cancelar"
            }
          ),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "primary",
              icon: /* @__PURE__ */ jsx(Check, { className: "w-4 h-4" }),
              disabled: seleccionados.length === 0,
              onClick: () => setFase("encargado"),
              children: "Continuar"
            }
          )
        ] })
      ] }),
      fase === "encargado" && /* @__PURE__ */ jsxs(Fragment, { children: [
        /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-[1fr_auto] gap-2 p-2 mb-3 rounded-xl text-xs font-semibold",
            style: {
              background: hexToRgba(colors.primary, 0.1),
              color: colors.primary
            },
            children: [
              /* @__PURE__ */ jsxs("span", { children: [
                "A pagar (",
                seleccionados.length,
                ")"
              ] }),
              /* @__PURE__ */ jsxs("span", { className: "text-right", children: [
                "€",
                totalSeleccionado.toFixed(2)
              ] })
            ]
          }
        ),
        /* @__PURE__ */ jsx(
          Input,
          {
            label: "Nombre del encargado (quien reparte el efectivo)",
            type: "text",
            placeholder: "Nombre y apellidos",
            value: encargado,
            onChange: (A) => setEncargado(A.target.value)
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3 mt-4", children: [
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "outline",
              icon: /* @__PURE__ */ jsx(X, { className: "w-4 h-4" }),
              onClick: () => setFase("seleccion"),
              children: "Volver"
            }
          ),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "primary",
              icon: /* @__PURE__ */ jsx(Wallet, { className: "w-4 h-4" }),
              disabled: !encargado.trim(),
              onClick: generarLista,
              children: "Generar y pagar"
            }
          )
        ] })
      ] })
    ] }),
    esEmpleado && ciclo === "quincenal" && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Listas generadas · Quincenal" }),
      listas.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin listas generadas en este ciclo." }) : /* @__PURE__ */ jsx("div", { className: "space-y-2", children: listas.map((lista) => /* @__PURE__ */ jsxs(
        "div",
        {
          className: "border border-gray-100 rounded-xl p-3 bg-gradient-to-r from-white to-gray-50",
          children: [
            /* @__PURE__ */ jsxs(
              "button",
              {
                className: "w-full flex items-center justify-between",
                onClick: () => setListaAbierta(
                  listaAbierta === lista.id ? null : lista.id
                ),
                children: [
                  /* @__PURE__ */ jsxs("div", { className: "text-left flex items-center gap-2", children: [
                    /* @__PURE__ */ jsx(
                      "span",
                      {
                        className: "px-2 py-0.5 rounded-full eyebrow",
                        style: {
                          background: hexToRgba("#6E7370", 0.08),
                          color: "#6E7370"
                        },
                        children: lista.ciclo
                      }
                    ),
                    /* @__PURE__ */ jsxs("div", { children: [
                      /* @__PURE__ */ jsxs(
                        "p",
                        {
                          className: "text-xs font-semibold",
                          style: {
                            color: colors.navyDark
                          },
                          children: [
                            lista.periodo_inicio,
                            " – ",
                            lista.periodo_fin
                          ]
                        }
                      ),
                      lista.encargado && /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 mt-0.5", children: [
                        "Encargado: ",
                        lista.encargado
                      ] })
                    ] })
                  ] }),
                  /* @__PURE__ */ jsxs(
                    "p",
                    {
                      className: "text-xs font-semibold",
                      style: {
                        color: colors.primary
                      },
                      children: [
                        "€",
                        Number(lista.total_monto).toFixed(2)
                      ]
                    }
                  )
                ]
              }
            ),
            listaAbierta === lista.id && /* @__PURE__ */ jsxs("div", { className: "mt-3 pt-3 border-t border-gray-100 space-y-2", children: [
              lista.items.map((item, v) => /* @__PURE__ */ jsxs(
                "div",
                {
                  className: "flex justify-between text-[11px]",
                  style: {
                    color: colors.navyDark
                  },
                  children: [
                    /* @__PURE__ */ jsxs("span", { className: "flex items-center gap-1", children: [
                      item.nombre,
                      lista.ciclo && /* @__PURE__ */ jsx(
                        CodeBadge,
                        {
                          code: lista.ciclo === "mensual" ? "M" : "Q",
                          size: 13
                        }
                      )
                    ] }),
                    /* @__PURE__ */ jsxs("span", { className: "font-semibold", children: [
                      "€",
                      Number(item.total_pagado).toFixed(2)
                    ] })
                  ]
                },
                v
              )),
              /* @__PURE__ */ jsxs("div", { className: "pt-2 grid grid-cols-2 gap-2", children: [
                /* @__PURE__ */ jsx(
                  Button,
                  {
                    variant: "outline",
                    icon: /* @__PURE__ */ jsx(Printer, { className: "w-4 h-4" }),
                    onClick: () => abrirPlanilla({
                      titulo: `Lista de pago ${lista.ciclo}`,
                      subtitulo: `${lista.periodo_inicio} – ${lista.periodo_fin}${lista.encargado ? ` · Reparte: ${lista.encargado}` : ""}`,
                      columnas: ["Nombre", "Importe", "Firma"],
                      filas: lista.items.map((item) => [
                        item.nombre,
                        eur(item.total_pagado),
                        ""
                      ]),
                      total: lista.total_monto
                    }),
                    children: "Imprimir"
                  }
                ),
                /* @__PURE__ */ jsx(
                  Button,
                  {
                    variant: "danger",
                    icon: /* @__PURE__ */ jsx(Trash2, { className: "w-4 h-4" }),
                    onClick: () => {
                      esEmpleado ? actions2.cancelarListaEmpleados(lista.id) : actions2.cancelarListaFurgonetas(lista.id);
                      setListaAbierta(null);
                    },
                    children: "Cancelar"
                  }
                )
              ] })
            ] })
          ]
        },
        lista.id
      )) })
    ] })
  ] });
}
function VehiculoCard({ vehiculo, state: state2, onViewDetails }) {
  const calc = calcVehiculo(state2, vehiculo.id);
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-3", children: [
      /* @__PURE__ */ jsx(IconBubble, { icon: Truck, size: "md" }),
      /* @__PURE__ */ jsxs("div", { className: "flex-1 min-w-0 cursor-pointer", onClick: onViewDetails, children: [
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "font-semibold text-sm hover:opacity-80 transition-opacity",
            style: {
              color: colors.navyDark
            },
            children: vehiculo.nombre
          }
        ),
        /* @__PURE__ */ jsxs("p", { className: "text-gray-600 text-[11px]", children: [
          vehiculo.matricula ?? "—",
          " · ",
          vehiculo.plazas_totales,
          " plazas"
        ] })
      ] })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-1 mt-3 pt-3 border-t border-gray-100", children: [
      /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-lg px-3 py-1.5 text-center flex-1", children: [
        /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500", children: "Tarifa/plaza" }),
        /* @__PURE__ */ jsxs(
          "p",
          {
            className: "font-semibold text-xs",
            style: {
              color: colors.navyDark
            },
            children: [
              "€",
              vehiculo.tarifa_plaza
            ]
          }
        )
      ] }),
      /* @__PURE__ */ jsxs(
        "div",
        {
          className: "rounded-lg px-3 py-1.5 text-center flex-1",
          style: {
            background: "#FAF2F0"
          },
          children: [
            /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500", children: "Adelantos" }),
            /* @__PURE__ */ jsxs(
              "p",
              {
                className: "font-semibold text-xs",
                style: {
                  color: colors.danger
                },
                children: [
                  "€",
                  calc.totalAdelantos.toFixed(0)
                ]
              }
            )
          ]
        }
      )
    ] }),
    /* @__PURE__ */ jsx(Button, { variant: "dark", className: "mt-3", onClick: onViewDetails, children: "Ver adelantos y detalle" })
  ] });
}
function VehiculosTab({ state: state2, actions: actions2, onVerFicha }) {
  const [modalNuevo, setModalNuevo] = useState(false);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 sm:px-6 lg:px-8 pt-4 sm:pt-6 lg:pt-8 pb-6 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto space-y-4 lg:space-y-5", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Vehículos" }),
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3", children: "Todas las furgonetas cobran quincenal — ya no existe un tipo de pago a elegir." }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          icon: /* @__PURE__ */ jsx(Plus, { className: "w-4 h-4" }),
          onClick: () => setModalNuevo(true),
          children: "Añadir vehículo"
        }
      )
    ] }),
    /* @__PURE__ */ jsx("div", { className: "space-y-2", children: state2.vehiculos.length === 0 ? /* @__PURE__ */ jsx(Card, { children: /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-6", children: "No hay vehículos." }) }) : state2.vehiculos.map((vehiculo) => /* @__PURE__ */ jsx(
      VehiculoCard,
      {
        vehiculo,
        state: state2,
        onViewDetails: () => onVerFicha(vehiculo.id)
      },
      vehiculo.id
    )) }),
    /* @__PURE__ */ jsx(
      NuevoVehiculoModal,
      {
        open: modalNuevo,
        onClose: () => setModalNuevo(false),
        onSave: actions2.crearVehiculo
      }
    )
  ] });
}
const HOY = hoy();
const noop = () => {
};
const state = {
  trabajadores: [
    {
      id: "t1",
      nombre: "Ana",
      apellido: "Encargada",
      telefono: "600 000 001",
      cuenta: "ES00 0000 0000 0000 0000",
      payment_period: "quincenal",
      tarifa_hora: 10,
      es_encargado: true
    },
    {
      id: "t2",
      nombre: "Beto",
      apellido: "Peon",
      telefono: "600 000 002",
      cuenta: "",
      payment_period: "mensual",
      tarifa_hora: 9,
      es_encargado: false
    }
  ],
  vehiculos: [
    {
      id: "v1",
      nombre: "Furgo A",
      matricula: "1111-AAA",
      plazas_totales: 8,
      tarifa_plaza: 5,
      propietario: "Alfa SL"
    }
  ],
  jornadas: [
    {
      id: "j1",
      empleado_id: "t1",
      fecha: HOY,
      horas: 8,
      destajo: 0,
      tarifa: 10,
      fue_liquidado: false,
      origen: "campo",
      encargado_id: "t1",
      vehiculo_id: "v1",
      chofer: false,
      pago_id: null,
      parte_id: "p1"
    },
    {
      id: "j2",
      empleado_id: "t2",
      fecha: HOY,
      horas: 6,
      destajo: 12,
      tarifa: 9,
      fue_liquidado: false,
      origen: "central",
      encargado_id: null,
      vehiculo_id: null,
      chofer: false,
      pago_id: null,
      parte_id: "p0"
    }
  ],
  adelantos: [{ id: "a1", empleado_id: "t2", fecha: HOY, monto: 20 }],
  pagos: [
    {
      id: "pg1",
      empleado_id: "t1",
      created_at: HOY,
      periodo_inicio: HOY,
      periodo_fin: HOY,
      total_pagado: 120,
      dias: [{ id: "j0", fecha: HOY, horas: 8, destajo: 0, tarifa: 10 }]
    }
  ],
  plazasVehiculo: [
    {
      id: "pv1",
      vehiculo_id: "v1",
      fecha: HOY,
      plazas: 3,
      tarifa_aplicada: 5,
      editada_manual: false
    }
  ],
  adelantosVehiculo: [
    { id: "av1", vehiculo_id: "v1", concepto: "Espejo", monto: 40 }
  ],
  pagosVehiculo: [
    {
      id: "pv-pago",
      vehiculo_id: "v1",
      periodo_inicio: HOY,
      periodo_fin: HOY,
      total_devengado: 50,
      total_adelantos: 10,
      total_pagado: 40,
      dias: [{ id: "d1", fecha: HOY, plazas: 4, tarifa_aplicada: 5 }]
    }
  ],
  temporales: [
    {
      id: "tmp1",
      nombre_completo: "Eventual Uno",
      horas_trabajadas: 6,
      destajo: 0,
      // Su tarifa, copiada al crearlo: sin ella el reporte diario enseñaba €0
      // a quien trabaja a horas.
      tarifa_hora: 8,
      fecha: HOY,
      vehiculo_id: "v1",
      encargado_id: "t1"
    }
  ],
  listasEmpleados: [
    {
      id: "l1",
      ciclo: "quincenal",
      periodo_inicio: HOY,
      periodo_fin: HOY,
      encargado: "Ana Encargada",
      total_monto: 120,
      items: [
        {
          empleado_id: "t1",
          vehiculo_id: null,
          nombre: "Ana Encargada",
          total_pagado: 120
        }
      ]
    }
  ],
  listasFurgonetas: [],
  pinesEncargado: [
    {
      id: "t1",
      empleado_id: "t1",
      nombre: "Ana Encargada",
      ultimos: "42",
      // Los de antes de 0020 solo tienen los dos ultimos digitos.
      pin: "••42",
      // Desde 0021 `expira_at` llega asi: el PIN no caduca. `new Date` no lo
      // sabe leer, y la pantalla no debe pintar "Invalid Date".
      expira_at: "infinity"
    }
  ],
  tarifaTemporal: 8,
  umbralChofer: 7,
  plusChofer: 6,
  periodos: {
    quincenal: { inicio: HOY, fin: HOY, label: "Del 01/08 al 15/08" },
    mensual: { inicio: HOY, fin: HOY, label: "Del 01/08 al 31/08" }
  }
};
const actions = new Proxy({}, { get: () => () => Promise.resolve() });
const vehiculosCampo = [{ id: "v1", nombre: "Furgo A", plazas: 8 }];
const personasCampo = [
  { id: "t1", nombre: "Ana Encargada", ciclo: "Q" },
  { id: "t2", nombre: "Beto Peon", ciclo: "M" }
];
const registrosCampo = {
  [HOY]: {
    v1: {
      // Dos cosas distintas desde 0017: `encargado` es quien lleva la insignia
      // a bordo (opcional) y `registradoPor` es de quién es el parte.
      encargado: "t1",
      registradoPor: "t1",
      chofer: "t2",
      pasajeros: [],
      horasRoles: {
        t1: { horas: 8, destajo: 0 },
        t2: { horas: 8, destajo: 0 }
      },
      // Ocupan plaza y salen en la tarjeta, con horas y destajo como cualquiera.
      temporales: [
        { id: "tmp1", nombre: "Eventual Uno", horas: 6, destajo: 0 }
      ]
    }
  }
};
const casos = [
  [
    "PinLogin",
    /* @__PURE__ */ jsx(AuthProvider, { children: /* @__PURE__ */ jsx(PinLogin, { onOpenCentral: noop }) }),
    ["ESTAJOS", "Introduce tu PIN de encargado", "Acceso Central"]
  ],
  [
    "LoginCentral",
    /* @__PURE__ */ jsx(AuthProvider, { children: /* @__PURE__ */ jsx(LoginCentral, { onCancel: noop }) }),
    ["Acceso de administrador", "Contraseña"]
  ],
  [
    "CampoInicio",
    /* @__PURE__ */ jsx(
      CampoInicio,
      {
        registrosCampo,
        vehiculos: vehiculosCampo,
        personas: personasCampo,
        onLogout: noop,
        onAbrirRegistro: noop
      }
    ),
    [
      "Parte del día",
      "Registrar furgoneta",
      "Furgo A",
      "Temporales",
      "Eventual Uno",
      // Dos en nómina más un temporal: la furgoneta cobra tres plazas.
      ">3</span>/"
    ]
  ],
  [
    "NuevoRegistroWizard",
    /* @__PURE__ */ jsx(
      NuevoRegistroWizard,
      {
        registrosCampo: {},
        vehiculos: vehiculosCampo,
        personas: personasCampo,
        encargadoId: "t1",
        onFinalizar: noop,
        onCancel: noop
      }
    ),
    ["Furgoneta", "Equipo", "Enviar", "Día del parte", "Elige tu furgoneta"]
  ],
  // La furgoneta que ya tiene parte tiene dos caras: quien lo registró puede
  // entrar a acompletar los ceros, el resto la ve bloqueada y con nombre.
  [
    "NuevoRegistroWizard · parte propio",
    /* @__PURE__ */ jsx(
      NuevoRegistroWizard,
      {
        registrosCampo,
        vehiculos: vehiculosCampo,
        personas: personasCampo,
        encargadoId: "t1",
        onFinalizar: noop,
        onCompletar: noop,
        onCancel: noop
      }
    ),
    ["Elige tu furgoneta", "Acompletar jornada"]
  ],
  [
    "NuevoRegistroWizard · parte de otro",
    /* @__PURE__ */ jsx(
      NuevoRegistroWizard,
      {
        registrosCampo,
        vehiculos: vehiculosCampo,
        personas: personasCampo,
        encargadoId: "t9",
        onFinalizar: noop,
        onCompletar: noop,
        onCancel: noop
      }
    ),
    ["Elige tu furgoneta", "Registrada por Ana Encargada"]
  ],
  // Al dar de alta salen los dos interruptores; acompletando, ninguno: ahí
  // sólo se rellenan ceros, los roles ya están puestos.
  [
    "JornadaModal · alta",
    /* @__PURE__ */ jsx(
      JornadaModal,
      {
        open: true,
        nombre: "Beto Peon",
        choferTomado: false,
        encargadoTomado: false,
        onCancel: noop,
        onConfirm: noop
      }
    ),
    [
      "Jornada de",
      "Conduce la furgoneta",
      "Va de encargado",
      "Horas",
      "Destajo",
      "Añadir"
    ]
  ],
  [
    "JornadaModal · acompletar",
    /* @__PURE__ */ jsx(
      JornadaModal,
      {
        open: true,
        nombre: "Beto Peon",
        acompletar: { horas: 8, destajo: 0 },
        onCancel: noop,
        onConfirm: noop
      }
    ),
    ["Acompletar jornada de", "8h", "Guardar"]
  ],
  [
    "EscanearTab",
    /* @__PURE__ */ jsx(EscanearTab, { state, actions }),
    ["Buscar trabajador"]
  ],
  [
    "ReporteDiarioTab",
    /* @__PURE__ */ jsx(ReporteDiarioTab, { state, actions }),
    [
      "Reporte Diario",
      "Registro Central",
      "Furgo A",
      "Total",
      // El temporal a 6h por €8: lo que hay que darle, no €0.00.
      "€48.00"
    ]
  ],
  [
    "ResumenTab",
    /* @__PURE__ */ jsx(ResumenTab, { state, actions }),
    [
      "Resumen General",
      "Resumen Furgonetas",
      "Ciclo de pago",
      "Del 01/08 al 15/08"
    ]
  ],
  [
    "RegistrosTab",
    /* @__PURE__ */ jsx(RegistrosTab, { state, actions, onVerFicha: noop }),
    ["Añadir trabajador", "Generar PIN de encargados", "••42"]
  ],
  [
    "VehiculosTab",
    /* @__PURE__ */ jsx(VehiculosTab, { state, actions, onVerFicha: noop }),
    ["Añadir vehículo", "Furgo A"]
  ],
  ["ConfigTab", /* @__PURE__ */ jsx(ConfigTab, { actions }), ["Cambiar contraseña"]],
  [
    "FichaTrabajador",
    /* @__PURE__ */ jsx(FichaTrabajador, { id: "t1", state, actions, onBack: noop }),
    ["Ana", "Saldo neto", "Dar de baja"]
  ],
  [
    "FichaVehiculo",
    /* @__PURE__ */ jsx(FichaVehiculo, { id: "v1", state, actions, onBack: noop }),
    ["Furgo A", "Tarifa/Plaza", "Nómina Actual"]
  ],
  [
    "NuevoTrabajadorModal",
    /* @__PURE__ */ jsx(NuevoTrabajadorModal, { open: true, onClose: noop, actions }),
    ["Nuevo Trabajador", "Pago por hora"]
  ],
  [
    "NuevoVehiculoModal",
    /* @__PURE__ */ jsx(NuevoVehiculoModal, { open: true, onClose: noop, onSave: noop }),
    ["Nuevo Vehículo", "Tarifa por plaza"]
  ],
  [
    "TemporalesModal",
    /* @__PURE__ */ jsx(TemporalesModal, { open: true, onClose: noop, state, actions }),
    ["Ver temporales", "Tarifa de temporales", "Eventual Uno"]
  ],
  [
    "ConfigChoferModal",
    /* @__PURE__ */ jsx(ConfigChoferModal, { open: true, onClose: noop, state, actions }),
    ["Configurar chofer", "Umbral", "Plus por conducir"]
  ],
  [
    "GenerarPinesModal",
    /* @__PURE__ */ jsx(GenerarPinesModal, { open: true, onClose: noop, state, actions }),
    ["Generar PIN de encargados", "PINs activos", "••42", "Ana", "No caduca"]
  ]
];
let fallos = 0;
for (const [nombre, elemento, textos] of casos) {
  try {
    const html = renderToStaticMarkup(elemento);
    for (const texto of textos) {
      assert.ok(html.includes(texto), `falta "${texto}"`);
    }
    const HTML_CORTAS = new Set(
      "a b i p q s u br dd dl dt em h1 h2 h3 h4 h5 h6 hr li ol rp rt td th tr ul".split(
        " "
      )
    );
    for (const [, etiqueta] of html.matchAll(/<([a-z][a-z0-9]?)[\s/>]/g)) {
      assert.ok(
        HTML_CORTAS.has(etiqueta),
        `etiqueta desconocida <${etiqueta}>`
      );
    }
    if (nombre === "GenerarPinesModal" || nombre === "RegistrosTab") {
      assert.ok(
        !/\b\d{4}\b(?![-/])/.test(html.replace(/\d{4}-\d{2}-\d{2}/g, "")),
        "PIN en claro"
      );
    }
    console.log(`ok   ${nombre}`);
  } catch (err) {
    fallos++;
    console.log(`FAIL ${nombre}: ${err.message}`);
  }
}
console.log(
  fallos === 0 ? `
${casos.length} pantallas OK` : `
${fallos} fallo(s)`
);
process.exit(fallos === 0 ? 0 : 1);
