import { useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useVehiculos, useTrabajadores, useAjustes, useEnviarParte, usePartesDelDia } from '../datos/consultas';
import { Card, Button, Eyebrow, EncabezadoApp, Badge, BadgeGroup, IconoCircular, Vacio, PZ } from '../ui';
import BuscadorPersonal from './BuscadorPersonal';
import ModalJornada from './ModalJornada';
import ModalTemporal from './ModalTemporal';
import { euros, hoy, nombreCompleto } from '../lib/formato';

const PASOS = ['furgoneta', 'equipo', 'envio', 'enviado'];
const CODIGO_ROL = { chofer: 'C', ayudante: 'A', pasajero: 'P' };

export default function FlujoRegistro() {
  const { paso = 'furgoneta' } = useParams();
  const ir = useNavigate();
  const fecha = hoy();

  const { data: vehiculos } = useVehiculos();
  const { data: trabajadores } = useTrabajadores();
  const { data: ajustes } = useAjustes();
  const { data: partesHoy } = usePartesDelDia(fecha);
  const enviar = useEnviarParte();

  const [vehiculo, setVehiculo] = useState(null);
  const [equipo, setEquipo] = useState([]);       // [{trabajador, rol, horas, destajo}]
  const [temporales, setTemporales] = useState([]);
  const [buscando, setBuscando] = useState(false);
  const [editando, setEditando] = useState(null);
  const [temporal, setTemporal] = useState(false);
  const [error, setError] = useState('');

  const ocupadas = new Set((partesHoy ?? []).map((p) => p.vehiculo_id));
  const chofer = equipo.find((e) => e.rol === 'chofer');
  const yaEnEquipo = new Set(equipo.map((e) => e.trabajador.id));

  const irA = (p) => ir(`/campo/registro/${p}`);

  const agregar = (trabajador) => {
    setBuscando(false);
    setEditando({ trabajador, rol: 'pasajero', horas: 8, destajo: 0, nuevo: true });
  };

  const guardarJornada = (j) => {
    setEquipo((prev) => {
      const sin = prev.filter((e) => e.trabajador.id !== j.trabajador.id);
      // Solo puede haber un chofer
      const limpio = j.rol === 'chofer' ? sin.map((e) => (e.rol === 'chofer' ? { ...e, rol: 'pasajero' } : e)) : sin;
      return [...limpio, { trabajador: j.trabajador, rol: j.rol, horas: j.horas, destajo: j.destajo }];
    });
    setEditando(null);
  };

  const enviarParte = async () => {
    setError('');
    if (!chofer) { setError('Falta asignar un chofer antes de enviar.'); return; }
    try {
      await enviar.mutateAsync({
        fecha,
        vehiculoId: vehiculo.id,
        choferId: chofer.trabajador.id,
        jornadas: equipo.map((e) => ({
          trabajador_id: e.trabajador.id, rol: e.rol, horas: e.horas, destajo: e.destajo,
        })),
        temporales: temporales.map((t) => ({ nombre: t.nombre, horas: t.horas, destajo: t.destajo })),
      });
      irA('enviado');
    } catch (e) {
      setError(e.message ?? 'No se pudo enviar el parte');
    }
  };

  // ---------------- Paso 4: confirmacion ----------------
  if (paso === 'enviado') {
    return (
      <div className="min-h-screen flex flex-col items-center justify-center px-8" style={{ background: PZ.fondo }}>
        <IconoCircular size="xl">✓</IconoCircular>
        <p className="font-semibold text-lg mt-4" style={{ color: PZ.tinta }}>Parte enviado</p>
        <p className="text-[13px] mt-1 mb-8 text-center" style={{ color: PZ.suave }}>
          Central ya puede verlo. Si te equivocaste, puedes volver a enviarlo hoy mismo.
        </p>
        <Button variant="dark" onClick={() => ir('/campo/inicio')}>Volver al inicio</Button>
      </div>
    );
  }

  const indice = PASOS.indexOf(paso);

  return (
    <div className="min-h-screen pb-28" style={{ background: PZ.fondo }}>
      <EncabezadoApp
        title="Registrar furgoneta"
        subtitle={`Paso ${indice + 1} de 3`}
        onBack={() => (indice === 0 ? ir('/campo/inicio') : irA(PASOS[indice - 1]))}
      />

      <div className="px-4 pt-4 max-w-md mx-auto space-y-3">
        <div className="flex gap-1.5">
          {PASOS.slice(0, 3).map((p, i) => (
            <span key={p} className="h-1 flex-1 rounded-full"
              style={{ background: i <= indice ? PZ.tinta : PZ.linea }} />
          ))}
        </div>

        {/* ---------------- Paso 1 ---------------- */}
        {paso === 'furgoneta' && (
          <Card>
            <Eyebrow>Elige tu furgoneta</Eyebrow>
            <div className="space-y-2">
              {vehiculos?.map((v) => {
                const usada = ocupadas.has(v.id);
                return (
                  <button key={v.id} disabled={usada}
                    onClick={() => { setVehiculo(v); irA('equipo'); }}
                    className="w-full flex items-center gap-3 px-3 py-3 rounded-xl text-left disabled:opacity-40"
                    style={{ background: '#F8F8F6' }}>
                    <IconoCircular size="sm" shape="square">▣</IconoCircular>
                    <div className="flex-1 min-w-0">
                      <p className="text-sm font-semibold" style={{ color: PZ.tinta }}>{v.nombre}</p>
                      <p className="text-[11px]" style={{ color: PZ.suave }}>
                        {v.matricula ?? 'sin matrícula'} · {v.plazas_totales} plazas
                      </p>
                    </div>
                    {usada && <span className="text-[11px]" style={{ color: PZ.oro }}>Ya registrada hoy</span>}
                  </button>
                );
              })}
              {vehiculos?.length === 0 && <Vacio>No hay vehículos.</Vacio>}
            </div>
          </Card>
        )}

        {/* ---------------- Paso 2 ---------------- */}
        {paso === 'equipo' && vehiculo && (
          <>
            <Card>
              <div className="flex items-center justify-between">
                <div>
                  <Eyebrow>Equipo</Eyebrow>
                  <p className="text-sm font-semibold" style={{ color: PZ.tinta }}>{vehiculo.nombre}</p>
                </div>
                <p className="cifra text-sm" style={{ color: equipo.length > vehiculo.plazas_totales ? PZ.alerta : PZ.suave }}>
                  {equipo.length}/{vehiculo.plazas_totales}
                </p>
              </div>

              <div className="mt-3 space-y-1.5">
                {equipo.map((e) => (
                  <button key={e.trabajador.id} onClick={() => setEditando({ ...e })}
                    className="w-full flex items-center gap-2 px-3 py-2.5 rounded-xl text-left" style={{ background: '#F8F8F6' }}>
                    <span className="flex-1 min-w-0 flex items-center gap-1.5 truncate text-sm" style={{ color: PZ.tinta }}>
                      {nombreCompleto(e.trabajador)}
                      <BadgeGroup codes={[CODIGO_ROL[e.rol], e.trabajador.es_encargado && 'E']} size={14} />
                    </span>
                    <span className="cifra text-[13px]" style={{ color: PZ.medio }}>{e.horas} h</span>
                    <span className="cifra text-[13px]" style={{ color: PZ.medio }}>{euros(e.destajo)}</span>
                  </button>
                ))}
                {temporales.map((t, i) => (
                  <div key={i} className="flex items-center gap-2 px-3 py-2.5 rounded-xl" style={{ background: '#FAF2F0' }}>
                    <span className="flex-1 flex items-center gap-1.5 text-sm truncate" style={{ color: PZ.tinta }}>
                      {t.nombre}<Badge code="X" size={14} />
                    </span>
                    <span className="cifra text-[13px]" style={{ color: PZ.medio }}>{t.horas} h</span>
                    <button onClick={() => setTemporales((p) => p.filter((_, k) => k !== i))} style={{ color: PZ.alerta }}>✕</button>
                  </div>
                ))}
                {equipo.length === 0 && temporales.length === 0 && <Vacio>Aún no has agregado a nadie.</Vacio>}
              </div>

              <div className="grid grid-cols-2 gap-2 mt-4">
                <Button variant="outline" onClick={() => setBuscando(true)}>Agregar personal</Button>
                <Button variant="outline" onClick={() => setTemporal(true)}>+ Agregar temporal</Button>
              </div>
            </Card>

            {!chofer && (
              <p className="text-[11px] text-center" style={{ color: PZ.oro }}>Falta asignar un chofer.</p>
            )}

            <Button variant="dark" disabled={equipo.length === 0} onClick={() => irA('envio')}>Continuar</Button>
          </>
        )}

        {/* ---------------- Paso 3 ---------------- */}
        {paso === 'envio' && vehiculo && (
          <>
            <Card>
              <Eyebrow>Revisar y enviar</Eyebrow>
              <p className="text-sm font-semibold mb-3" style={{ color: PZ.tinta }}>{vehiculo.nombre}</p>
              {[...equipo, ...temporales.map((t) => ({ ...t, temporal: true }))].map((e, i) => {
                const tarifa = e.temporal ? (ajustes?.tarifa_temporal ?? 0)
                  : e.rol === 'chofer' ? (ajustes?.tarifa_chofer ?? 0) : e.trabajador.tarifa_hora;
                return (
                  <div key={i} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
                    <span className="flex-1 truncate">{e.temporal ? e.nombre : nombreCompleto(e.trabajador)}</span>
                    <span className="w-12 text-right cifra">{e.horas} h</span>
                    <span className="w-16 text-right cifra font-semibold">{euros(e.horas * tarifa + Number(e.destajo))}</span>
                  </div>
                );
              })}
            </Card>

            {error && <p className="text-[12px] text-center" style={{ color: PZ.alerta }}>{error}</p>}

            <Button variant="primary" disabled={enviar.isPending} onClick={enviarParte}>
              {enviar.isPending ? 'Enviando…' : 'Enviar parte'}
            </Button>
          </>
        )}
      </div>

      <BuscadorPersonal
        open={buscando}
        onClose={() => setBuscando(false)}
        trabajadores={(trabajadores ?? []).filter((t) => !yaEnEquipo.has(t.id))}
        onElegir={agregar}
      />
      <ModalJornada
        jornada={editando}
        onClose={() => setEditando(null)}
        onGuardar={guardarJornada}
        onQuitar={(id) => { setEquipo((p) => p.filter((e) => e.trabajador.id !== id)); setEditando(null); }}
      />
      <ModalTemporal
        open={temporal}
        onClose={() => setTemporal(false)}
        tarifa={ajustes?.tarifa_temporal ?? 0}
        onGuardar={(t) => { setTemporales((p) => [...p, t]); setTemporal(false); }}
      />
    </div>
  );
}
