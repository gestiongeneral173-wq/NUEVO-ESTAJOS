// =====================================================================
// Sistema de diseno "Pizarra"
// Equivalencia 1:1 con los primitivos documentados del prototipo.
// =====================================================================
import { useState } from 'react';

export const PZ = {
  fondo: '#F5F5F2', linea: '#E4E4DF', tinta: '#2C3E50',
  medio: '#5A6C7D', suave: '#8B98A5', acento: '#4A7C7E',
  alerta: '#A23B3B', oro: '#B8860B',
};

// --- Card ------------------------------------------------------------
export function Card({ children, className = '', style = {}, onClick }) {
  return (
    <div
      onClick={onClick}
      className={`bg-white rounded-xl p-5 border ${className}`}
      style={{ borderColor: PZ.linea, ...style }}
    >
      {children}
    </div>
  );
}

// --- Eyebrow ---------------------------------------------------------
export function Eyebrow({ children, className = '' }) {
  return <h2 className={`eyebrow mb-4 ${className}`} style={{ color: PZ.suave }}>{children}</h2>;
}

// --- Cifra -----------------------------------------------------------
export function Cifra({ children, size = 15, tono = 'tinta' }) {
  const colores = { tinta: PZ.tinta, apagado: '#9DA19C', alerta: PZ.alerta, acento: PZ.acento };
  return (
    <span className="cifra font-medium" style={{ fontSize: size, color: colores[tono] }}>{children}</span>
  );
}

// --- Button ----------------------------------------------------------
const VARIANTES = {
  primary: { background: PZ.acento, color: '#fff', border: 'none' },
  dark: { background: PZ.tinta, color: '#fff', border: 'none' },
  outline: { background: '#fff', color: PZ.medio, border: `1px solid ${PZ.linea}` },
  danger: { background: '#fff', color: PZ.alerta, border: `1px solid ${PZ.alerta}` },
  ghost: { background: 'transparent', color: PZ.medio, border: 'none' },
};

