/**
 * Toda la aritmética de dinero de la app. Una jornada vale
 * `horas * tarifa + destajo`; un día de furgoneta vale `plazas * tarifa_aplicada`.
 * Los adelantos se restan del devengado del ciclo.
 */

/**
 * Convierte el roster de un parte de campo (encargado / chofer / pasajeros) en
 * una lista plana de filas con sus códigos de rol, sin repetir personas.
 */
export function rosterToList(roster) {
  const filas = [];
  const vistos = new Set();

  if (roster.encargado) {
    const roles = ["E"];
    // Una misma persona puede ser encargado y chofer a la vez.
    if (roster.chofer === roster.encargado) roles.push("C");
    filas.push({ id: roster.encargado, roles, ...roster.horasRoles?.[roster.encargado] });
    vistos.add(roster.encargado);
  }

  if (roster.chofer && !vistos.has(roster.chofer)) {
    filas.push({ id: roster.chofer, roles: ["C"], ...roster.horasRoles?.[roster.chofer] });
    vistos.add(roster.chofer);
  }

  for (const pasajero of roster.pasajeros || []) {
    filas.push({ id: pasajero.id, roles: [], horas: pasajero.horas, destajo: pasajero.destajo });
  }

  return filas;
}

/** Ciclo abierto de un empleado: lo devengado sin liquidar menos sus adelantos. */
export function calcEmpleado(state, empleadoId) {
  const jornadas = state.jornadas.filter((j) => j.empleado_id === empleadoId && !j.fue_liquidado);
  const adelantos = state.adelantos.filter((a) => a.empleado_id === empleadoId);
  const totalDevengado = jornadas.reduce(
    (total, j) => total + j.horas * j.tarifa + Number(j.destajo),
    0,
  );
  const totalAdelantos = adelantos.reduce((total, a) => total + Number(a.monto), 0);

  return {
    jornadas,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos,
  };
}

export function saldoEmpleado(state, empleadoId) {
  return calcEmpleado(state, empleadoId).totalPagar;
}

/** Ciclo abierto de una furgoneta: plazas transportadas menos adelantos/reparaciones. */
export function calcVehiculo(state, vehiculoId) {
  const dias = state.plazasVehiculo.filter((d) => d.vehiculo_id === vehiculoId);
  const adelantos = state.adelantosVehiculo.filter((a) => a.vehiculo_id === vehiculoId);
  const totalDevengado = dias.reduce((total, d) => total + d.plazas * d.tarifa_aplicada, 0);
  const totalAdelantos = adelantos.reduce((total, a) => total + Number(a.monto), 0);

  return {
    dias,
    adelantos,
    totalDevengado,
    totalAdelantos,
    totalPagar: totalDevengado - totalAdelantos,
  };
}
