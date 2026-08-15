import { useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { usePartesDelDia } from '../datos/consultas';
import { useSesion } from '../auth/SesionProvider';
import { Card, Button, Eyebrow, EncabezadoApp, Vacio, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import TarjetaFurgonetaCampo from './TarjetaFurgonetaCampo';
import { fechaLarga, hoy } from '../lib/formato';

export default function InicioCampo() {
  const [params, setParams] = useSearchParams();
  const fecha = params.get('fecha') ?? hoy();
  const esHoy = fecha === hoy();
  const { data: partes, isLoading } = usePartesDelDia(fecha);
  const { salir } = useSesion();
  const ir = useNavigate();
  const [expandido, setExpandido] = useState(null);

  const diaAnterior = () => {
    const d = new Date(`${fecha}T00:00:00`);
    d.setDate(d.getDate() - 1);
    setParams({ fecha: d.toISOString().slice(0, 10) });
  };

  return (
    <div className="min-h-screen pb-28" style={{ background: PZ.fondo }}>
      <EncabezadoApp title="ESTAJOS" subtitle={esHoy ? 'Parte del día' : fechaLarga(fecha)} onLogout={salir} />

      <div className="px-4 pt-4 max-w-md mx-auto space-y-3">
        <Card>
          <Eyebrow>{esHoy ? 'Hoy' : 'Consulta'}</Eyebrow>
          <p className="text-sm capitalize" style={{ color: PZ.tinta }}>{fechaLarga(fecha)}</p>
          <div className="flex gap-2 mt-3">
            <Button variant="outline" onClick={diaAnterior}>Ver fecha anterior</Button>
            {!esHoy && <Button variant="ghost" onClick={() => setParams({})}>Volver a hoy</Button>}
          </div>
        </Card>

        {isLoading && <Cargando />}

        {!isLoading && partes?.length === 0 && (
          <Card><Vacio>{esHoy ? 'Todavía no hay partes de hoy' : 'No hay partes registrados este día'}</Vacio></Card>
        )}

        {partes?.map((p) => (
          <TarjetaFurgonetaCampo
            key={p.id}
            parte={p}
            abierto={expandido === p.id}
            onToggle={() => setExpandido((v) => (v === p.id ? null : p.id))}
          />
        ))}
      </div>

      {esHoy && (
        <div className="fixed bottom-0 inset-x-0 px-4 pt-4 pb-6 max-w-md mx-auto"
          style={{ background: `linear-gradient(to top, ${PZ.fondo} 70%, transparent)` }}>
          <Button variant="dark" onClick={() => ir('/campo/registro/furgoneta')}>+ Registrar furgoneta</Button>
        </div>
      )}
    </div>
  );
}
