import { useState } from 'react';
import { useJornadasDeTrabajador, useAdelantos, useLiquidarTrabajador } from '../datos/consultas';
import { Card, Button, Eyebrow, ConfirmModal, Vacio, PZ } from '../ui';
import { euros, fechaCorta, nombreCompleto } from '../lib/formato';

export default function PanelLiquidacion({ trabajador, saldo, onVolver, onPagado }) {
  const { data: jornadas } = useJornadasDeTrabajador(trabajador.id);
  const { data: adelantos } = useAdelantos(trabajador.id);
  const liquidar = useLiquidarTrabajador();
  const [confirmar, setConfirmar] = useState(false);
  const [error, setError] = useState('');

  const pendientes = (jornadas ?? []).filter((j) => !j.pago_id);
  const adelantosPend = (adelantos ?? []).filter((a) => !a.pago_id);
  const nada = (saldo?.neto ?? 0) <= 0 && pendientes.length === 0;

  const pagar = async () => {
    setError('');
    try {
      await liquidar.mutateAsync(trabajador.id);
      onPagado();
    } catch (e) {
      setError(e.message ?? 'No se pudo registrar el pago');
    }
  };

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
      <Card>
        <Eyebrow>Liquidación · Ciclo activo</Eyebrow>
        <p className="text-sm font-semibold mb-3" style={{ color: PZ.tinta }}>{nombreCompleto(trabajador)}</p>

        <div className="rounded-xl overflow-hidden" style={{ border: `1px solid ${PZ.linea}` }}>
          <div className="grid grid-cols-4 gap-2 p-2 eyebrow" style={{ background: '#F8F8F6', color: PZ.suave }}>
            <span>Fecha</span><span>Horas</span><span>Destajo</span><span className="text-right">Total</span>
          </div>
          {pendientes.length === 0
            ? <Vacio>Sin días pendientes en este ciclo.</Vacio>
            : pendientes.map((j) => (
              <div key={j.id} className="grid grid-cols-4 gap-2 p-2 text-xs cifra"
                style={{ color: PZ.tinta, borderTop: `1px solid ${PZ.linea}` }}>
                <span>{fechaCorta(j.fecha)}</span>
                <span>{j.horas}</span>
                <span>{euros(j.destajo)}</span>
                <span className="text-right font-semibold">{euros(j.total)}</span>
              </div>
            ))}
          <div className="p-2 text-xs space-y-1" style={{ background: '#F8F8F6', borderTop: `1px solid ${PZ.linea}` }}>
            <div className="flex justify-between"><span style={{ color: PZ.medio }}>Días trabajados:</span>
              <span className="cifra font-semibold">{euros(saldo?.devengado ?? 0)}</span></div>
            <div className="flex justify-between"><span style={{ color: PZ.medio }}>Adelantos del ciclo:</span>
              <span className="cifra font-semibold" style={{ color: PZ.alerta }}>−{euros(saldo?.adelantos ?? 0)}</span></div>
            <div className="flex justify-between pt-1" style={{ borderTop: `1px solid ${PZ.linea}` }}>
              <span className="font-semibold" style={{ color: PZ.tinta }}>Total a pagar:</span>
              <span className="cifra font-bold" style={{ color: PZ.tinta }}>{euros(saldo?.neto ?? 0)}</span></div>
          </div>
        </div>
      </Card>

      {adelantosPend.length > 0 && (
        <Card>
          <Eyebrow>Adelantos que se descuentan</Eyebrow>
          {adelantosPend.map((a) => (
            <div key={a.id} className="flex justify-between py-1 text-[13px]" style={{ color: PZ.medio }}>
              <span>{fechaCorta(a.fecha)} · {a.concepto ?? 'Sin concepto'}</span>
              <span className="cifra">{euros(a.monto)}</span>
            </div>
          ))}
        </Card>
      )}

      {error && <p className="text-[12px] text-center" style={{ color: PZ.alerta }}>{error}</p>}

      <Button variant="primary" disabled={nada || liquidar.isPending} onClick={() => setConfirmar(true)}>
        {nada ? 'YA PAGADO' : 'CONFIRMAR PAGO'}
      </Button>
      <Button variant="ghost" onClick={onVolver}>Volver</Button>

      <ConfirmModal
        open={confirmar} onClose={() => setConfirmar(false)} onConfirm={pagar}
        title="Confirmar pago"
        mensaje={`Se liquidarán ${euros(saldo?.neto ?? 0)} y las jornadas del ciclo quedarán cerradas. Esta acción no se puede deshacer.`}
        textoConfirmar="Confirmar pago"
      />
    </div>
  );
}
