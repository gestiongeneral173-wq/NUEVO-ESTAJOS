import { useMemo } from 'react';
import { useSaldos, useSaldosVehiculo, useTrabajadores, useVehiculos } from '../datos/consultas';
import { Card, Eyebrow, TarjetaMetrica } from '../ui';
import Cargando from '../ui/Cargando';
import PanelListasPago from './PanelListasPago';
import { eurosCorto } from '../lib/formato';

export default function PantallaResumen() {
  const { data: trabajadores, isLoading } = useTrabajadores();
  const { data: vehiculos } = useVehiculos();
  const { data: saldos } = useSaldos();
  const { data: saldosVeh } = useSaldosVehiculo();

  const totales = useMemo(() => {
    const vals = Object.values(saldos ?? {});
    const valsV = Object.values(saldosVeh ?? {});
    const suma = (a, k) => a.reduce((s, x) => s + Number(x[k] ?? 0), 0);
    return {
      devengado: suma(vals, 'devengado'),
      adelantos: suma(vals, 'adelantos'),
      neto: suma(vals, 'neto'),
      quincenales: (trabajadores ?? []).filter((t) => t.payment_period === 'quincenal').length,
      mensuales: (trabajadores ?? []).filter((t) => t.payment_period === 'mensual').length,
      netoVeh: suma(valsV, 'neto'),
      adelantosVeh: suma(valsV, 'adelantos'),
    };
  }, [saldos, saldosVeh, trabajadores]);

  if (isLoading) return <Cargando />;

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-4">
      <Card>
        <Eyebrow>Resumen General</Eyebrow>
        <div className="grid grid-cols-2 gap-2">
          <TarjetaMetrica value={eurosCorto(totales.devengado)} label="devengado" />
          <TarjetaMetrica value={eurosCorto(totales.adelantos)} label="adelantos" color="alerta" />
          <TarjetaMetrica value={trabajadores?.length ?? 0} label="empleados" />
          <TarjetaMetrica value={eurosCorto(totales.neto)} label="neto a pagar" color="acento" />
        </div>
        <div className="grid grid-cols-2 gap-2 mt-2">
          <TarjetaMetrica value={totales.quincenales} label="quincenales" color="oro" />
          <TarjetaMetrica value={totales.mensuales} label="mensuales" />
        </div>
      </Card>

      <PanelListasPago tipo="empleado" />

      <Card>
        <Eyebrow>Resumen Furgonetas</Eyebrow>
        <div className="grid grid-cols-2 gap-2">
          <TarjetaMetrica value={vehiculos?.length ?? 0} label="furgonetas" />
          <TarjetaMetrica value={eurosCorto(totales.netoVeh)} label="neto a pagar" color="acento" />
        </div>
      </Card>

      <PanelListasPago tipo="furgoneta" />
    </div>
  );
}
