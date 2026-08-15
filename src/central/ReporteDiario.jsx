import { useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { usePartesDelDia, useBorrarJornadas } from '../datos/consultas';
import { Card, Button, Eyebrow, Badge, BadgeGroup, ConfirmModal, Vacio, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import { euros, fechaLarga, hoy, nombreCompleto } from '../lib/formato';

const CODIGO_ROL = { chofer: 'C', ayudante: 'A', pasajero: 'P' };

export default function ReporteDiario() {
  const [params, setParams] = useSearchParams();
  const fecha = params.get('fecha') ?? hoy();
  const { data: partes, isLoading } = usePartesDelDia(fecha);
  const borrar = useBorrarJornadas();
  const [sel, setSel] = useState(new Set());
  const [confirmar, setConfirmar] = useState(false);

  const alternar = (id) => setSel((p) => {
    const n = new Set(p); n.has(id) ? n.delete(id) : n.add(id); return n;
  });

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
      <Card>
        <Eyebrow>Reporte Diario</Eyebrow>
        <input type="date" value={fecha} onChange={(e) => setParams({ fecha: e.target.value })}
          className="w-full min-h-[44px] px-3 rounded-lg text-sm bg-white"
          style={{ border: `1px solid ${PZ.linea}`, color: PZ.tinta }} />
        <p className="text-[11px] mt-2 capitalize" style={{ color: PZ.suave }}>{fechaLarga(fecha)}</p>
      </Card>

      {isLoading && <Cargando />}
      {!isLoading && partes?.length === 0 && <Card><Vacio>Sin datos para esta fecha.</Vacio></Card>}

      {partes?.map((p) => (
        <Card key={p.id}>
          <div className="flex items-center justify-between mb-3">
            <div>
              <p className="font-semibold text-sm" style={{ color: PZ.tinta }}>{p.vehiculo?.nombre}</p>
              <p className="text-[11px]" style={{ color: PZ.suave }}>
                {p.encargado ? `Encargado: ${nombreCompleto(p.encargado)}` : 'Sin encargado asignado'}
              </p>
            </div>
            <span className="text-[11px]" style={{ color: PZ.suave }}>{p.jornadas.length} jornadas</span>
          </div>

          <div className="flex text-[10px] uppercase pb-1" style={{ color: PZ.suave }}>
            <span className="w-5" /><span className="flex-1">Persona</span>
            <span className="w-10 text-right">Horas</span><span className="w-14 text-right">Total</span>
          </div>

          {p.jornadas.map((j) => (
            <div key={j.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <input type="checkbox" className="w-5" checked={sel.has(j.id)} onChange={() => alternar(j.id)} />
              <span className="flex-1 min-w-0 flex items-center gap-1.5 truncate">
                {nombreCompleto(j.trabajador)}
                <BadgeGroup codes={[CODIGO_ROL[j.rol], j.origen === 'central' && 'A']} size={13} />
              </span>
              <span className="w-10 text-right cifra">{j.horas}</span>
              <span className="w-14 text-right cifra font-semibold">
                {euros(j.horas * j.tarifa_hora + Number(j.destajo))}
              </span>
            </div>
          ))}

          {p.temporales.map((t) => (
            <div key={t.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.medio }}>
              <span className="w-5" />
              <span className="flex-1 flex items-center gap-1.5 truncate">{t.nombre}<Badge code="X" size={13} /></span>
              <span className="w-10 text-right cifra">{t.horas}</span>
              <span className="w-14 text-right cifra font-semibold">
                {euros(t.horas * t.tarifa_hora + Number(t.destajo))}
              </span>
            </div>
          ))}
        </Card>
      ))}

      {sel.size > 0 && (
        <Button variant="danger" onClick={() => setConfirmar(true)}>
          ELIMINAR SELECCIONADOS ({sel.size})
        </Button>
      )}

      <ConfirmModal
        open={confirmar} onClose={() => setConfirmar(false)}
        onConfirm={async () => { await borrar.mutateAsync([...sel]); setSel(new Set()); }}
        title="Eliminar registros seleccionados" peligro
        mensaje={`Se eliminarán ${sel.size} jornadas. Esta acción no se puede deshacer.`}
        textoConfirmar="Eliminar"
      />
    </div>
  );
}
