/**
 * Comprobación de la lógica de dinero. Sin framework: `node scripts/test-calculos.mjs`.
 * Si alguna fórmula cambia (horas·tarifa + destajo − adelantos), esto falla.
 */
import assert from "node:assert/strict";

import { calcEmpleado, calcVehiculo, rosterToList, saldoEmpleado } from "../src/lib/calculos.js";
import { ddmm, eur } from "../src/lib/format.js";

const state = {
  jornadas: [
    { id: "j1", empleado_id: "t1", horas: 8, tarifa: 9.5, destajo: 0, fue_liquidado: false },
    { id: "j2", empleado_id: "t1", horas: 4, tarifa: 9.5, destajo: 12, fue_liquidado: false },
    { id: "j3", empleado_id: "t1", horas: 8, tarifa: 9.5, destajo: 0, fue_liquidado: true },
    { id: "j4", empleado_id: "t2", horas: 5, tarifa: 8, destajo: 0, fue_liquidado: false },
  ],
  adelantos: [
    { id: "a1", empleado_id: "t1", monto: 30 },
    { id: "a2", empleado_id: "t1", monto: "20" }, // llega como texto desde el input
  ],
  plazasVehiculo: [
    { id: "d1", vehiculo_id: "v1", plazas: 6, tarifa_aplicada: 4.5 },
    { id: "d2", vehiculo_id: "v1", plazas: 5, tarifa_aplicada: 4.5 },
    { id: "d3", vehiculo_id: "v2", plazas: 4, tarifa_aplicada: 5 },
  ],
  adelantosVehiculo: [{ id: "av1", vehiculo_id: "v1", concepto: "Espejo", monto: 40 }],
};

// --- empleados ---------------------------------------------------------------
const t1 = calcEmpleado(state, "t1");
assert.equal(t1.jornadas.length, 2, "las jornadas liquidadas no cuentan en el ciclo abierto");
assert.equal(t1.totalDevengado, 8 * 9.5 + (4 * 9.5 + 12)); // 76 + 50 = 126
assert.equal(t1.totalAdelantos, 50, "los adelantos en texto deben sumarse como número");
assert.equal(t1.totalPagar, 76);
assert.equal(saldoEmpleado(state, "t1"), 76);

const t2 = calcEmpleado(state, "t2");
assert.equal(t2.totalPagar, 40, "sin adelantos, el saldo es lo devengado");

assert.equal(calcEmpleado(state, "inexistente").totalPagar, 0);

// --- vehículos ---------------------------------------------------------------
const v1 = calcVehiculo(state, "v1");
assert.equal(v1.totalDevengado, 6 * 4.5 + 5 * 4.5); // 49.5
assert.equal(v1.totalAdelantos, 40);
assert.equal(v1.totalPagar, 9.5);
assert.equal(calcVehiculo(state, "v2").totalPagar, 20);

// --- roster de un parte de campo ---------------------------------------------
// El encargado que además conduce aparece una sola vez, con los dos códigos.
const filas = rosterToList({
  encargado: "t1",
  chofer: "t1",
  pasajeros: [{ id: "t2", horas: 7, destajo: 0 }],
  horasRoles: { t1: { horas: 8, destajo: 3 } },
});
assert.deepEqual(
  filas,
  [
    { id: "t1", roles: ["E", "C"], horas: 8, destajo: 3 },
    { id: "t2", roles: [], horas: 7, destajo: 0 },
  ],
  "encargado+chofer se fusionan en una fila",
);

// Encargado y chofer distintos -> dos filas.
const separados = rosterToList({
  encargado: "t1",
  chofer: "t3",
  pasajeros: [],
  horasRoles: { t1: { horas: 8, destajo: 0 }, t3: { horas: 7, destajo: 0 } },
});
assert.deepEqual(
  separados.map((f) => f.roles),
  [["E"], ["C"]],
);

// Sin encargado ni chofer, sólo pasajeros.
assert.equal(rosterToList({ pasajeros: [{ id: "t9", horas: 5, destajo: 1 }] }).length, 1);
assert.equal(rosterToList({}).length, 0);

// --- formato -----------------------------------------------------------------
assert.equal(eur(9.5), "€9.50");
assert.equal(eur(null), "€0.00");
assert.equal(ddmm("2026-08-03"), "03/08");

console.log("cálculos OK");
