import { useState } from 'react';
import { useAdelantos, useCrearAdelanto } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, Vacio, PZ } from '../ui';
import { euros, fechaCorta, hoy, nombreCompleto } from '../lib/formato';

export default function PanelAdelanto({ trabajador, onVolver }) {
  const { data: adelantos } = useAdelantos(trabajador.id);
  const crear = useCrearAdelanto();
  const [monto, setMonto] = useState('');
  const [concepto, setConcepto] = useState('');
  const [fecha, setFecha] = useState(hoy());
  const [error, setError] = useState('');

  const delCiclo = (adelantos ?? []).filter((a) => !a.pago_id);
  const total = delCiclo.reduce((s, a) => s + Number(a.monto), 0);

  const registrar = async () => {
    setError('');
    const n = Number(monto);
    if (!n || n <= 0) { setError('Debe ser mayor a 0.'); return; }
    try {
      await crear.mutateAsync({
        trabajador_id: trabajador.id, monto: n, fecha,
        concepto: concepto.trim() || null,
      });
      setMonto(''); setConcepto('');
    } catch (e) {
      setError(e.message ?? 'No se pudo registrar');
    }
  };

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
      <Card>
        <Eyebrow>Dar adelanto</Eyebrow>
        <p className="text-sm font-semibold mb-3" style={{ color: PZ.tinta }}>{nombreCompleto(trabajador)}</p>
        <Input label="Monto del adelanto (€)" type="number" inputMode="decimal" min="0"
          value={monto} onChange={(e) => setMonto(e.target.value)} />
        <div className="grid grid-cols-2 gap-2 my-3">
          <Input label="Fecha" type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} />
          <Input label="Concepto (opcional)" value={concepto} onChange={(e) => setConcepto(e.target.value)} />
        </div>
        {error && <p className="text-[12px] mb-2" style={{ color: PZ.alerta }}>{error}</p>}
        <Button variant="dark" disabled={crear.isPending} onClick={registrar}>Registrar</Button>
      </Card>

      <Card>
        <Eyebrow>Adelantos del ciclo</Eyebrow>
        {delCiclo.length === 0
          ? <Vacio>Sin adelantos en este ciclo.</Vacio>
          : delCiclo.map((a) => (
            <div key={a.id} className="flex justify-between py-1.5 text-[13px]" style={{ color: PZ.tinta }}>
              <span className="truncate">{fechaCorta(a.fecha)} · {a.concepto ?? '—'}</span>
              <span className="cifra font-semibold">{euros(a.monto)}</span>
            </div>
          ))}
        {delCiclo.length > 0 && (
          <div className="flex justify-between pt-2 mt-1 font-bold text-sm" style={{ borderTop: `1px solid ${PZ.linea}`, color: PZ.tinta }}>
            <span>Total</span><span className="cifra">{euros(total)}</span>
          </div>
        )}
      </Card>

      <Button variant="ghost" onClick={onVolver}>Volver</Button>
    </div>
  );
}
