import { useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useVehiculo, useSaldosVehiculo, useAdelantos, usePagos,
         useActualizarVehiculo, useDarBajaVehiculo, useCrearAdelanto, useLiquidarVehiculo } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, SeccionColapsable, ConfirmModal, Vacio, EncabezadoApp, PZ } from '../ui';
import Cargando from '../ui/Cargando';
import { euros, fechaCorta, hoy } from '../lib/formato';

export default function FichaVehiculo() {
  const { vehiculoId } = useParams();
  const ir = useNavigate();
  const { data: v, isLoading } = useVehiculo(vehiculoId);
  const { data: saldos } = useSaldosVehiculo();
  const { data: adelantos } = useAdelantos(null, vehiculoId);
  const { data: pagos } = usePagos(null, vehiculoId);
  const actualizar = useActualizarVehiculo();
  const baja = useDarBajaVehiculo();
  const crearAdelanto = useCrearAdelanto();
  const liquidar = useLiquidarVehiculo();

  const [editando, setEditando] = useState(false);
  const [borrador, setBorrador] = useState(null);
  const [monto, setMonto] = useState('');
  const [concepto, setConcepto] = useState('');
  const [confirmarPago, setConfirmarPago] = useState(false);
  const [confirmarBaja, setConfirmarBaja] = useState(false);

  if (isLoading) return <Cargando />;
  if (!v) return <Card className="m-4"><Vacio>Vehículo no encontrado.</Vacio></Card>;

  const saldo = saldos?.[v.id];

  return (
    <>
      <EncabezadoApp title={v.nombre} subtitle="Ficha de la furgoneta" onBack={() => ir('/central/vehiculos')} />

      <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
        <Card>
          <div className="grid grid-cols-2 gap-2 mb-3">
            <div className="rounded-xl p-3" style={{ background: '#F8F8F6' }}>
              <p className="eyebrow" style={{ color: PZ.suave }}>Tarifa/Plaza</p>
              <p className="cifra text-[15px] font-semibold">{euros(v.tarifa_plaza)}</p>
            </div>
            <div className="rounded-xl p-3" style={{ background: '#F8F8F6' }}>
              <p className="eyebrow" style={{ color: PZ.suave }}>Tipo de Ciclo</p>
              <p className="text-[15px] font-semibold" style={{ color: PZ.tinta }}>Quincenal</p>
            </div>
          </div>

          {!editando ? (
            <Button variant="outline" onClick={() => { setBorrador({ ...v }); setEditando(true); }}>Editar datos</Button>
          ) : (
            <div className="space-y-2.5">
              <Input label="Nombre" value={borrador.nombre} onChange={(e) => setBorrador({ ...borrador, nombre: e.target.value })} />
              <Input label="Matrícula" value={borrador.matricula ?? ''} onChange={(e) => setBorrador({ ...borrador, matricula: e.target.value })} />
              <Input label="Plazas totales" type="number" value={borrador.plazas_totales}
                onChange={(e) => setBorrador({ ...borrador, plazas_totales: e.target.value })} />
              <Input label="Tarifa por plaza (€)" type="number" inputMode="decimal" value={borrador.tarifa_plaza}
                onChange={(e) => setBorrador({ ...borrador, tarifa_plaza: e.target.value })} />
              <div className="grid grid-cols-2 gap-2">
                <Button variant="outline" onClick={() => setEditando(false)}>Cancelar</Button>
                <Button variant="dark" onClick={async () => {
                  await actualizar.mutateAsync({
                    id: v.id, nombre: borrador.nombre, matricula: borrador.matricula,
                    plazas_totales: Number(borrador.plazas_totales), tarifa_plaza: Number(borrador.tarifa_plaza),
                  });
                  setEditando(false);
                }}>Guardar</Button>
              </div>
            </div>
          )}
        </Card>

        <Card>
          <Eyebrow>Liquidación del ciclo</Eyebrow>
          <div className="space-y-1 text-[13px]" style={{ color: PZ.tinta }}>
            <div className="flex justify-between"><span>Devengado</span><span className="cifra">{euros(saldo?.devengado ?? 0)}</span></div>
            <div className="flex justify-between"><span>Adelantos</span>
              <span className="cifra" style={{ color: PZ.alerta }}>−{euros(saldo?.adelantos ?? 0)}</span></div>
            <div className="flex justify-between pt-2 font-bold" style={{ borderTop: `1px solid ${PZ.linea}` }}>
              <span>Neto a pagar</span><span className="cifra">{euros(saldo?.neto ?? 0)}</span></div>
          </div>
          <Button className="mt-3" variant="primary" disabled={(saldo?.neto ?? 0) <= 0}
            onClick={() => setConfirmarPago(true)}>Pagar</Button>
        </Card>

        <Card>
          <Eyebrow>Añadir adelanto</Eyebrow>
          <Input label="Monto (€)" type="number" inputMode="decimal" value={monto} onChange={(e) => setMonto(e.target.value)} />
          <div className="mt-2">
            <Input label="Concepto (opcional)" placeholder="Ej: reparación" value={concepto} onChange={(e) => setConcepto(e.target.value)} />
          </div>
          <Button className="mt-3" variant="dark" disabled={!Number(monto)}
            onClick={async () => {
              await crearAdelanto.mutateAsync({
                vehiculo_id: v.id, monto: Number(monto), fecha: hoy(), concepto: concepto.trim() || null,
              });
              setMonto(''); setConcepto('');
            }}>Registrar adelanto</Button>
        </Card>

        <SeccionColapsable title="Adelantos">
          {(adelantos ?? []).length === 0 ? <Vacio>Sin adelantos.</Vacio> : adelantos.map((a) => (
            <div key={a.id} className="flex justify-between py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span className="truncate">{fechaCorta(a.fecha)} · {a.concepto ?? '—'}</span>
              <span className="cifra font-semibold" style={{ color: PZ.alerta }}>{euros(a.monto)}</span>
            </div>
          ))}
        </SeccionColapsable>

        <SeccionColapsable title="Pagos liquidados">
          {(pagos ?? []).length === 0 ? <Vacio>Sin pagos liquidados todavía.</Vacio> : pagos.map((p) => (
            <div key={p.id} className="flex justify-between py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span>{fechaCorta(p.periodo_inicio)} – {fechaCorta(p.periodo_fin)}</span>
              <span className="cifra font-semibold">{euros(p.neto)}</span>
            </div>
          ))}
        </SeccionColapsable>

        <Button variant="danger" onClick={() => setConfirmarBaja(true)}>Dar de baja</Button>

        <ConfirmModal open={confirmarPago} onClose={() => setConfirmarPago(false)}
          onConfirm={() => liquidar.mutateAsync(v.id)}
          title="Confirmar pago" textoConfirmar="Confirmar pago"
          mensaje={`Se liquidarán ${euros(saldo?.neto ?? 0)} de esta furgoneta.`} />

        <ConfirmModal open={confirmarBaja} onClose={() => setConfirmarBaja(false)} peligro
          onConfirm={async () => { await baja.mutateAsync(v.id); ir('/central/vehiculos'); }}
          title="Confirmar baja" textoConfirmar="SÍ, DAR DE BAJA"
          mensaje="La furgoneta dejará de estar disponible para nuevos partes. El histórico se conserva." />
      </div>
    </>
  );
}
