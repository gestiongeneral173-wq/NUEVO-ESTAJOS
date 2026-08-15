import { jsx, jsxs, Fragment } from "react/jsx-runtime";
import assert from "node:assert/strict";
import { renderToStaticMarkup } from "react-dom/server";
import { createContext, useState, useCallback, useEffect, useContext, useMemo } from "react";
import { createClient } from "@supabase/supabase-js";
import { X, ChevronUp, ChevronDown, CircleUser, ShieldCheck, ArrowLeft, LogOut, Calendar, Plus, Search, Check, Trash2, Send, Delete, Pen, EyeOff, Eye, TrendingDown, Wallet, UserX, Copy, KeyRound, Settings, Clock, ChevronRight, Truck, Users, Download, FileSpreadsheet, Printer } from "lucide-react";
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
  if (codigo === "42501" || codigo === "PGRST301") return "No tienes permiso para hacer eso.";
  if (codigo === "23505") return "Ya existe un registro igual.";
  if (codigo === "23503") return "No se puede: hay datos que dependen de esto.";
  if (codigo === "23514") return "Algún dato no es válido.";
  if (codigo === "PGRST116") return "No se encontró el registro.";
  return error.message || "Ha ocurrido un error.";
}
function ok({ data, error }) {
  if (error) throw new Error(mensajeDeError(error));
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
    const { data, error } = await supabase.from("perfiles").select("user_id, org_id, rol, trabajador_id, activo, organizaciones(nombre)").eq("user_id", userId).maybeSingle();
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
    const { data: sub } = supabase.auth.onAuthStateChange(async (_evento, s) => {
      const p = s ? await cargarPerfil(s.user.id) : null;
      if (!vivo) return;
      setSesion(s ?? null);
      setPerfil(p);
      setCargando(false);
    });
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
      const { data, error } = await supabase.functions.invoke("campo-login", { body: { pin } });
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
          email: data.correo,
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
  return /* @__PURE__ */ jsx(AuthContext.Provider, { value: { sesion, perfil, cargando, entrarCentral, entrarConPin, salir }, children });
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
function AvatarIcon({ size = 28, tone = "navy", icon = CircleUser }) {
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
        "n",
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
      className: `bg-white rounded-xl p-5 border ${className}`,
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
        className: `w-full min-h-[46px] px-3.5 bg-white border rounded-lg text-sm outline-none focus:border-emerald-600 transition-colors placeholder:text-gray-400 ${className}`,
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
function IconBubble({ icon, size = "md", shape = "circle" }) {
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
        "e",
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
function Accordion({ title, color = "green", children, defaultOpen = false }) {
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
              /* @__PURE__ */ jsx("p", { className: "font-semibold text-sm", style: { color: colors.navyDark }, children: "Acceso de administrador" }),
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
              error && /* @__PURE__ */ jsx("p", { className: "text-[11px] text-center", style: { color: colors.danger }, children: error }),
              /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 pt-1", children: [
                /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onCancel, children: "Cancelar" }),
                /* @__PURE__ */ jsx(Button, { variant: "dark", type: "submit", disabled: entrando || !correo.trim() || !password, children: entrando ? "Entrando…" : "Entrar" })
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
  var _a, _b;
  const filas = [];
  const vistos = /* @__PURE__ */ new Set();
  if (roster.encargado) {
    const roles = ["E"];
    if (roster.chofer === roster.encargado) roles.push("C");
    filas.push({ id: roster.encargado, roles, ...(_a = roster.horasRoles) == null ? void 0 : _a[roster.encargado] });
    vistos.add(roster.encargado);
  }
  if (roster.chofer && !vistos.has(roster.chofer)) {
    filas.push({ id: roster.chofer, roles: ["C"], ...(_b = roster.horasRoles) == null ? void 0 : _b[roster.chofer] });
    vistos.add(roster.chofer);
  }
  for (const pasajero of roster.pasajeros || []) {
    filas.push({ id: pasajero.id, roles: [], horas: pasajero.horas, destajo: pasajero.destajo });
  }
  return filas;
}
function calcEmpleado(state2, empleadoId) {
  const jornadas = state2.jornadas.filter((j) => j.empleado_id === empleadoId && !j.fue_liquidado);
  const adelantos = state2.adelantos.filter((a) => a.empleado_id === empleadoId);
  const totalDevengado = jornadas.reduce(
    (total, j) => total + j.horas * j.tarifa + Number(j.destajo),
    0
  );
  const totalAdelantos = adelantos.reduce((total, a) => total + Number(a.monto), 0);
  return {
    jornadas,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos
  };
}
function saldoEmpleado(state2, empleadoId) {
  return calcEmpleado(state2, empleadoId).totalPagar;
}
function calcVehiculo(state2, vehiculoId) {
  const dias = state2.plazasVehiculo.filter((d) => d.vehiculo_id === vehiculoId);
  const adelantos = state2.adelantosVehiculo.filter((a) => a.vehiculo_id === vehiculoId);
  const totalDevengado = dias.reduce((total, d) => total + d.plazas * d.tarifa_aplicada, 0);
  const totalAdelantos = adelantos.reduce((total, a) => total + Number(a.monto), 0);
  return {
    dias,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos
  };
}
function FurgonetaCard({ furgoneta, roster, personas }) {
  const filas = rosterToList(roster), totalHoras = filas.reduce((s, fila) => s + (fila.horas || 0), 0), totalDestajo = filas.reduce((s, fila) => s + (fila.destajo || 0), 0);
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
            /* @__PURE__ */ jsx("span", { className: "cifra", children: filas.length }),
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
      ] }, fila.id)) })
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
function AppHeader({ title = "ESTAJOS", subtitle, onLogout, backTo, right }) {
  return /* @__PURE__ */ jsxs(
    "header",
    {
      className: "px-3 flex items-center justify-between sticky top-0 z-30 bg-white border-b",
      style: {
        borderColor: colors.line,
        paddingTop: "calc(0.55rem + env(safe-area-inset-top, 0px))",
        paddingBottom: "0.55rem"
      },
      children: [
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
      ]
    }
  );
}
const hoy = () => (/* @__PURE__ */ new Date()).toISOString().slice(0, 10);
function formatFecha(fecha) {
  if (!fecha) return "—";
  const texto = (/* @__PURE__ */ new Date(fecha + "T00:00:00")).toLocaleDateString("es-ES", {
    day: "numeric",
    month: "long",
    year: "numeric"
  });
  return fecha === hoy() ? `Hoy · ${texto}` : texto;
}
const normalizar = (texto) => (texto || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
function eur(n) {
  return `€${Number(n || 0).toFixed(2)}`;
}
let secuencia = 0;
const idLocal = () => `tmp-${++secuencia}`;
function CampoInicio({ registrosCampo: registrosCampo2, vehiculos, personas, onLogout, onAbrirRegistro }) {
  const HOY2 = hoy();
  const [fecha, setFecha] = useState(HOY2), delDia = registrosCampo2[fecha] || {}, cerradas = vehiculos.filter((vehiculo) => delDia[vehiculo.id]), pendientes = vehiculos.filter((vehiculo) => !delDia[vehiculo.id]), totalPersonas = cerradas.reduce((i, cerrada) => i + rosterToList(delDia[cerrada.id]).length, 0);
  return /* @__PURE__ */ jsxs(
    "div",
    {
      className: "min-h-screen pb-28",
      style: {
        background: colors.appBg
      },
      children: [
        /* @__PURE__ */ jsx(AppHeader, { onLogout }),
        /* @__PURE__ */ jsxs("div", { className: "px-4 pt-7 max-w-md sm:max-w-2xl lg:max-w-4xl mx-auto", children: [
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
                  "div",
                  {
                    className: "w-10 h-10 rounded-xl border flex items-center justify-center bg-white pointer-events-none",
                    style: {
                      borderColor: colors.line,
                      color: colors.navyDark
                    },
                    children: /* @__PURE__ */ jsx(Calendar, { className: "w-4 h-4" })
                  }
                ),
                /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "date",
                    value: fecha,
                    max: HOY2,
                    "aria-label": "Ver fecha anterior",
                    onChange: (i) => setFecha(i.target.value || HOY2),
                    className: "absolute inset-0 w-10 h-10 opacity-0 cursor-pointer"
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
          ] }) : /* @__PURE__ */ jsx("div", { className: "grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3", children: cerradas.map((cerrada) => /* @__PURE__ */ jsx(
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
            className: "fixed bottom-0 inset-x-0 z-20 px-4 pt-4",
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
function JornadaModal({ open, nombre, choferTomado, onCancel, onConfirm }) {
  const [horas, setHoras] = useState("8");
  const [destajo, setDestajo] = useState("0");
  const [esChofer, setEsChofer] = useState(false);
  useEffect(() => {
    if (!open) return;
    setHoras("8");
    setDestajo("0");
    setEsChofer(false);
  }, [open]);
  if (!open) return null;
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
                children: "Jornada de"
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
            /* @__PURE__ */ jsxs(
              "button",
              {
                type: "button",
                onClick: () => !choferTomado && setEsChofer((v) => !v),
                disabled: choferTomado,
                className: "w-full rounded-xl p-2.5 flex items-center gap-2 mb-4 transition-all active:scale-[0.98] disabled:opacity-40 disabled:cursor-not-allowed",
                style: {
                  border: `1px solid ${esChofer ? colors.navyDark : colors.line}`,
                  background: "#fff"
                },
                children: [
                  /* @__PURE__ */ jsx(CodeBadge, { code: "C", size: 20 }),
                  /* @__PURE__ */ jsx("span", { className: "text-[13px] font-medium", style: { color: colors.navyDark }, children: choferTomado ? "Chofer ya asignado" : "Conduce" })
                ]
              }
            ),
            /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
              /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Horas",
                  type: "number",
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
                  inputMode: "decimal",
                  value: destajo,
                  onChange: (u) => setDestajo(u.target.value),
                  className: "cifra"
                }
              )
            ] }),
            /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-2 mt-5", children: [
              /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onCancel, children: "Cancelar" }),
              /* @__PURE__ */ jsx(
                Button,
                {
                  variant: "primary",
                  onClick: () => onConfirm(parseFloat(horas) || 0, parseFloat(destajo) || 0, esChofer ? ["C"] : []),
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
          className: "w-full pl-9 pr-9 py-2.5 bg-gray-50 border border-gray-200 rounded-xl text-sm outline-none focus:ring-2 focus:ring-emerald-400 focus:border-transparent transition-all",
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
  const [nombre, setNombre] = useState(""), [destajo, setDestajo] = useState("0");
  useEffect(() => {
    open && (setNombre(""), setDestajo("0"));
  }, [open]);
  if (!open) {
    return null;
  }
  const valido = nombre.trim().length > 0;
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
              /* @__PURE__ */ jsx(
                Input,
                {
                  label: "Destajo €",
                  type: "number",
                  inputMode: "decimal",
                  value: destajo,
                  onChange: (u) => setDestajo(u.target.value),
                  className: "cifra"
                }
              )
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
                  onClick: () => onConfirm(nombre.trim(), parseFloat(destajo) || 0),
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
  onCancel
}) {
  const [fecha, setFecha] = useState(hoy()), [vehiculoId, setVehiculoId] = useState(null), [cerrado, setCerrado] = useState(false), [equipo, setEquipo] = useState([]), [pendiente, setPendiente] = useState(null), [enviado, setEnviado] = useState(false), [temporales, setTemporales] = useState([]), [modalTemporal, setModalTemporal] = useState(false), registrosDelDia = registrosCampo2[fecha] || {}, ocupados = useMemo(() => {
    const z = /* @__PURE__ */ new Set();
    Object.values(registrosDelDia).forEach((valu) => {
      valu.encargado && z.add(valu.encargado);
      valu.chofer && z.add(valu.chofer);
      (valu.pasajeros || []).forEach((te) => z.add(te.id));
    });
    return z;
  }, [registrosDelDia]), yaEnEquipo = new Set(equipo.map((z) => z.id)), disponibles = personas.filter(
    (persona) => !ocupados.has(persona.id) && !yaEnEquipo.has(persona.id)
  ), encargado = equipo.find((z) => z.id === encargadoId) || null, chofer = equipo.find((z) => z.roles.includes("C")) || null, rolesDe = (miembro) => [...miembro.id === encargadoId ? ["E"] : [], ...miembro.roles];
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
  }, quitarDelEquipo = (z) => setEquipo((q) => q.filter((te) => te.id !== z)), vehiculo = vehiculos.find((z) => z.id === vehiculoId), puedeEnviar = !!chofer, enviarParte = () => {
    const z = equipo.filter((te) => te.roles.length === 0 && te.id !== encargadoId).map((te) => ({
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
    onFinalizar(fecha, vehiculoId, {
      encargado: (encargado == null ? void 0 : encargado.id) ?? null,
      chofer: (chofer == null ? void 0 : chofer.id) ?? null,
      pasajeros: z,
      horasRoles: q,
      temporales: temporales.map((temporal) => ({
        nombre: temporal.nombre,
        destajo: temporal.destajo
      }))
    });
    setEnviado(true);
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
  return /* @__PURE__ */ jsxs("div", { className: "flex-1 overflow-y-auto px-4 py-4 space-y-3 max-w-md sm:max-w-xl mx-auto w-full", children: [
    /* @__PURE__ */ jsx("div", { className: "flex items-end gap-2 pb-1", children: pasos.map((z, q) => {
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
          "Paso anterior"
        ]
      }
    ),
    /* @__PURE__ */ jsxs("div", { className: "relative", children: [
      /* @__PURE__ */ jsxs(Card, { className: "flex items-center gap-3 !py-4", children: [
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
      ] }),
      /* @__PURE__ */ jsx(
        "input",
        {
          type: "date",
          value: fecha,
          "aria-label": "Día del parte",
          onChange: (z) => {
            setFecha(z.target.value);
            setVehiculoId(null);
            setEquipo([]);
            setCerrado(false);
            setTemporales([]);
          },
          className: "absolute inset-0 w-full h-full opacity-0 cursor-pointer"
        }
      )
    ] }),
    !vehiculoId && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Elige tu furgoneta" }),
      /* @__PURE__ */ jsx("div", { className: "grid grid-cols-2 gap-2", children: vehiculos.map((z) => {
        const q = !!registrosDelDia[z.id], te = vehiculoId === z.id;
        return /* @__PURE__ */ jsxs(
          "button",
          {
            disabled: q,
            onClick: () => {
              setVehiculoId(z.id);
              setEquipo([]);
              setCerrado(false);
              setTemporales([]);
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
                  children: q ? "Ya registrada hoy" : "Libre"
                }
              )
            ]
          },
          z.id
        );
      }) })
    ] }),
    vehiculoId && !cerrado && /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Agregar personal" }),
      /* @__PURE__ */ jsx(PersonaPicker, { personas: disponibles, buscador: true, onPick: elegirPersona }),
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
                  "€",
                  temporal.destajo
                ]
              }
            ),
            /* @__PURE__ */ jsx(
              "button",
              {
                onClick: () => setTemporales((q) => q.filter((te) => te.id !== temporal.id)),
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
      equipo.length > 0 && /* @__PURE__ */ jsx(Button, { variant: "outline", className: "mt-3", onClick: () => setCerrado(true), children: "Ya están todos" })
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
          disabled: !puedeEnviar,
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
        onCancel: () => setPendiente(null),
        onConfirm: confirmarJornada
      }
    ),
    /* @__PURE__ */ jsx(
      TemporalModal,
      {
        open: modalTemporal,
        onCancel: () => setModalTemporal(false),
        onConfirm: (z, q) => {
          setTemporales((te) => [
            ...te,
            {
              id: idLocal(),
              nombre: z,
              destajo: q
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
    if (pin.length !== 4 || comprobando) return;
    let cancelado = false;
    setComprobando(true);
    entrarConPin(pin).catch((e) => {
      if (cancelado) return;
      setError(e.message);
      setShake(true);
      setTimeout(() => {
        if (cancelado) return;
        setShake(false);
        setPin("");
      }, 420);
    }).finally(() => {
      if (!cancelado) setComprobando(false);
    });
    return () => {
      cancelado = true;
    };
  }, [pin, entrarConPin, comprobando]);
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
        /* @__PURE__ */ jsx("h1", { className: "font-semibold text-[15px] tracking-[0.3em]", style: { color: colors.navyDark }, children: "ESTAJOS" }),
        /* @__PURE__ */ jsx(
          "p",
          {
            className: "text-[13px] mt-3 text-center min-h-[18px] px-6",
            style: { color: error ? colors.danger : colors.muted },
            children: comprobando ? "Comprobando…" : error ?? "Introduce tu PIN de encargado"
          }
        ),
        /* @__PURE__ */ jsx("div", { className: `flex gap-2.5 my-9 ${shake ? "animate-[shake_0.4s]" : ""}`, children: [0, 1, 2, 3].map((i) => /* @__PURE__ */ jsx(
          "div",
          {
            className: "w-2 h-2 rounded-full transition-all",
            style: { background: i < pin.length ? colors.navyDark : colors.line }
          },
          i
        )) }),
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
function FichaTrabajador({ id, state: state2, actions: actions2, onBack }) {
  const { trabajadores, pagos } = state2, trabajador = trabajadores.find((T) => T.id === id), [editando, setEditando] = useState(false), [form, setForm] = useState(
    trabajador ? {
      ...trabajador
    } : {}
  ), [montoAdelanto, setMontoAdelanto] = useState(""), [adelantoEditando, setAdelantoEditando] = useState(null), [valorAdelanto, setValorAdelanto] = useState(""), [confirmAdelanto, setConfirmAdelanto] = useState(null), [jornadaEditando, setJornadaEditando] = useState(null), [borradorJornada, setBorradorJornada] = useState({
    horas: "",
    destajo: ""
  }), [confirmBaja, setConfirmBaja] = useState(false), [tarifaOculta, setTarifaOculta] = useState(false), [pagoAbierto, setPagoAbierto] = useState(null);
  if (!trabajador) {
    return /* @__PURE__ */ jsx("div", { className: "px-4 pt-8 max-w-md mx-auto", children: /* @__PURE__ */ jsxs(Card, { children: [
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
      /* @__PURE__ */ jsx(Button, { variant: "outline", icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }), onClick: onBack, children: "Volver a registros" })
    ] }) });
  }
  const pend = calcEmpleado(state2, id), saldo = saldoEmpleado(state2, id), pagosDelTrabajador = pagos.filter((pago) => pago.empleado_id === id), resumenBaja = {
    total_devengado: pend.totalDevengado,
    total_adelantos: pend.totalAdelantos,
    monto_neto: saldo
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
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
            /* @__PURE__ */ jsx(CodeBadge, { code: trabajador.payment_period === "mensual" ? "M" : "Q" })
          ] }),
          /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-xs mt-1", children: trabajador.telefono }),
          /* @__PURE__ */ jsxs("p", { className: "text-gray-500 text-[11px] mt-0.5", children: [
            "Cuenta: ",
            trabajador.cuenta || "sin registrar"
          ] })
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
              className: "w-full mt-1.5 px-4 py-3 bg-gray-50 border border-gray-200 rounded-xl text-sm outline-none",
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
            label: "Tarifa/hora (€)",
            type: "number",
            value: form.tarifa_hora,
            onChange: (T) => setForm({
              ...form,
              tarifa_hora: T.target.value
            })
          }
        ),
        /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
          /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setEditando(false), children: "Cancelar" }),
          /* @__PURE__ */ jsx(
            Button,
            {
              variant: "primary",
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
        /* @__PURE__ */ jsx("div", { className: "grid grid-cols-6 gap-1 pb-2 border-b border-gray-100", children: ["Fecha", "Horas", "Destajo", "Tarifa", "Subtotal", ""].map((T, XVar) => /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500 text-center first:text-left", children: T }, XVar)) }),
        pend.jornadas.map((jornada) => {
          const XVar = jornadaEditando === jornada.id, we = jornada.horas * jornada.tarifa + Number(jornada.destajo);
          return /* @__PURE__ */ jsxs(
            "div",
            {
              className: "grid grid-cols-6 gap-1 py-1.5 border-b border-gray-50 last:border-0 items-center",
              children: [
                /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-[11px]",
                    style: {
                      color: colors.navyDark
                    },
                    children: jornada.fecha
                  }
                ),
                XVar ? /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    autoFocus: true,
                    value: borradorJornada.horas,
                    onChange: (A) => setBorradorJornada({
                      ...borradorJornada,
                      horas: A.target.value
                    }),
                    className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-[11px] text-center"
                  }
                ) : /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: jornada.horas
                  }
                ),
                XVar ? /* @__PURE__ */ jsx(
                  "input",
                  {
                    type: "number",
                    value: borradorJornada.destajo,
                    onChange: (A) => setBorradorJornada({
                      ...borradorJornada,
                      destajo: A.target.value
                    }),
                    className: "w-full px-1 py-0.5 bg-gray-50 border border-gray-200 rounded text-[11px] text-center"
                  }
                ) : /* @__PURE__ */ jsx(
                  "p",
                  {
                    className: "text-[11px] text-center",
                    style: {
                      color: colors.navyDark
                    },
                    children: eur(jornada.destajo)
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
                  /* @__PURE__ */ jsx("button", { onClick: () => setJornadaEditando(null), className: "text-gray-500", children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" }) })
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
            placeholder: "Monto (€)",
            value: montoAdelanto,
            onChange: (T) => setMontoAdelanto(T.target.value),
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
              actions2.registrarAdelanto(id, parseFloat(montoAdelanto) || 0);
              setMontoAdelanto("");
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
                /* @__PURE__ */ jsx("button", { onClick: () => setAdelantoEditando(null), className: "text-gray-500", children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" }) })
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
    /* @__PURE__ */ jsx(Accordion, { title: `Nóminas Anteriores (${pagosDelTrabajador.length})`, color: "green", children: pagosDelTrabajador.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin pagos registrados." }) : /* @__PURE__ */ jsx("div", { className: "space-y-2", children: pagosDelTrabajador.map((T) => /* @__PURE__ */ jsxs("div", { className: "border-b border-gray-50 last:border-0", children: [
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
        /* @__PURE__ */ jsx("div", { className: "grid grid-cols-6 gap-1 bg-gray-50 p-2 eyebrow text-gray-600", children: ["Fecha", "Horas", "Destajo", "Tarifa", "Subtotal", ""].map(
          (XVar, H) => /* @__PURE__ */ jsx(
            "p",
            {
              className: "eyebrow text-gray-500 text-center first:text-left",
              children: XVar
            },
            H
          )
        ) }),
        T.dias.map((XVar) => /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-6 gap-1 p-2 border-t border-gray-100 text-[11px] items-center",
            style: {
              color: colors.navyDark
            },
            children: [
              /* @__PURE__ */ jsx("span", { children: XVar.fecha }),
              /* @__PURE__ */ jsx("span", { className: "text-center", children: XVar.horas }),
              /* @__PURE__ */ jsxs("span", { className: "text-center", children: [
                "€",
                XVar.destajo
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
    ] }, T.id)) }) }),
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
                  confirmAdelanto.tipo === "editar" ? (actions2.editarAdelanto(confirmAdelanto.id, confirmAdelanto.monto), setAdelantoEditando(null)) : actions2.eliminarAdelanto(confirmAdelanto.id);
                  setConfirmAdelanto(null);
                },
                children: "Confirmar"
              }
            )
          ] })
        ] })
      }
    ),
    /* @__PURE__ */ jsx(Sheet, { open: confirmBaja, title: "Confirmar baja", onClose: () => setConfirmBaja(false), children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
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
    ] }) })
  ] });
}
function FichaVehiculo({ id, state: state2, actions: actions2, onBack }) {
  const vehiculo = state2.vehiculos.find((j) => j.id === id), [editando, setEditando] = useState(false), [form, setForm] = useState(
    vehiculo ? {
      ...vehiculo
    } : {}
  ), [nuevoAdelanto, setNuevoAdelanto] = useState({
    concepto: "",
    monto: ""
  }), [accionAdelanto, setAccionAdelanto] = useState(null), [plazasEditando, setPlazasEditando] = useState(null), [valorPlazas, setValorPlazas] = useState(""), [confirmBaja, setConfirmBaja] = useState(false), [confirmPago, setConfirmPago] = useState(false), [tarifaOculta, setTarifaOculta] = useState(false), [pagoAbierto, setPagoAbierto] = useState(null);
  if (!vehiculo) {
    return /* @__PURE__ */ jsx("div", { className: "px-4 pt-8 max-w-md mx-auto", children: /* @__PURE__ */ jsxs(Card, { children: [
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
      /* @__PURE__ */ jsx(Button, { variant: "outline", icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }), onClick: onBack, children: "Volver a vehículos" })
    ] }) });
  }
  const calc = calcVehiculo(state2, id), pagosDelVehiculo = state2.pagosVehiculo.filter((j) => j.vehiculo_id === id);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2 mb-4", children: [
        /* @__PURE__ */ jsx("button", { onClick: onBack, className: "text-gray-600 hover:text-gray-700", children: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }) }),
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
            value: form.tarifa_plaza,
            onChange: (j) => setForm({
              ...form,
              tarifa_plaza: j.target.value
            })
          }
        ),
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
              /* @__PURE__ */ jsx("span", { children: dia.fecha }),
              plazasEditando === dia.id ? /* @__PURE__ */ jsx(
                "input",
                {
                  type: "number",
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
                      actions2.editarPlazasDia(dia.id, parseInt(valorPlazas, 10) || 0);
                      setPlazasEditando(null);
                    },
                    style: {
                      color: colors.primary
                    },
                    children: /* @__PURE__ */ jsx(Check, { className: "w-3.5 h-3.5" })
                  }
                ),
                /* @__PURE__ */ jsx("button", { onClick: () => setPlazasEditando(null), className: "text-gray-500", children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" }) })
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
                value: nuevoAdelanto.monto,
                onChange: (j) => setNuevoAdelanto({
                  ...nuevoAdelanto,
                  monto: j.target.value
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
                    parseFloat(nuevoAdelanto.monto) || 0
                  );
                  setNuevoAdelanto({
                    concepto: "",
                    monto: ""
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
                  /* @__PURE__ */ jsx("button", { onClick: () => setAccionAdelanto(null), className: "text-gray-500", children: /* @__PURE__ */ jsx(X, { className: "w-3.5 h-3.5" }) })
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
                  accionAdelanto.tipo === "editar" ? actions2.editarAdelantoVehiculo(accionAdelanto.id, accionAdelanto.monto) : actions2.eliminarAdelantoVehiculo(accionAdelanto.id);
                  setAccionAdelanto(null);
                },
                children: "Confirmar"
              }
            )
          ] })
        ] })
      }
    ),
    /* @__PURE__ */ jsx(Sheet, { open: confirmBaja, title: "Confirmar baja", onClose: () => setConfirmBaja(false), children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
      /* @__PURE__ */ jsxs("p", { className: "text-gray-600 text-sm", children: [
        "¿Seguro que deseas dar de baja a ",
        /* @__PURE__ */ jsx("strong", { children: vehiculo.nombre }),
        "? Se liquidará lo pendiente y se borrará de forma permanente."
      ] }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setConfirmBaja(false), children: "Cancelar" }),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "danger",
            onClick: () => {
              actions2.darDeBajaVehiculo(id);
              onBack();
            },
            children: "SÍ, DAR DE BAJA"
          }
        )
      ] })
    ] }) }),
    /* @__PURE__ */ jsx(Sheet, { open: confirmPago, title: "Confirmar pago", onClose: () => setConfirmPago(false), children: /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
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
    ] }) })
  ] });
}
function ConfigChoferModal({ open, onClose, state: state2, actions: actions2 }) {
  const [tarifa, setTarifa] = useState(String(state2.tarifaChofer));
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Configurar chofer", onClose, children: /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Tarifa por hora de chofer (€)",
        type: "number",
        value: tarifa,
        onChange: (o) => setTarifa(o.target.value)
      }
    ),
    /* @__PURE__ */ jsx(
      Button,
      {
        variant: "primary",
        onClick: () => {
          actions2.setTarifaChofer(parseFloat(tarifa) || 0);
          onClose();
        },
        children: "Guardar"
      }
    ),
    /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center", children: "Se copia a cada chofer del día al asignarlo — no afecta a los ya registrados." })
  ] }) });
}
const fechaCorta = (iso) => iso ? new Date(iso).toLocaleDateString("es-ES", { day: "numeric", month: "short" }) : "—";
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
          /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-600 -mt-1", children: "Apúntalo ahora: no se puede volver a ver. Si se pierde, se genera otro." }),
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
                          t && /* @__PURE__ */ jsx(CodeBadge, { code: t.payment_period === "mensual" ? "M" : "Q", size: 14 })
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
        const yaTiene = pinesEncargado.some((p) => p.empleado_id === t.id);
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
                    /* @__PURE__ */ jsx(CodeBadge, { code: t.payment_period === "mensual" ? "M" : "Q", size: 14 })
                  ]
                }
              ),
              yaTiene && /* @__PURE__ */ jsx("span", { className: "text-[11px] font-semibold", style: { color: "#3C403E" }, children: "ya tiene PIN" })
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
                    t && /* @__PURE__ */ jsx(CodeBadge, { code: t.payment_period === "mensual" ? "M" : "Q", size: 14 })
                  ]
                }
              ),
              /* @__PURE__ */ jsxs(
                "p",
                {
                  className: "text-[11px] font-semibold tracking-widest cifra",
                  style: { color: colors.muted },
                  title: `Caduca el ${fechaCorta(p.expira_at)}`,
                  children: [
                    "••",
                    p.ultimos
                  ]
                }
              ),
              /* @__PURE__ */ jsxs("div", { className: "flex items-center gap-2", children: [
                /* @__PURE__ */ jsxs("span", { className: "text-[10px]", style: { color: colors.muted }, children: [
                  "cad. ",
                  fechaCorta(p.expira_at)
                ] }),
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
    tarifa_hora: ""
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
      tarifa_hora: ""
    });
    onClose();
  };
  return /* @__PURE__ */ jsx(Sheet, { open, title: "Nuevo Trabajador", onClose, children: /* @__PURE__ */ jsxs("div", { className: "space-y-3", children: [
    /* @__PURE__ */ jsx(Input, { label: "Nombre", value: form.nombre, onChange: campo("nombre") }),
    /* @__PURE__ */ jsx(Input, { label: "Apellido", value: form.apellido, onChange: campo("apellido") }),
    /* @__PURE__ */ jsx(Input, { label: "Número (teléfono)", value: form.telefono, onChange: campo("telefono") }),
    /* @__PURE__ */ jsxs("div", { children: [
      /* @__PURE__ */ jsx("label", { className: "eyebrow text-gray-600", children: "Ciclo *" }),
      /* @__PURE__ */ jsxs(
        "select",
        {
          value: form.payment_period,
          onChange: campo("payment_period"),
          className: "w-full mt-1.5 px-4 py-3 bg-gray-50 border border-gray-200 rounded-xl text-sm outline-none",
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
  }), guardar = () => {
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
    /* @__PURE__ */ jsx(Input, { label: "Nombre *", value: form.nombre, onChange: campo("nombre") }),
    /* @__PURE__ */ jsx(Input, { label: "Matrícula (opcional)", value: form.matricula, onChange: campo("matricula") }),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Plazas totales",
        type: "number",
        value: form.plazas_totales,
        onChange: campo("plazas_totales")
      }
    ),
    /* @__PURE__ */ jsx(
      Input,
      {
        label: "Tarifa por plaza (€) *",
        type: "number",
        value: form.tarifa_plaza,
        onChange: campo("tarifa_plaza")
      }
    ),
    /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 -mt-2", children: "Ciclo de pago: Quincenal (fijo, no editable)." }),
    /* @__PURE__ */ jsx(Button, { variant: "primary", disabled: !form.nombre, onClick: guardar, children: "Guardar" })
  ] }) });
}
function TemporalesModal({ open, onClose, state: state2, actions: actions2 }) {
  const { temporales, tarifaTemporal } = state2, [editando, setEditando] = useState(false), [valor, setValor] = useState(String(tarifaTemporal)), [guardado, setGuardado] = useState(false), valido = parseFloat(valor) > 0, guardar = () => {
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
        )
      ] })
    ] }),
    /* @__PURE__ */ jsxs("div", { className: "bg-gray-50 rounded-xl p-3", children: [
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 mb-3", children: "El listado del día sigue siendo informativo — el encargado anota horas y destajo, el sistema no calcula ningún pago. Se eliminan automáticamente todos los días a la 1:00 AM." }),
      temporales.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-3", children: "Sin temporales registrados hoy." }) : /* @__PURE__ */ jsxs("div", { className: "space-y-1", children: [
        /* @__PURE__ */ jsx("div", { className: "grid grid-cols-4 gap-1 pb-2 border-b border-gray-100", children: ["Nombre", "Horas", "Destajo", ""].map((k, N) => /* @__PURE__ */ jsx("p", { className: "eyebrow text-gray-500 text-center first:text-left", children: k }, N)) }),
        temporales.map((temporal) => /* @__PURE__ */ jsxs(
          "div",
          {
            className: "grid grid-cols-4 gap-1 py-1.5 border-b border-gray-50 last:border-0 items-center",
            children: [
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
        ))
      ] }),
      temporales.length > 0 && /* @__PURE__ */ jsx(Button, { variant: "danger", className: "mt-3", onClick: actions2.eliminarTodosLosTemporales, children: "Eliminar todos" })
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
    if (pass.length < 6) return setError("La contraseña debe tener al menos 6 caracteres.");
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
  return /* @__PURE__ */ jsx("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: /* @__PURE__ */ jsxs(Card, { children: [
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
  ] }) });
}
function EscanearTab({ state: state2, actions: actions2 }) {
  const { trabajadores } = state2, [seleccionado, setSeleccionado] = useState(null), [modo, setModo] = useState("menu"), [q, setQ] = useState(""), conSaldo = useMemo(
    () => trabajadores.map((N) => {
      const I = calcEmpleado(state2, N.id);
      return {
        ...N,
        ...I,
        pagado: I.totalPagar <= 0 && I.jornadas.length === 0 && I.adelantos.length === 0
      };
    }),
    [trabajadores, state2]
  ), lista = useMemo(() => {
    const N = q.trim().toLowerCase();
    return [
      ...N ? conSaldo.filter((p) => {
        var d;
        return `${p.nombre} ${p.apellido}`.toLowerCase().includes(N) || ((d = p.telefono) == null ? void 0 : d.toLowerCase().includes(N));
      }) : conSaldo
    ].sort((p, d) => Number(p.pagado) - Number(d.pagado));
  }, [q, conSaldo]), trabajador = trabajadores.find((N) => N.id === seleccionado), pend = seleccionado ? calcEmpleado(state2, seleccionado) : null, esPagado = pend ? pend.totalPagar <= 0 && pend.jornadas.length === 0 && pend.adelantos.length === 0 : false, reset = () => {
    setSeleccionado(null);
    setModo("menu");
    setQ("");
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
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
            className: "w-full pl-9 pr-3 py-2 bg-gray-50 border border-gray-200 rounded-lg text-xs focus:outline-none focus:ring-2 focus:ring-emerald-400"
          }
        )
      ] }),
      /* @__PURE__ */ jsx("div", { className: "space-y-1 max-h-80 overflow-y-auto", children: lista.length === 0 ? /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-4", children: "Sin coincidencias." }) : lista.map((N) => /* @__PURE__ */ jsxs(
        "button",
        {
          onClick: () => setSeleccionado(N.id),
          className: "w-full flex items-center justify-between gap-2 px-3 py-2.5 rounded-xl text-left transition-colors active:scale-97",
          style: {
            background: N.pagado ? "#F0F4F1" : "#F8F8F6"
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
                /* @__PURE__ */ jsx(CodeBadge, { code: N.payment_period === "mensual" ? "M" : "Q", size: 14 })
              ] }),
              /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500", children: N.telefono })
            ] }),
            N.pagado && /* @__PURE__ */ jsx("span", { className: "shrink-0 px-2 py-0.5 rounded-full text-[11px] font-medium bg-green-100 text-green-700", children: "Pagado" })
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
              /* @__PURE__ */ jsx(CodeBadge, { code: trabajador.payment_period === "mensual" ? "M" : "Q" })
            ] }),
            /* @__PURE__ */ jsx("p", { className: "text-gray-600 text-[11px]", children: trabajador.telefono }),
            /* @__PURE__ */ jsxs("p", { className: "text-gray-500 text-[11px]", children: [
              "Ciclo: ",
              trabajador.payment_period === "mensual" ? "Mensual" : "Quincenal"
            ] })
          ] })
        ] }),
        esPagado && /* @__PURE__ */ jsx("div", { className: "mt-3 p-2 bg-green-100 border border-green-300 rounded-lg text-center text-green-700 font-semibold text-xs", children: "Pagado en este ciclo" })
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
          actions: actions2,
          onBack: () => setModo("menu")
        }
      ),
      modo === "pagar" && /* @__PURE__ */ jsx(
        LiquidacionView,
        {
          trabajador,
          pend,
          esPagado,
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
function AdelantosView({ trabajadorId, adelantos, actions: actions2, onBack }) {
  const [monto, setMonto] = useState(""), total = adelantos.reduce((i, adelanto) => i + Number(adelanto.monto), 0);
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
          value: monto,
          onChange: (i) => setMonto(i.target.value)
        }
      ),
      /* @__PURE__ */ jsx("p", { className: "text-[11px] text-gray-500 text-center", children: "El adelanto se registra automáticamente con la fecha de hoy." }),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(Button, { variant: "outline", icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }), onClick: onBack, children: "Volver" }),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "primary",
            disabled: !monto,
            onClick: () => {
              actions2.registrarAdelanto(trabajadorId, parseFloat(monto) || 0);
              setMonto("");
              onBack();
            },
            children: "Registrar"
          }
        )
      ] })
    ] })
  ] });
}
function LiquidacionView({ trabajador, pend, esPagado, actions: actions2, onBack, onPaid }) {
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Liquidación · Ciclo activo" }),
    /* @__PURE__ */ jsxs("div", { className: "border border-gray-200 rounded-xl overflow-hidden", children: [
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
            /* @__PURE__ */ jsx("span", { children: jornada.fecha }),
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
      /* @__PURE__ */ jsx(Button, { variant: "outline", icon: /* @__PURE__ */ jsx(ArrowLeft, { className: "w-4 h-4" }), onClick: onBack, children: "Volver" }),
      /* @__PURE__ */ jsx(
        Button,
        {
          variant: "primary",
          disabled: esPagado || pend.jornadas.length === 0,
          onClick: () => {
            actions2.pagarEmpleado(trabajador.id);
            onPaid();
          },
          children: esPagado ? "YA PAGADO" : "CONFIRMAR PAGO"
        }
      )
    ] })
  ] });
}
function AgregarHorasView({ trabajadorId, actions: actions2, onBack }) {
  const [horas, setHoras] = useState(""), [destajo, setDestajo] = useState("");
  return /* @__PURE__ */ jsxs(Card, { children: [
    /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Agregar horas · Hoy" }),
    /* @__PURE__ */ jsxs("div", { className: "space-y-4", children: [
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Horas trabajadas",
          type: "number",
          value: horas,
          onChange: (i) => setHoras(i.target.value)
        }
      ),
      /* @__PURE__ */ jsx(
        Input,
        {
          label: "Destajo (€)",
          type: "number",
          value: destajo,
          onChange: (i) => setDestajo(i.target.value)
        }
      ),
      /* @__PURE__ */ jsxs("div", { className: "grid grid-cols-2 gap-3", children: [
        /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: onBack, children: "Cancelar" }),
        /* @__PURE__ */ jsx(
          Button,
          {
            variant: "primary",
            onClick: () => {
              actions2.registrarHorasCentral(
                trabajadorId,
                parseFloat(horas) || 0,
                parseFloat(destajo) || 0
              );
              onBack();
            },
            children: "Registrar"
          }
        )
      ] })
    ] })
  ] });
}
function WorkerRow({ worker, onClick, modoEncargados = false }) {
  const { nombre, telefono, paymentPeriod, balance = 0, es_encargado: esEncargado, pin } = worker, tieneSaldo = Number(balance) > 0;
  return /* @__PURE__ */ jsxs(
    "button",
    {
      onClick: () => onClick == null ? void 0 : onClick(worker),
      className: "w-full bg-white rounded-xl px-4 py-3.5 border text-left transition-colors flex items-center gap-3 active:scale-[0.99]",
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
    ).filter((m) => !d || `${m.nombre} ${m.apellido}`.toLowerCase().includes(d)).map((m) => {
      const pin = pinesEncargado.find((p) => p.empleado_id === m.id);
      return {
        ...m,
        nombre: `${m.nombre} ${m.apellido}`,
        paymentPeriod: m.payment_period,
        balance: saldoEmpleado(state2, m.id),
        pin: pin ? `••${pin.ultimos}` : null
      };
    });
  }, [trabajadores, filtro, q, state2, pinesEncargado]);
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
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
function ReporteDiarioTab({ state: state2, actions: actions2 }) {
  const { jornadas, trabajadores, vehiculos, temporales } = state2, [fecha, setFecha] = useState(hoy()), [editando, setEditando] = useState(null), [borrador, setBorrador] = useState({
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
    return U ? {
      nombre: `${U.nombre} ${U.apellido}`,
      payment_period: U.payment_period
    } : {
      nombre: "Encargado despedido"
    };
  }, infoVehiculo = (D) => vehiculos.find((vehiculo) => vehiculo.id === D) || {
    nombre: "Vehículo dado de baja"
  }, grupos = useMemo(() => {
    const D = jornadas.filter((jornada) => jornada.fecha === fecha), U = {};
    D.forEach(($) => {
      const T = $.origen === "central" ? "central" : `${$.encargado_id ?? "s/e"}-${$.vehiculo_id ?? "s/v"}`;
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
        encargado: infoEncargado($.encargado_id),
        vehiculo: infoVehiculo($.vehiculo_id),
        empleados: []
      });
      U[T].empleados.push($);
    });
    return Object.values(U).sort((a, b) => Number(b.esCentral) - Number(a.esCentral));
  }, [jornadas, fecha, trabajadores, vehiculos]), guardarEdicion = (D) => {
    actions2.editarJornada(D, {
      horas: parseFloat(borrador.horas) || 0,
      destajo: parseFloat(borrador.destajo) || 0
    });
    setEditando(null);
  }, grupoActivo = grupos.find((grupo) => grupo.key === grupoAbierto), nombresSeleccionados = useMemo(
    () => grupoActivo ? grupoActivo.empleados.filter((empleado) => seleccion.has(empleado.id)).map((D) => trabajadores.find((trabajador) => trabajador.id === D.empleado_id)).map((D) => D ? `${D.nombre} ${D.apellido}` : "—") : [],
    [grupoActivo, seleccion, trabajadores]
  ), eliminarSeleccionados = () => {
    actions2.eliminarJornadas([...seleccion]);
    setSeleccion(/* @__PURE__ */ new Set());
    setGrupoAbierto(null);
    setConfirmarBorrado(false);
  };
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
    /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "gold", children: "Reporte Diario" }),
      /* @__PURE__ */ jsx(Input, { label: "Fecha", type: "date", value: fecha, onChange: (D) => setFecha(D.target.value) })
    ] }),
    /* @__PURE__ */ jsx("div", { className: "space-y-3", children: grupos.length === 0 ? /* @__PURE__ */ jsxs(Card, { children: [
      /* @__PURE__ */ jsx(SectionTitle, { color: "green", children: "Jornadas registradas" }),
      /* @__PURE__ */ jsx("p", { className: "text-gray-500 text-xs text-center py-8", children: "Sin datos para esta fecha." })
    ] }) : grupos.map((grupo) => {
      var $, T;
      const U = grupoAbierto === grupo.key;
      return /* @__PURE__ */ jsxs("div", { className: "bg-white rounded-xl shadow-sm overflow-hidden", children: [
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
              className: "grid grid-cols-[1fr_3rem_4rem_2rem] gap-3 items-center pb-1 border-b eyebrow",
              style: {
                borderColor: colors.line,
                color: colors.muted
              },
              children: [
                /* @__PURE__ */ jsx("span", { children: "Persona" }),
                /* @__PURE__ */ jsx("span", { className: "text-right", children: "Horas" }),
                /* @__PURE__ */ jsx("span", { className: "text-right border-l border-gray-300 pl-2", children: "Destajo" }),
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
                className: "grid grid-cols-[1fr_3rem_4rem_2rem] gap-3 items-center border-b border-gray-100 py-1.5 text-sm",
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
                        "h"
                      ]
                    }
                  ),
                  A ? /* @__PURE__ */ jsx(
                    "input",
                    {
                      type: "number",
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
                        XVar.destajo
                      ]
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
                  className: "flex items-center justify-between gap-2 text-sm py-1",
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
                    /* @__PURE__ */ jsxs(
                      "span",
                      {
                        className: "text-xs flex-shrink-0",
                        style: {
                          color: colors.muted
                        },
                        children: [
                          "€",
                          Number(z.destajo).toFixed(2)
                        ]
                      }
                    )
                  ]
                },
                z.id
              ))
            ]
          }
        )
      ] }, grupo.key);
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
            /* @__PURE__ */ jsx(Button, { variant: "outline", onClick: () => setConfirmarBorrado(false), children: "Cancelar" }),
            /* @__PURE__ */ jsx(Button, { variant: "danger", onClick: eliminarSeleccionados, children: "Eliminar" })
          ] })
        ] })
      }
    )
  ] });
}
function descargarCSV(nombreArchivo, filas) {
  const csv = filas.map((fila) => fila.map((celda) => `"${String(celda).replace(/"/g, '""')}"`).join(",")).join("\n");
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
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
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
    /* @__PURE__ */ jsxs(Card, { onClick: () => setAbierto((v) => !v), className: "cursor-pointer select-none", children: [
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
    ] }),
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
  }, [base, state2, esEmpleado]), filtrados = useMemo(() => {
    const A = q.trim().toLowerCase();
    return base.filter((H) => calculos[H.id].totalPagar > 0).filter((H) => {
      const v = esEmpleado ? `${H.nombre} ${H.apellido}` : H.nombre;
      return !A || v.toLowerCase().includes(A);
    });
  }, [base, calculos, q, esEmpleado]), seleccionados = base.filter((A) => seleccion.has(A.id)), totalSeleccionado = seleccionados.reduce(
    (A, seleccionado) => A + calculos[seleccionado.id].totalPagar,
    0
  ), listas = esEmpleado ? listasEmpleados.filter((listasEmpleado) => listasEmpleado.ciclo === ciclo) : listasFurgonetas, toggleSeleccion = (A) => setSeleccion((H) => {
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
    }).catch(() => {
    });
  }, conSaldo = base.filter((A) => calculos[A.id].totalPagar > 0), exportarCSV = () => {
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
  }, imprimir = () => window.print();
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
      /* @__PURE__ */ jsxs("p", { className: "text-[11px] text-gray-500 mb-3", children: [
        "Período activo: ",
        esEmpleado ? state2.periodos[ciclo].label : state2.periodos.quincenal.label
      ] }),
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
            onClick: imprimir,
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
                      esEmpleado && /* @__PURE__ */ jsx(CodeBadge, { code: ciclo === "mensual" ? "M" : "Q", size: 14 })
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
              icon: /* @__PURE__ */ jsx(Printer, { className: "w-4 h-4" }),
              disabled: seleccionados.length === 0,
              onClick: () => setFase("encargado"),
              children: "Aceptar"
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
              icon: /* @__PURE__ */ jsx(Printer, { className: "w-4 h-4" }),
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
                onClick: () => setListaAbierta(listaAbierta === lista.id ? null : lista.id),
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
                      lista.ciclo && /* @__PURE__ */ jsx(CodeBadge, { code: lista.ciclo === "mensual" ? "M" : "Q", size: 13 })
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
                    onClick: () => window.print(),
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
  return /* @__PURE__ */ jsxs("div", { className: "px-4 pt-4 pb-6 max-w-md mx-auto space-y-4", children: [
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
  adelantosVehiculo: [{ id: "av1", vehiculo_id: "v1", concepto: "Espejo", monto: 40 }],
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
      items: [{ empleado_id: "t1", vehiculo_id: null, nombre: "Ana Encargada", total_pagado: 120 }]
    }
  ],
  listasFurgonetas: [],
  pinesEncargado: [
    {
      id: "t1",
      empleado_id: "t1",
      nombre: "Ana Encargada",
      ultimos: "42",
      expira_at: new Date(Date.now() + 864e5 * 30).toISOString()
    }
  ],
  tarifaChofer: 10,
  tarifaTemporal: 8,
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
      encargado: "t1",
      chofer: "t2",
      pasajeros: [],
      horasRoles: { t1: { horas: 8, destajo: 0 }, t2: { horas: 8, destajo: 0 } }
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
    ["Parte del día", "Registrar furgoneta", "Furgo A"]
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
  ["EscanearTab", /* @__PURE__ */ jsx(EscanearTab, { state, actions }), ["Buscar trabajador"]],
  [
    "ReporteDiarioTab",
    /* @__PURE__ */ jsx(ReporteDiarioTab, { state, actions }),
    ["Reporte Diario", "Registro Central", "Furgo A"]
  ],
  [
    "ResumenTab",
    /* @__PURE__ */ jsx(ResumenTab, { state, actions }),
    ["Resumen General", "Resumen Furgonetas", "Ciclo de pago", "Del 01/08 al 15/08"]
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
    ["Configurar chofer"]
  ],
  [
    "GenerarPinesModal",
    /* @__PURE__ */ jsx(GenerarPinesModal, { open: true, onClose: noop, state, actions }),
    ["Generar PIN de encargados", "PINs activos", "••42", "Ana"]
  ]
];
let fallos = 0;
for (const [nombre, elemento, textos] of casos) {
  try {
    const html = renderToStaticMarkup(elemento);
    for (const texto of textos) {
      assert.ok(html.includes(texto), `falta "${texto}"`);
    }
    assert.ok(!/<(re|at|wn|sd|lm|ba|za|om|im|um|cm|km)[\s/>]/.test(html), "etiqueta desconocida");
    if (nombre === "GenerarPinesModal" || nombre === "RegistrosTab") {
      assert.ok(!/\b\d{4}\b(?![-/])/.test(html.replace(/\d{4}-\d{2}-\d{2}/g, "")), "PIN en claro");
    }
    console.log(`ok   ${nombre}`);
  } catch (err) {
    fallos++;
    console.log(`FAIL ${nombre}: ${err.message}`);
  }
}
console.log(fallos === 0 ? `
${casos.length} pantallas OK` : `
${fallos} fallo(s)`);
process.exit(fallos === 0 ? 0 : 1);
