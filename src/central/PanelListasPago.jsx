import { useMemo, useState } from 'react';
import { useTrabajadores, useVehiculos, useSaldos, useSaldosVehiculo,
         useListas, useGenerarLista } from '../datos/consultas';
import { Card, Input, Button, Eyebrow, Vacio, PZ } from '../ui';
import { descargarCSV } from '../lib/csv';
import { euros, nombreCompleto, fechaCorta } from '../lib/formato';
import { etiquetaPeriodo } from '../lib/ciclos';

export default function PanelListasPago({ tipo }) {
  const esEmpleado = tipo === 'empleado';
  const [ciclo, setCiclo] = useState('quincenal');
  const [modo, setModo] = useState('idle');
  const [sel, setSel] = useState(new Set());
  const [encargado, setEncargado] = useState('');
  const [q, setQ] = useState('');
  const [error, setError] = useState('');

  const { data: trabajadores } = useTrabajadores();
  const { data: vehiculos } = useVehiculos();
  const { data: saldos } = useSaldos();
  const { data: saldosVeh } = useSaldosVehiculo();
  const { data: listas } = useListas(tipo, esEmpleado ? ciclo : 'quincenal');
  const generar = useGenerarLista();

  const candidatos = useMemo(() => {
    const base = esEmpleado
      ? (trabajadores ?? []).filter((t) => t.payment_period === ciclo)
        .map((t) => ({ id: t.id, nombre: nombreCompleto(t), neto: saldos?.[t.id]?.neto ?? 0 }))
      : (vehiculos ?? []).map((v) => ({ id: v.id, nombre: v.nombre, neto: saldosVeh?.[v.id]?.neto ?? 0 }));
    return base.filter((x) => x.neto > 0);
  }, [esEmpleado, ciclo, trabajadores, vehiculos, saldos, saldosVeh]);

  const filtrados = candidatos.filter((c) => !q.trim() || c.nombre.toLowerCase().includes(q.trim().toLowerCase()));
  const elegidos = candidatos.filter((c) => sel.has(c.id));
  const subtotal = elegidos.reduce((s, c) => s + c.neto, 0);

  const alternar = (id) => setSel((p) => { const n = new Set(p); n.has(id) ? n.delete(id) : n.add(id); return n; });

  const exportar = () => descargarCSV(
    `Ciclo_${esEmpleado ? 'Empleados' : 'Furgonetas'}.csv`,
    ['Nombre', 'A pagar (EUR)'],
    candidatos.map((c) => [c.nombre, c.neto.toFixed(2)]),
  );

  const confirmar = async () => {
    setError('');
    if (!encargado.trim() || sel.size === 0) return;
    try {
      await generar.mutateAsync({
        tipo, ciclo: esEmpleado ? ciclo : 'quincenal',
        encargado: encargado.trim(), ids: [...sel],
      });
      setSel(new Set()); setEncargado(''); setModo('idle');
    } catch (e) {
      setError(e.message ?? 'No se pudo generar la lista');
    }
  };

  return (
    <>
      <Card>
        <Eyebrow>Ciclo de pago</Eyebrow>
        {esEmpleado ? (
          <div className="flex gap-2 mb-3">
            <Button variant="pill" active={ciclo === 'quincenal'} onClick={() => { setCiclo('quincenal'); setModo('idle'); }}>Quincenal</Button>
            <Button variant="pill" active={ciclo === 'mensual'} onClick={() => { setCiclo('mensual'); setModo('idle'); }}>Mensual</Button>
          </div>
        ) : (
          <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
            Las furgonetas solo tienen ciclo quincenal — no hay selector.
          </p>
        )}
        <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
          Período activo: {etiquetaPeriodo(new Date().toISOString().slice(0, 10), esEmpleado ? ciclo : 'quincenal')}
        </p>
        <div className="grid grid-cols-2 gap-2">
          <Button variant="outline" disabled={candidatos.length === 0} onClick={exportar}>Exportar a Excel</Button>
          <Button variant="dark" disabled={candidatos.length === 0} onClick={() => window.print()}>Exportar planilla</Button>
        </div>
        {candidatos.length === 0 && (
          <p className="mt-2 text-[11px] text-center" style={{ color: PZ.suave }}>sin datos para exportar</p>
        )}
      </Card>

      <Card style={{ borderLeft: `3px solid ${PZ.oro}` }}>
        <Eyebrow>{esEmpleado ? `Lista de pago ${ciclo}` : 'Lista de pago de furgonetas'}</Eyebrow>

        {modo === 'idle' && (
          <>
            <Button variant="primary" disabled={candidatos.length === 0}
              onClick={() => { setSel(new Set()); setEncargado(''); setModo('seleccion'); }}>
              Generar lista
            </Button>
            <p className="mt-2 text-[11px] text-center" style={{ color: PZ.suave }}>
              {candidatos.length} con pago pendiente
            </p>
          </>
        )}

        {modo === 'seleccion' && (
          <>
            <Input placeholder="Buscar…" value={q} onChange={(e) => setQ(e.target.value)} />
            <div className="mt-2 space-y-1 max-h-60 overflow-y-auto">
              {filtrados.map((c) => (
                <label key={c.id} className="flex items-center gap-2 px-2 py-2 rounded-lg cursor-pointer"
                  style={{ background: sel.has(c.id) ? '#F0F4F1' : 'transparent' }}>
                  <input type="checkbox" checked={sel.has(c.id)} onChange={() => alternar(c.id)} />
                  <span className="flex-1 text-sm truncate" style={{ color: PZ.tinta }}>{c.nombre}</span>
                  <span className="cifra text-[13px] font-semibold">{euros(c.neto)}</span>
                </label>
              ))}
              {filtrados.length === 0 && <Vacio>Sin coincidencias.</Vacio>}
            </div>

            <div className="flex justify-between py-2 mt-2 font-bold text-sm"
              style={{ borderTop: `1px solid ${PZ.linea}`, color: PZ.tinta }}>
              <span>SUBTOTAL:</span><span className="cifra">{euros(subtotal)}</span>
            </div>

            <Input label="Encargado de repartir" placeholder="Nombre de quien entrega el dinero"
              value={encargado} onChange={(e) => setEncargado(e.target.value)} />

            {error && <p className="text-[12px] mt-2" style={{ color: PZ.alerta }}>{error}</p>}

            <div className="grid grid-cols-2 gap-2 mt-3">
              <Button variant="outline" onClick={() => setModo('idle')}>Cancelar</Button>
              <Button variant="primary" disabled={sel.size === 0 || !encargado.trim() || generar.isPending}
                onClick={confirmar}>Generar y pagar</Button>
            </div>
          </>
        )}
      </Card>

      <Card>
        <Eyebrow>Listas generadas</Eyebrow>
        {(listas ?? []).length === 0
          ? <Vacio>Sin listas generadas en este ciclo.</Vacio>
          : listas.map((l) => (
            <div key={l.id} className="py-2" style={{ borderBottom: `1px solid ${PZ.linea}` }}>
              <div className="flex items-center justify-between">
                <div className="min-w-0">
                  <p className="text-sm font-semibold truncate" style={{ color: PZ.tinta }}>{l.encargado}</p>
                  <p className="text-[11px]" style={{ color: PZ.suave }}>
                    {fechaCorta(l.periodo_inicio)} – {fechaCorta(l.periodo_fin)} · {l.items?.length ?? 0} pagos
                  </p>
                </div>
                <span className="cifra text-sm font-semibold" style={{ color: PZ.tinta }}>{euros(l.total)}</span>
              </div>
            </div>
          ))}
      </Card>
    </>
  );
}
