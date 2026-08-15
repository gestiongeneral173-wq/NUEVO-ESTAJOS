import { useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { useTrabajadores, useSaldos, usePinesActivos, useCrearTrabajador,
         useGenerarPin, useAjustes, useGuardarAjustes, usePartesDelDia } from '../datos/consultas';
import { useSesion } from '../auth/SesionProvider';
import { Card, Input, Button, Eyebrow, Badge, BadgeGroup, HojaInferior, Vacio, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import { euros, nombreCompleto, hoy } from '../lib/formato';

const FILTROS = [
  { key: 'todos', label: 'Todos' },
  { key: 'mensual', label: 'Mensual' },
  { key: 'quincenal', label: 'Quincenal' },
  { key: 'encargados', label: 'Encargados' },
];

export default function PantallaRegistros() {
  const [params, setParams] = useSearchParams();
  const filtro = params.get('filtro') ?? 'todos';
  const q = params.get('q') ?? '';
  const ir = useNavigate();

  const { data: trabajadores, isLoading } = useTrabajadores();
  const { data: saldos } = useSaldos();
  const { data: pines } = usePinesActivos();

  const [nuevo, setNuevo] = useState(false);
  const [temporales, setTemporales] = useState(false);
  const [chofer, setChofer] = useState(false);
  const [pinModal, setPinModal] = useState(false);

  const pinPorTrabajador = useMemo(
    () => Object.fromEntries((pines ?? []).map((p) => [p.trabajador_id, p])), [pines]);

  const lista = useMemo(() => {
    const t = q.trim().toLowerCase();
    return (trabajadores ?? [])
      .filter((x) => filtro === 'todos' ? true
        : filtro === 'encargados' ? x.es_encargado
        : x.payment_period === filtro)
      .filter((x) => !t || nombreCompleto(x).toLowerCase().includes(t));
  }, [trabajadores, filtro, q]);

  if (isLoading) return <Cargando />;

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-4">
      <Card>
        <Eyebrow>Registros</Eyebrow>
        <div className="space-y-2">
          <Button variant="primary" onClick={() => setNuevo(true)}>Añadir trabajador</Button>
          <div className="grid grid-cols-2 gap-2">
            <Button variant="outline" onClick={() => setTemporales(true)}>Ver temporales</Button>
            <Button variant="outline" onClick={() => setChofer(true)}>Configurar chofer</Button>
          </div>
          <Button variant="outline" onClick={() => setPinModal(true)}>Generar PIN de encargados</Button>
        </div>

        <div className="flex gap-2 overflow-x-auto mt-4 -mx-1 px-1">
          {FILTROS.map((f) => (
            <Button key={f.key} variant="pill" active={filtro === f.key}
              onClick={() => setParams(f.key === 'todos' ? {} : { filtro: f.key })}>{f.label}</Button>
          ))}
        </div>

        <div className="mt-3">
          <Input placeholder="Buscar..." value={q}
            onChange={(e) => setParams({ ...(filtro !== 'todos' && { filtro }), q: e.target.value })} />
        </div>
      </Card>

      <div className="space-y-2">
        {lista.length === 0 && <Card><Vacio>No hay registros.</Vacio></Card>}
        {lista.map((t) => (
          <TarjetaTrabajador key={t.id} trabajador={t} saldo={saldos?.[t.id]}
            pin={pinPorTrabajador[t.id]} modoEncargados={filtro === 'encargados'}
            onClick={() => ir(`/central/registros/${t.id}`)} />
        ))}
      </div>

      <ModalNuevoTrabajador open={nuevo} onClose={() => setNuevo(false)} />
      <ModalVerTemporales open={temporales} onClose={() => setTemporales(false)} />
      <ModalConfigurarChofer open={chofer} onClose={() => setChofer(false)} />
      <ModalGenerarPIN open={pinModal} onClose={() => setPinModal(false)}
        encargados={(trabajadores ?? []).filter((t) => t.es_encargado)} pines={pinPorTrabajador} />
    </div>
  );
}

// ---------------------------------------------------------------------
export function TarjetaTrabajador({ trabajador, saldo, pin, modoEncargados, onClick }) {
  const debe = (saldo?.neto ?? 0) > 0;
  return (
    <button onClick={onClick}
      className="w-full bg-white rounded-xl px-4 py-3.5 border text-left flex items-center gap-3"
      style={{ borderColor: PZ.linea }}>
      <div className="flex-1 min-w-0">
        <div className="flex items-center gap-1.5 flex-wrap">
          <p className="font-medium text-[15px] truncate" style={{ color: PZ.tinta }}>{nombreCompleto(trabajador)}</p>
          <BadgeGroup codes={[trabajador.payment_period === 'mensual' ? 'M' : 'Q', trabajador.es_encargado && 'E']} />
        </div>
        <p className="text-[11px] cifra mt-1" style={{ color: PZ.suave }}>
          {trabajador.telefono}{pin && ` · PIN ··${pin.ultimos}`}
        </p>
      </div>
      <div className="text-right flex-shrink-0">
        {modoEncargados ? (
          <>
            <p className="cifra text-[15px] font-medium" style={{ color: PZ.tinta }}>{pin ? `··${pin.ultimos}` : '—'}</p>
            <p className="text-[11px]" style={{ color: PZ.suave }}>PIN de acceso</p>
          </>
        ) : (
          <>
            <p className="cifra text-[15px] font-medium" style={{ color: debe ? PZ.tinta : '#9DA19C' }}>
              {euros(saldo?.neto ?? 0)}
            </p>
            <p className="text-[11px]" style={{ color: PZ.suave }}>{debe ? 'por pagar' : 'al día'}</p>
          </>
        )}
      </div>
    </button>
  );
}

// ---------------------------------------------------------------------
function ModalNuevoTrabajador({ open, onClose }) {
  const crear = useCrearTrabajador();
  const [f, setF] = useState({ nombre: '', apellido: '', telefono: '', cuenta: '', payment_period: 'mensual', tarifa_hora: '' });
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value });

  const guardar = async () => {
    if (!f.nombre.trim() || !Number(f.tarifa_hora)) return;
    await crear.mutateAsync({
      nombre: f.nombre.trim(), apellido: f.apellido.trim(),
      telefono: f.telefono.trim() || null, cuenta: f.cuenta.trim() || null,
      payment_period: f.payment_period, tarifa_hora: Number(f.tarifa_hora),
    });
    setF({ nombre: '', apellido: '', telefono: '', cuenta: '', payment_period: 'mensual', tarifa_hora: '' });
    onClose();
  };

  return (
    <HojaInferior open={open} onClose={onClose} title="Nuevo Trabajador">
      <div className="space-y-2.5">
        <Input label="Nombre *" placeholder="Ej. Harry" value={f.nombre} onChange={set('nombre')} />
        <Input label="Apellido" placeholder="Potter" value={f.apellido} onChange={set('apellido')} />
        <Input label="Número (teléfono)" inputMode="tel" value={f.telefono} onChange={set('telefono')} />
        <Input label="Cuenta bancaria" placeholder="ES00 0000 0000 0000 0000" value={f.cuenta} onChange={set('cuenta')} />
        <div>
          <span className="eyebrow block mb-1.5" style={{ color: PZ.suave }}>Ciclo *</span>
          <div className="grid grid-cols-2 gap-2">
            <Button variant="pill" active={f.payment_period === 'mensual'}
              onClick={() => setF({ ...f, payment_period: 'mensual' })}>Mensual</Button>
            <Button variant="pill" active={f.payment_period === 'quincenal'}
              onClick={() => setF({ ...f, payment_period: 'quincenal' })}>Quincenal</Button>
          </div>
        </div>
        <Input label="Pago por hora (€) *" type="number" inputMode="decimal" value={f.tarifa_hora} onChange={set('tarifa_hora')} />
        <Button variant="dark" disabled={crear.isPending} onClick={guardar}>Guardar</Button>
      </div>
    </HojaInferior>
  );
}

