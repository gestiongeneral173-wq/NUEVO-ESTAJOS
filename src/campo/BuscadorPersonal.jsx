import { useMemo, useState } from 'react';
import { HojaInferior, Input, AvatarPersona, BadgeGroup, Vacio, PZ } from '../ui';
import { nombreCompleto } from '../lib/formato';

export default function BuscadorPersonal({ open, onClose, trabajadores, onElegir }) {
  const [q, setQ] = useState('');

  const filtrados = useMemo(() => {
    const t = q.trim().toLowerCase();
    if (!t) return trabajadores;
    return trabajadores.filter((x) =>
      nombreCompleto(x).toLowerCase().includes(t) || (x.telefono ?? '').includes(t));
  }, [q, trabajadores]);

  return (
    <HojaInferior open={open} onClose={onClose} title="Agregar personal">
      <Input placeholder="Buscar persona por nombre" value={q} onChange={(e) => setQ(e.target.value)} />
      <div className="mt-3 space-y-1 max-h-72 overflow-y-auto">
        {filtrados.map((t) => (
          <button key={t.id} onClick={() => { setQ(''); onElegir(t); }}
            className="w-full flex items-center gap-2 px-2 py-2 rounded-lg text-left">
            <AvatarPersona />
            <span className="flex-1 min-w-0 truncate text-sm" style={{ color: PZ.tinta }}>{nombreCompleto(t)}</span>
            <BadgeGroup codes={[t.payment_period === 'mensual' ? 'M' : 'Q', t.es_encargado && 'E']} size={14} />
          </button>
        ))}
        {filtrados.length === 0 && (
          <Vacio>{trabajadores.length === 0 ? 'Ya están todos' : 'Nadie coincide con la búsqueda.'}</Vacio>
        )}
      </div>
    </HojaInferior>
  );
}
