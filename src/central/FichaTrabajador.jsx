import { useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useTrabajador, useSaldos, useJornadasDeTrabajador, useAdelantos, usePagos,
         useActualizarTrabajador, useDarBajaTrabajador } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, BadgeGroup, SeccionColapsable, ConfirmModal, Vacio, EncabezadoApp, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import { euros, fechaCorta, nombreCompleto } from '../lib/formato';

export default function FichaTrabajador() {
  const { trabajadorId } = useParams();
  const ir = useNavigate();
  const { data: t, isLoading } = useTrabajador(trabajadorId);
  const { data: saldos } = useSaldos();
  const { data: jornadas } = useJornadasDeTrabajador(trabajadorId);
  const { data: adelantos } = useAdelantos(trabajadorId);
  const { data: pagos } = usePagos(trabajadorId);
  const actualizar = useActualizarTrabajador();
  const baja = useDarBajaTrabajador();

  const [editando, setEditando] = useState(false);
  const [borrador, setBorrador] = useState(null);
  const [confirmarBaja, setConfirmarBaja] = useState(false);

  if (isLoading) return <Cargando />;
  if (!t) return <Card className="m-4"><Vacio>Trabajador no encontrado.</Vacio></Card>;

  const saldo = saldos?.[t.id];
  const abrirEdicion = () => { setBorrador({ ...t }); setEditando(true); };

  return (
    <>
      <EncabezadoApp title={nombreCompleto(t)} subtitle="Ficha del trabajador"
        onBack={() => ir('/central/registros')} />

      <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
        <Card>
          <div className="flex items-start justify-between mb-4">
            <div className="min-w-0">
              <p className="font-semibold text-base truncate" style={{ color: PZ.tinta }}>{nombreCompleto(t)}</p>
              <p className="text-[11px] mt-0.5" style={{ color: PZ.suave }}>{t.telefono ?? 'sin teléfono'}</p>
            </div>
            <BadgeGroup codes={[t.payment_period === 'mensual' ? 'M' : 'Q', t.es_encargado && 'E']} />
          </div>

          <div className="grid grid-cols-2 gap-2">
            <div className="rounded-xl p-3" style={{ background: '#F8F8F6' }}>
              <p className="eyebrow" style={{ color: PZ.suave }}>Saldo neto</p>
              <p className="cifra text-[15px] font-semibold" style={{ color: PZ.tinta }}>{euros(saldo?.neto ?? 0)}</p>
            </div>
            <div className="rounded-xl p-3" style={{ background: '#F8F8F6' }}>
              <p className="eyebrow" style={{ color: PZ.suave }}>Tarifa/hora</p>
              <p className="cifra text-[15px] font-semibold" style={{ color: PZ.tinta }}>{euros(t.tarifa_hora)}</p>
            </div>
          </div>

          {!editando ? (
            <Button className="mt-3" variant="outline" onClick={abrirEdicion}>Editar datos</Button>
          ) : (
            <div className="mt-4 space-y-2.5">
              <Input label="Nombre" value={borrador.nombre} onChange={(e) => setBorrador({ ...borrador, nombre: e.target.value })} />
              <Input label="Apellido" value={borrador.apellido ?? ''} onChange={(e) => setBorrador({ ...borrador, apellido: e.target.value })} />
              <Input label="Teléfono" value={borrador.telefono ?? ''} onChange={(e) => setBorrador({ ...borrador, telefono: e.target.value })} />
              <Input label="Cuenta bancaria" value={borrador.cuenta ?? ''} onChange={(e) => setBorrador({ ...borrador, cuenta: e.target.value })} />
              <Input label="Tarifa por hora (€)" type="number" inputMode="decimal"
                value={borrador.tarifa_hora} onChange={(e) => setBorrador({ ...borrador, tarifa_hora: e.target.value })} />
              <div>
                <span className="eyebrow block mb-1.5" style={{ color: PZ.suave }}>Tipo de ciclo</span>
                <div className="grid grid-cols-2 gap-2">
                  <Button variant="pill" active={borrador.payment_period === 'mensual'}
                    onClick={() => setBorrador({ ...borrador, payment_period: 'mensual' })}>Mensual</Button>
                  <Button variant="pill" active={borrador.payment_period === 'quincenal'}
                    onClick={() => setBorrador({ ...borrador, payment_period: 'quincenal' })}>Quincenal</Button>
                </div>
              </div>
              <p className="text-[11px]" style={{ color: PZ.suave }}>
                Cambiar la tarifa no altera las jornadas ya registradas: cada una guarda la tarifa con la que se cerró.
              </p>
              <div className="grid grid-cols-2 gap-2">
                <Button variant="outline" onClick={() => setEditando(false)}>Cancelar</Button>
                <Button variant="dark" onClick={async () => {
                  await actualizar.mutateAsync({
                    id: t.id, nombre: borrador.nombre, apellido: borrador.apellido,
                    telefono: borrador.telefono, cuenta: borrador.cuenta,
                    payment_period: borrador.payment_period, tarifa_hora: Number(borrador.tarifa_hora),
                  });
                  setEditando(false);
                }}>Guardar</Button>
              </div>
            </div>
          )}
        </Card>

        <SeccionColapsable title="Jornadas" defaultOpen>
          {(jornadas ?? []).length === 0 ? <Vacio>Sin jornadas.</Vacio> : jornadas.map((j) => (
            <div key={j.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span className="flex-1">{fechaCorta(j.fecha)}</span>
              <span className="w-12 text-right cifra">{j.horas} h</span>
              <span className="w-16 text-right cifra font-semibold">{euros(j.total)}</span>
              {j.pago_id && <span className="ml-2 text-[10px]" style={{ color: PZ.suave }}>pagada</span>}
            </div>
          ))}
        </SeccionColapsable>

        <SeccionColapsable title="Adelantos">
          {(adelantos ?? []).length === 0 ? <Vacio>Sin adelantos.</Vacio> : adelantos.map((a) => (
            <div key={a.id} className="flex items-center py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span className="flex-1 truncate">{fechaCorta(a.fecha)} · {a.concepto ?? '—'}</span>
              <span className="cifra font-semibold" style={{ color: PZ.alerta }}>{euros(a.monto)}</span>
            </div>
          ))}
        </SeccionColapsable>

        <SeccionColapsable title="Pagos liquidados">
          {(pagos ?? []).length === 0 ? <Vacio>Sin pagos registrados.</Vacio> : pagos.map((p) => (
            <div key={p.id} className="py-2" style={{ borderTop: `1px solid ${PZ.linea}` }}>
              <div className="flex justify-between text-[13px]" style={{ color: PZ.tinta }}>
                <span>{fechaCorta(p.periodo_inicio)} – {fechaCorta(p.periodo_fin)}</span>
                <span className="cifra font-semibold">{euros(p.neto)}</span>
              </div>
              <p className="text-[11px]" style={{ color: PZ.suave }}>
                Devengado {euros(p.total_devengado)} · Adelantos {euros(p.total_adelantos)}
              </p>
            </div>
          ))}
        </SeccionColapsable>

        <Button variant="danger" onClick={() => setConfirmarBaja(true)}>Dar de baja</Button>

        <ConfirmModal
          open={confirmarBaja} onClose={() => setConfirmarBaja(false)} peligro
          onConfirm={async () => { await baja.mutateAsync(t.id); ir('/central/registros'); }}
          title="Confirmar baja" textoConfirmar="SÍ, DAR DE BAJA"
          mensaje="El trabajador dejará de aparecer en el padrón y su PIN quedará revocado. El histórico de jornadas y pagos se conserva."
        />
      </div>
    </>
  );
}
