import { Card, Badge, BadgeGroup, IconoCircular, PZ } from '../ui';
import { euros, horas, nombreCompleto } from '../lib/formato';

const CODIGO_ROL = { chofer: 'C', ayudante: 'A', pasajero: 'P' };

export default function TarjetaFurgonetaCampo({ parte, abierto, onToggle }) {
  const jornadas = parte.jornadas ?? [];
  const temporales = parte.temporales ?? [];
  const total = jornadas.reduce((s, j) => s + j.horas * j.tarifa_hora + Number(j.destajo), 0)
    + temporales.reduce((s, t) => s + t.horas * t.tarifa_hora + Number(t.destajo), 0);

  return (
    <Card className="!p-0 overflow-hidden">
      <button onClick={onToggle} className="w-full flex items-center gap-3 px-4 py-3.5 text-left">
        <IconoCircular size="md" shape="square">▣</IconoCircular>
        <div className="flex-1 min-w-0">
          <p className="font-semibold text-sm truncate" style={{ color: PZ.tinta }}>{parte.vehiculo?.nombre}</p>
          <p className="text-[11px]" style={{ color: PZ.suave }}>
            {jornadas.length} de {parte.vehiculo?.plazas_totales} plazas
            {temporales.length > 0 && ` · ${temporales.length} temporal`}
          </p>
        </div>
        <div className="text-right">
          <p className="cifra text-[15px] font-medium" style={{ color: PZ.tinta }}>{euros(total)}</p>
          <p className="text-[11px]" style={{ color: PZ.suave }}>{abierto ? 'ocultar' : 'ver equipo'}</p>
        </div>
      </button>

      {abierto && (
        <div className="px-4 pb-3 border-t" style={{ borderColor: PZ.linea }}>
          <div className="flex text-[10px] uppercase pt-2 pb-1" style={{ color: PZ.suave }}>
            <span className="flex-1">Persona</span><span className="w-12 text-right">Horas</span>
            <span className="w-14 text-right">Destajo</span><span className="w-14 text-right">Total</span>
          </div>
          {jornadas.map((j) => (
            <div key={j.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span className="flex-1 min-w-0 flex items-center gap-1.5 truncate">
                {nombreCompleto(j.trabajador)}
                <BadgeGroup codes={[CODIGO_ROL[j.rol], j.trabajador?.es_encargado && 'E']} size={14} />
              </span>
              <span className="w-12 text-right cifra">{j.horas}</span>
              <span className="w-14 text-right cifra">{euros(j.destajo)}</span>
              <span className="w-14 text-right cifra font-semibold">{euros(j.horas * j.tarifa_hora + Number(j.destajo))}</span>
            </div>
          ))}
          {temporales.map((t) => (
            <div key={t.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.medio }}>
              <span className="flex-1 min-w-0 flex items-center gap-1.5 truncate">
                {t.nombre}<Badge code="X" size={14} />
              </span>
              <span className="w-12 text-right cifra">{t.horas}</span>
              <span className="w-14 text-right cifra">{euros(t.destajo)}</span>
              <span className="w-14 text-right cifra font-semibold">{euros(t.horas * t.tarifa_hora + Number(t.destajo))}</span>
            </div>
          ))}
        </div>
      )}
    </Card>
  );
}
