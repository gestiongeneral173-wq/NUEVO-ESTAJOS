import { useMemo, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useTrabajadores, useSaldos, useVehiculos, useAjustes,
         useAgregarJornadaManual } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, IconoCircular, BadgeGroup, Vacio, HojaInferior, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import PanelLiquidacion from './PanelLiquidacion';
import PanelAdelanto from './PanelAdelanto';
import { euros, nombreCompleto, hoy } from '../lib/formato';

export default function PantallaEscanear() {
  const { trabajadorId, accion } = useParams();
  const ir = useNavigate();
  const [q, setQ] = useState('');
  const [horas, setHoras] = useState(false);

  const { data: trabajadores, isLoading } = useTrabajadores();
  const { data: saldos } = useSaldos();

  const lista = useMemo(() => {
    const t = q.trim().toLowerCase();
    return (trabajadores ?? [])
      .filter((x) => !t || nombreCompleto(x).toLowerCase().includes(t) || (x.telefono ?? '').includes(t))
      .map((x) => ({ ...x, saldo: saldos?.[x.id] }))
      .sort((a, b) => (b.saldo?.neto ?? 0) - (a.saldo?.neto ?? 0));
  }, [q, trabajadores, saldos]);

  const actual = trabajadores?.find((t) => t.id === trabajadorId);
  const saldo = saldos?.[trabajadorId];

  if (isLoading) return <Cargando />;

  // ---- Pantallas intermedias ----
  if (actual && accion === 'pagar') {
    return <PanelLiquidacion trabajador={actual} saldo={saldo} onVolver={() => ir(`/central/escanear/${trabajadorId}`)} onPagado={() => ir('/central/escanear')} />;
  }
  if (actual && accion === 'adelanto') {
    return <PanelAdelanto trabajador={actual} onVolver={() => ir(`/central/escanear/${trabajadorId}`)} />;
  }

  // ---- Menu de acciones ----
  if (actual) {
    const alDia = (saldo?.neto ?? 0) <= 0;
    return (
      <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-4">
        <Card>
          <div className="flex items-center gap-3">
            <IconoCircular size="lg">●</IconoCircular>
            <div className="flex-1 min-w-0">
              <p className="font-semibold text-[15px] truncate" style={{ color: PZ.tinta }}>{nombreCompleto(actual)}</p>
              <p className="text-[11px]" style={{ color: PZ.suave }}>{actual.telefono}</p>
            </div>
            <BadgeGroup codes={[actual.payment_period === 'mensual' ? 'M' : 'Q', actual.es_encargado && 'E']} />
          </div>
          <div className="mt-4 rounded-xl p-3 text-center" style={{ background: '#F8F8F6' }}>
            <p className="eyebrow" style={{ color: PZ.suave }}>Pendiente</p>
            <p className="cifra text-[22px] font-medium" style={{ color: alDia ? '#9DA19C' : PZ.tinta }}>
              {euros(saldo?.neto ?? 0)}
            </p>
          </div>
        </Card>

        <Card>
          <Eyebrow>¿Qué deseas hacer?</Eyebrow>
          <div className="space-y-2">
            <Button variant="primary" disabled={alDia} onClick={() => ir(`/central/escanear/${trabajadorId}/pagar`)}>
              Pagar empleado
            </Button>
            <Button variant="outline" onClick={() => ir(`/central/escanear/${trabajadorId}/adelanto`)}>Dar adelanto</Button>
            <Button variant="outline" onClick={() => setHoras(true)}>Agregar horas</Button>
            <Button variant="ghost" onClick={() => ir('/central/escanear')}>Cancelar</Button>
          </div>
        </Card>

        <ModalAgregarHoras open={horas} onClose={() => setHoras(false)} trabajador={actual} />
      </div>
    );
  }

  // ---- Buscador ----
  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-4">
      <Card>
        <Eyebrow>Buscar trabajador</Eyebrow>
        <div className="flex flex-col items-center py-4">
          <IconoCircular size="xl" shape="square">⌕</IconoCircular>
          <p className="text-xs text-center mt-4" style={{ color: PZ.medio }}>
            Busca por nombre o teléfono para ver las opciones del trabajador.
          </p>
        </div>
        <Input placeholder="Nombre o teléfono del trabajador" value={q} onChange={(e) => setQ(e.target.value)} />
        <div className="mt-3 space-y-1 max-h-80 overflow-y-auto">
          {lista.map((t) => {
            const pagado = (t.saldo?.neto ?? 0) <= 0;
            return (
              <button key={t.id} onClick={() => ir(`/central/escanear/${t.id}`)}
                className="w-full flex items-center justify-between gap-2 px-3 py-2.5 rounded-xl text-left"
                style={{ background: pagado ? '#F0F4F1' : '#F8F8F6' }}>
                <div className="min-w-0">
                  <div className="flex items-center gap-1.5">
                    <p className="text-sm font-semibold truncate" style={{ color: PZ.tinta }}>{nombreCompleto(t)}</p>
                    <BadgeGroup codes={[t.payment_period === 'mensual' ? 'M' : 'Q']} size={14} />
                  </div>
                  <p className="text-[11px]" style={{ color: PZ.suave }}>{t.telefono}</p>
                </div>
                {pagado
                  ? <span className="text-[11px] px-2 py-0.5 rounded-full" style={{ background: '#DCEEE2', color: '#2F5C46' }}>Pagado</span>
                  : <span className="cifra text-[13px] font-semibold" style={{ color: PZ.tinta }}>{euros(t.saldo?.neto ?? 0)}</span>}
              </button>
            );
          })}
          {lista.length === 0 && <Vacio>Sin coincidencias.</Vacio>}
        </div>
      </Card>
    </div>
  );
}

