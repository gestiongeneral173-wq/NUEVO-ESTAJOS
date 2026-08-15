// Espejo en el cliente de periodo_inicio y periodo_fin de la base.
// Sirve solo para rotular; el calculo que vale es el del servidor.

export function periodo(fecha, ciclo) {
  const d = new Date(`${fecha}T00:00:00`);
  const a = d.getFullYear();
  const m = d.getMonth();
  const dia = d.getDate();

  const iso = (x) => x.toISOString().slice(0, 10);

  if (ciclo === 'mensual') {
    return { inicio: iso(new Date(a, m, 1)), fin: iso(new Date(a, m + 1, 0)) };
  }
  return dia <= 15
    ? { inicio: iso(new Date(a, m, 1)), fin: iso(new Date(a, m, 15)) }
    : { inicio: iso(new Date(a, m, 16)), fin: iso(new Date(a, m + 1, 0)) };
}

export function etiquetaPeriodo(fecha, ciclo) {
  const { inicio, fin } = periodo(fecha, ciclo);
  const f = (x) => new Date(`${x}T00:00:00`).toLocaleDateString('es-ES', { day: 'numeric', month: 'short' });
  return `${f(inicio)} – ${f(fin)}`;
}