// ---------------------------------------------------------------------
function ModalVerTemporales({ open, onClose }) {
  const { data: partes } = usePartesDelDia(hoy());
  const { data: ajustes } = useAjustes();
  const { perfil } = useSesion();
  const guardar = useGuardarAjustes();
  const [tarifa, setTarifa] = useState('');

  const temporales = (partes ?? []).flatMap((p) => (p.temporales ?? []).map((t) => ({ ...t, vehiculo: p.vehiculo?.nombre })));

  return (
    <HojaInferior open={open} onClose={onClose} title="Personal temporal de hoy">
      <div className="mb-4">
        <Input label="Tarifa por hora de temporales (€)" type="number" inputMode="decimal"
          placeholder={String(ajustes?.tarifa_temporal ?? '')}
          value={tarifa} onChange={(e) => setTarifa(e.target.value)} />
        <Button className="mt-2" variant="outline" disabled={!Number(tarifa)}
          onClick={async () => {
            await guardar.mutateAsync({ orgId: perfil.org_id, tarifa_temporal: Number(tarifa) });
            setTarifa('');
          }}>Guardar tarifa</Button>
      </div>
      {temporales.length === 0
        ? <Vacio>Sin temporales registrados hoy.</Vacio>
        : temporales.map((t) => (
          <div key={t.id} className="flex items-center gap-2 py-2 text-sm" style={{ borderTop: `1px solid ${PZ.linea}` }}>
            <span className="flex-1 flex items-center gap-1.5 truncate" style={{ color: PZ.tinta }}>
              {t.nombre}<Badge code="X" size={14} />
            </span>
            <span className="text-[11px]" style={{ color: PZ.suave }}>{t.vehiculo}</span>
            <span className="cifra text-[13px] font-semibold">{euros(t.horas * t.tarifa_hora + Number(t.destajo))}</span>
          </div>
        ))}
    </HojaInferior>
  );
}