// ---------------------------------------------------------------------
function ModalAgregarHoras({ open, onClose, trabajador }) {
  const { data: vehiculos } = useVehiculos();
  const [horas, setHoras] = useState('8');
  const [destajo, setDestajo] = useState('0');
  const [vehiculoId, setVehiculoId] = useState('');
  const agregar = useAgregarJornadaManual();

  const guardar = async () => {
    if (!vehiculoId) return;
    await agregar.mutateAsync({
      trabajadorId: trabajador.id, fecha: hoy(),
      horas: Number(horas) || 0, destajo: Number(destajo) || 0,
      vehiculoId, tarifaHora: trabajador.tarifa_hora,
    });
    onClose();
  };

  return (
    <HojaInferior open={open} onClose={onClose} title="Agregar horas · Hoy">
      <label className="block mb-3">
        <span className="eyebrow block mb-1.5" style={{ color: PZ.suave }}>Furgoneta</span>
        <select value={vehiculoId} onChange={(e) => setVehiculoId(e.target.value)}
          className="w-full min-h-[44px] px-3 rounded-lg text-sm bg-white"
          style={{ border: `1px solid ${PZ.linea}`, color: PZ.tinta }}>
          <option value="">Elige una furgoneta</option>
          {vehiculos?.map((v) => <option key={v.id} value={v.id}>{v.nombre}</option>)}
        </select>
      </label>
      <div className="grid grid-cols-2 gap-2 mb-4">
        <Input label="Horas trabajadas" type="number" inputMode="decimal" value={horas} onChange={(e) => setHoras(e.target.value)} />
        <Input label="Destajo (€)" type="number" inputMode="decimal" value={destajo} onChange={(e) => setDestajo(e.target.value)} />
      </div>
      <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
        Se guarda en el parte de hoy y queda marcada como registrada por Central.
      </p>
      <div className="grid grid-cols-2 gap-2">
        <Button variant="outline" onClick={onClose}>Cancelar</Button>
        <Button variant="dark" disabled={!vehiculoId || agregar.isPending} onClick={guardar}>Registrar</Button>
      </div>
    </HojaInferior>
  );
}
