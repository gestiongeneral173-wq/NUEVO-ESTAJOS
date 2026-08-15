const EUR = new Intl.NumberFormat('es-ES', { style: 'currency', currency: 'EUR' });
const EUR_CORTO = new Intl.NumberFormat('es-ES', { style: 'currency', currency: 'EUR', maximumFractionDigits: 0 });

export const euros = (n) => EUR.format(Number(n || 0));
export const eurosCorto = (n) => EUR_CORTO.format(Number(n || 0));
export const horas = (n) => `${Number(n || 0).toLocaleString('es-ES', { maximumFractionDigits: 2 })} h`;

export const fechaCorta = (f) =>
  new Date(`${f}T00:00:00`).toLocaleDateString('es-ES', { day: 'numeric', month: 'short' });

export const fechaLarga = (f) =>
  new Date(`${f}T00:00:00`).toLocaleDateString('es-ES', { weekday: 'long', day: 'numeric', month: 'long' });

export const hoy = () => new Date().toISOString().slice(0, 10);

export const nombreCompleto = (t) => `${t?.nombre ?? ''} ${t?.apellido ?? ''}`.trim();