// ---------------------------------------------------------------------
function ModalConfigurarChofer({ open, onClose }) {
  const { data: ajustes } = useAjustes();
  const { perfil } = useSesion();
  const guardar = useGuardarAjustes();
  const [valor, setValor] = useState('');

  return (
    <HojaInferior open={open} onClose={onClose} title="Configurar chofer">
      <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
        Tarifa actual: {euros(ajustes?.tarifa_chofer ?? 0)} por hora. Se aplica a quien conduce, en lugar de su tarifa habitual.
      </p>
      <Input label="Tarifa por hora de chofer (€)" type="number" inputMode="decimal"
        value={valor} onChange={(e) => setValor(e.target.value)} />
      <div className="grid grid-cols-2 gap-2 mt-3">
        <Button variant="outline" onClick={onClose}>Cancelar</Button>
        <Button variant="dark" disabled={!Number(valor)}
          onClick={async () => {
            await guardar.mutateAsync({ orgId: perfil.org_id, tarifa_chofer: Number(valor) });
            setValor(''); onClose();
          }}>Guardar</Button>
      </div>
    </HojaInferior>
  );
}

// ---------------------------------------------------------------------
function ModalGenerarPIN({ open, onClose, encargados, pines }) {
  const generar = useGenerarPin();
  const [reciente, setReciente] = useState(null);
  const [q, setQ] = useState('');

  const lista = encargados.filter((e) => !q.trim() || nombreCompleto(e).toLowerCase().includes(q.trim().toLowerCase()));

  return (
    <HojaInferior open={open} onClose={() => { setReciente(null); onClose(); }} title="Generar PIN de encargados">
      {reciente && (
        <div className="rounded-xl p-4 mb-4 text-center" style={{ background: '#F0F4F1' }}>
          <p className="eyebrow" style={{ color: PZ.suave }}>PIN generado</p>
          <p className="cifra text-2xl font-semibold tracking-widest" style={{ color: PZ.tinta }}>{reciente.pin}</p>
          <p className="text-[11px] mt-2" style={{ color: PZ.medio }}>
            Anótalo ahora: por seguridad no se puede volver a consultar. Solo se guarda su huella cifrada.
          </p>
        </div>
      )}

      <Input placeholder="Buscar encargado…" value={q} onChange={(e) => setQ(e.target.value)} />
      <div className="mt-3 space-y-1 max-h-60 overflow-y-auto">
        {lista.map((e) => (
          <div key={e.id} className="flex items-center gap-2 py-2" style={{ borderTop: `1px solid ${PZ.linea}` }}>
            <span className="flex-1 text-sm truncate" style={{ color: PZ.tinta }}>{nombreCompleto(e)}</span>
            {pines[e.id] && <span className="text-[11px]" style={{ color: PZ.suave }}>ya tiene PIN</span>}
            <button
              onClick={async () => {
                const pin = await generar.mutateAsync(e.id);
                setReciente({ id: e.id, pin });
              }}
              className="px-3 py-1.5 rounded-lg text-xs font-semibold"
              style={{ background: PZ.tinta, color: '#fff' }}>
              {pines[e.id] ? 'Regenerar' : 'Generar'}
            </button>
          </div>
        ))}
        {lista.length === 0 && <Vacio>No hay encargados registrados.</Vacio>}
      </div>
    </HojaInferior>
  );
}
