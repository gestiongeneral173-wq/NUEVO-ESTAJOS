import { useState } from 'react';
import { HojaInferior, Input, Button, PZ } from '../ui';
import { euros } from '../lib/formato';

export default function ModalTemporal({ open, onClose, tarifa, onGuardar }) {
  const [nombre, setNombre] = useState('');
  const [horas, setHoras] = useState('8');
  const [destajo, setDestajo] = useState('0');

  const guardar = () => {
    if (!nombre.trim()) return;
    onGuardar({ nombre: nombre.trim(), horas: Number(horas) || 0, destajo: Number(destajo) || 0 });
    setNombre(''); setHoras('8'); setDestajo('0');
  };

  return (
    <HojaInferior open={open} onClose={onClose} title="Personal temporal">
      <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
        Se paga a la tarifa de temporales: {euros(tarifa)} por hora. No entra en el padrón.
      </p>
      <Input label="Nombre" placeholder="Ej. Jornalero de refuerzo" value={nombre} onChange={(e) => setNombre(e.target.value)} />
      <div className="grid grid-cols-2 gap-2 my-3">
        <Input label="Horas" type="number" inputMode="decimal" value={horas} onChange={(e) => setHoras(e.target.value)} />
        <Input label="Destajo (€)" type="number" inputMode="decimal" value={destajo} onChange={(e) => setDestajo(e.target.value)} />
      </div>
      <div className="grid grid-cols-2 gap-2">
        <Button variant="outline" onClick={onClose}>Cancelar</Button>
        <Button variant="dark" onClick={guardar}>Añadir</Button>
      </div>
    </HojaInferior>
  );
}