export function Button({ variant = 'primary', icon = null, active, disabled, className = '', children, ...resto }) {
  if (variant === 'pill') {
    return (
      <button
        {...resto}
        disabled={disabled}
        className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-colors ${className}`}
        style={active
          ? { background: PZ.tinta, color: '#fff' }
          : { background: '#fff', color: PZ.suave, border: `1px solid ${PZ.linea}` }}
      >
        {children}
      </button>
    );
  }
  return (
    <button
      {...resto}
      disabled={disabled}
      className={`w-full min-h-[44px] px-4 rounded-lg text-sm font-semibold flex items-center justify-center gap-2
                  active:scale-[0.98] transition-transform disabled:opacity-40 ${className}`}
      style={VARIANTES[variant]}
    >
      {icon}{children}
    </button>
  );
}

// --- Input -----------------------------------------------------------
export function Input({ label, className = '', ...resto }) {
  return (
    <label className="block">
      {label && <span className="eyebrow block mb-1.5" style={{ color: PZ.suave }}>{label}</span>}
      <input
        {...resto}
        className={`w-full min-h-[44px] px-3 rounded-lg text-sm bg-white outline-none
                    focus:ring-2 focus:ring-offset-0 ${className}`}
        style={{ border: `1px solid ${PZ.linea}`, color: PZ.tinta }}
      />
    </label>
  );
}

// --- Badge -----------------------------------------------------------
// E encargado · C chofer · A ayudante · P pasajero · X temporal
// Q quincenal · M mensual
const CODIGOS = {
  E: { color: '#2F5C46', titulo: 'Encargado' },
  C: { color: '#24597F', titulo: 'Chofer' },
  A: { color: '#5B4E7A', titulo: 'Ayudante' },
  P: { color: '#66707C', titulo: 'Pasajero' },
  X: { color: '#A23B3B', titulo: 'Temporal' },
  Q: { color: '#B8860B', titulo: 'Quincenal' },
  M: { color: '#4A7C7E', titulo: 'Mensual' },
};

export function Badge({ code, size = 16 }) {
  const c = CODIGOS[code] ?? { color: PZ.suave, titulo: code };
  return (
    <span
      title={c.titulo}
      className="inline-flex items-center justify-center flex-shrink-0 font-bold"
      style={{
        width: size, height: size, borderRadius: Math.round(size * 0.28),
        background: c.color, color: '#fff', fontSize: size * 0.62, lineHeight: 1,
      }}
    >
      {code}
    </span>
  );
}

export function BadgeGroup({ codes = [], size = 16 }) {
  return (
    <span className="inline-flex items-center gap-1">
      {codes.filter(Boolean).map((c) => <Badge key={c} code={c} size={size} />)}
    </span>
  );
}

// --- StatusDot -------------------------------------------------------
export function StatusDot({ tono = 'ok' }) {
  const colores = { ok: PZ.acento, pendiente: PZ.oro, alerta: PZ.alerta, apagado: '#CFD1CC' };
  return <span className="inline-block w-1.5 h-1.5 rounded-full flex-shrink-0" style={{ background: colores[tono] }} />;
}

// --- IconoCircular / AvatarPersona ------------------------------------
const TAMANOS = { sm: 30, md: 38, lg: 46, xl: 72 };

export function IconoCircular({ children, size = 'md', shape = 'circle' }) {
  const t = TAMANOS[size] ?? size;
  return (
    <span
      className="flex items-center justify-center flex-shrink-0"
      style={{
        width: t, height: t, background: '#F1F1EE',
        borderRadius: shape === 'square' ? Math.round(t * 0.26) : 9999,
        color: PZ.medio, fontSize: t * 0.44,
      }}
    >
      {children}
    </span>
  );
}

export function AvatarPersona({ size = 28, tone = 'navy' }) {
  return (
    <span
      className="flex items-center justify-center flex-shrink-0"
      style={{
        width: size, height: size, background: '#F1F1EE',
        borderRadius: Math.round(size * 0.3),
        color: tone === 'gray' ? '#9DA19C' : PZ.medio, fontSize: size * 0.5,
      }}
    >
      ●
    </span>
  );
}

// --- SeccionColapsable ------------------------------------------------
export function SeccionColapsable({ title, children, defaultOpen = false }) {
  const [abierta, setAbierta] = useState(defaultOpen);
  return (
    <Card className="mb-3">
      <button onClick={() => setAbierta((v) => !v)} className="w-full flex items-center justify-between">
        <span className="eyebrow" style={{ color: PZ.suave }}>{title}</span>
        <span style={{ color: PZ.suave, fontSize: 12 }}>{abierta ? '▲' : '▼'}</span>
      </button>
      {abierta && <div className="mt-4">{children}</div>}
    </Card>
  );
}

// --- TarjetaMetrica ---------------------------------------------------
export function TarjetaMetrica({ value, label, color = 'tinta' }) {
  const colores = { tinta: PZ.tinta, acento: PZ.acento, alerta: PZ.alerta, oro: PZ.oro };
  return (
    <div className="bg-white rounded-xl p-4 border" style={{ borderColor: PZ.linea }}>
      <p className="cifra text-[22px] font-medium leading-none" style={{ color: colores[color] }}>{value}</p>
      <p className="eyebrow mt-2.5" style={{ color: PZ.suave }}>{label}</p>
    </div>
  );
}

// --- EncabezadoApp ----------------------------------------------------
export function EncabezadoApp({ title = 'ESTAJOS', subtitle, onBack, onLogout, right }) {
  return (
    <header
      className="px-3 flex items-center justify-between sticky top-0 z-30 bg-white border-b"
      style={{
        borderColor: PZ.linea,
        paddingTop: 'calc(0.55rem + env(safe-area-inset-top, 0px))',
        paddingBottom: '0.55rem',
      }}
    >
      <div className="flex items-center gap-1 min-w-0">
        {onBack && (
          <button onClick={onBack} aria-label="Volver" className="w-10 h-10 flex items-center justify-center rounded-lg -ml-1" style={{ color: PZ.medio }}>
            ←
          </button>
        )}
        <div className={`min-w-0 ${onBack ? '' : 'ml-2'}`}>
          <h1 className="font-semibold text-[15px] tracking-tight truncate" style={{ color: PZ.tinta }}>{title}</h1>
          {subtitle && <p className="text-[11px] truncate" style={{ color: PZ.suave }}>{subtitle}</p>}
        </div>
      </div>
      <div className="flex items-center gap-1 flex-shrink-0">
        {right}
        {onLogout && (
          <button onClick={onLogout} className="px-3 min-h-[36px] rounded-lg text-[13px] font-medium" style={{ color: PZ.suave }}>
            Salir
          </button>
        )}
      </div>
    </header>
  );
}

// --- HojaInferior (base de todos los modales) --------------------------
export function HojaInferior({ open, onClose, title, children }) {
  if (!open) return null;
  return (
    <div className="fixed inset-0 z-50 flex items-end sm:items-center justify-center" style={{ background: 'rgba(0,0,0,0.45)' }} onClick={onClose}>
      <div
        onClick={(e) => e.stopPropagation()}
        className="w-full sm:max-w-sm bg-white rounded-t-2xl sm:rounded-2xl p-5 subir max-h-[90vh] overflow-y-auto"
        role="dialog" aria-modal="true"
      >
        <div className="w-9 h-1 rounded-full mx-auto mb-4 sm:hidden" style={{ background: PZ.linea }} />
        {title && <Eyebrow>{title}</Eyebrow>}
        {children}
      </div>
    </div>
  );
}

// --- ConfirmModal ------------------------------------------------------
export function ConfirmModal({ open, onClose, onConfirm, title, mensaje, textoConfirmar = 'Confirmar', peligro = false }) {
  return (
    <HojaInferior open={open} onClose={onClose} title={title}>
      <p className="text-sm mb-5" style={{ color: PZ.medio }}>{mensaje}</p>
      <div className="grid grid-cols-2 gap-2">
        <Button variant="outline" onClick={onClose}>Cancelar</Button>
        <Button variant={peligro ? 'danger' : 'dark'} onClick={() => { onConfirm(); onClose(); }}>{textoConfirmar}</Button>
      </div>
    </HojaInferior>
  );
}

// --- Vacio / Cargando --------------------------------------------------
export function Vacio({ children }) {
  return <p className="text-xs text-center py-8" style={{ color: PZ.suave }}>{children}</p>;
}
