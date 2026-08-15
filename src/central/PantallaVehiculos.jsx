import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useVehiculos, useSaldosVehiculo, useCrearVehiculo } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, IconoCircular, HojaInferior, Vacio, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import { euros } from '../lib/formato';

export default function PantallaVehiculos() {
  const { data: vehiculos, isLoading } = useVehiculos();
  const { data: saldos } = useSaldosVehiculo();
  const [nuevo, setNuevo] = useState(false);
  const ir = useNavigate();

  if (isLoading) return <Cargando />;

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
      <Card>
        <Eyebrow>Vehículos</Eyebrow>
        <Button variant="primary" onClick={() => setNuevo(true)}>Añadir vehículo</Button>
      </Card>

      {vehiculos?.length === 0 && <Card><Vacio>No hay vehículos.</Vacio></Card>}

      {vehiculos?.map((v) => (
        <TarjetaVehiculo key={v.id} vehiculo={v} saldo={saldos?.[v.id]}
          onVerDetalle={() => ir(`/central/vehiculos/${v.id}`)} />
      ))}

      <ModalNuevoVehiculo open={nuevo} onClose={() => setNuevo(false)} />
    </div>
  );
}

export function TarjetaVehiculo({ vehiculo, saldo, onVerDetalle }) {
  return (
    <Card>
      <div className="flex items-center gap-3">
        <IconoCircular size="md" shape="square">▣</IconoCircular>
        <div className="flex-1 min-w-0 cursor-pointer" onClick={onVerDetalle}>
          <p className="font-semibold text-sm" style={{ color: PZ.tinta }}>{vehiculo.nombre}</p>
          <p className="text-[11px]" style={{ color: PZ.medio }}>
            {vehiculo.matricula ?? '—'} · {vehiculo.plazas_totales} plazas
          </p>
        </div>
      </div>

      <div className="flex items-center gap-1 mt-3 pt-3" style={{ borderTop: `1px solid ${PZ.linea}` }}>
        <div className="flex-1 rounded-lg px-3 py-1.5 text-center" style={{ background: '#F8F8F6' }}>
          <p className="eyebrow" style={{ color: PZ.suave }}>Tarifa/plaza</p>
          <p className="font-semibold text-xs cifra" style={{ color: PZ.tinta }}>{euros(vehiculo.tarifa_plaza)}</p>
        </div>
        <div className="flex-1 rounded-lg px-3 py-1.5 text-center" style={{ background: '#FAF2F0' }}>
          <p className="eyebrow" style={{ color: PZ.suave }}>Adelantos</p>
          <p className="font-semibold text-xs cifra" style={{ color: PZ.alerta }}>{euros(saldo?.adelantos ?? 0)}</p>
        </div>
      </div>

      <Button className="mt-3" variant="dark" onClick={onVerDetalle}>Ver adelantos y detalle</Button>
    </Card>
  );
}

function ModalNuevoVehiculo({ open, onClose }) {
  const crear = useCrearVehiculo();
  const [f, setF] = useState({ nombre: '', matricula: '', plazas_totales: '8', tarifa_plaza: '' });
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });

  return (
    <HojaInferior open={open} onClose={onClose} title="Nuevo Vehículo">
      <div className="space-y-2.5">
        <Input label="Nombre *" value={f.nombre} onChange={set('nombre')} />
        <Input label="Matrícula (opcional)" value={f.matricula} onChange={set('matricula')} />
        <Input label="Plazas totales" type="number" inputMode="numeric" value={f.plazas_totales} onChange={set('plazas_totales')} />
        <Input label="Tarifa por plaza (€) *" type="number" inputMode="decimal" value={f.tarifa_plaza} onChange={set('tarifa_plaza')} />
        <p className="text-[11px]" style={{ color: PZ.suave }}>
          Ciclo de pago: Quincenal (fijo, no editable).
        </p>
        <Button variant="dark" disabled={crear.isPending}
          onClick={async () => {
            if (!f.nombre.trim() || !Number(f.tarifa_plaza)) return;
            await crear.mutateAsync({
              nombre: f.nombre.trim(), matricula: f.matricula.trim() || null,
              plazas_totales: Number(f.plazas_totales) || 8, tarifa_plaza: Number(f.tarifa_plaza),
            });
            setF({ nombre: '', matricula: '', plazas_totales: '8', tarifa_plaza: '' });
            onClose();
          }}>Guardar</Button>
      </div>
    </HojaInferior>
  );
}
