import { useEffect, useState } from 'react';
import { HojaInferior, Input, Button, PZ } from '../ui';
import { nombreCompleto } from '../lib/formato';

const ROLES = [
  { id: 'chofer', label: 'Chofer' },
  { id: 'pasajero', label: 'Pasajero' },
  { id: 'ayudante', label: 'Ayudante' },
];

export default function ModalJornada({ jornada, onClose, onGuardar, onQuitar }) {
  const [rol, setRol] = useState('pasajero');
  const [horas, setHoras] = useState('8');
  const [destajo, setDestajo] = useState('0');

  useEffect(() => {
    if (!jornada) return;
    setRol(jornada.rol ?? 'pasajero');
    setHoras(String(jornada.horas ?? 8));
    setDestajo(String(jornada.destajo ?? 0));
  }, [jornada]);

  if (!jornada) return null;

  return (
    <HojaInferior open onClose={onClose} title={`Jornada de ${nombreCompleto(jornada.trabajador)}`}>
      <div className="flex gap-1.5 mb-4">
        {ROLES.map((r) => (
          <Button key={r.id} variant="pill" active={rol === r.id} onClick={() => setRol(r.id)}>{r.label}</Button>
        ))}
      </div>

      <div className="grid grid-cols-2 gap-2 mb-4">
        <Input label="Horas" type="number" inputMode="decimal" min="0" max="24"
          value={horas} onChange={(e) => setHoras(e.target.value)} />
        <Input label="Destajo (€)" type="number" inputMode="decimal" min="0"
          value={destajo} onChange={(e) => setDestajo(e.target.value)} />
      </div>

      {rol === 'chofer' && (
        <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
          Al chofer se le aplica la tarifa de chofer configurada por Central, no su tarifa habitual.
        </p>
      )}

      <div className="grid grid-cols-2 gap-2">
        {jornada.nuevo
          ? <Button variant="outline" onClick={onClose}>Cancelar</Button>
          : <Button variant="danger" onClick={() => onQuitar(jornada.trabajador.id)}>Quitar</Button>}
        <Button variant="dark"
          onClick={() => onGuardar({
            trabajador: jornada.trabajador, rol,
            horas: Number(horas) || 0, destajo: Number(destajo) || 0,
          })}>
          {jornada.nuevo ? 'Añadir' : 'Guardar'}
        </Button>
      </div>
    </HojaInferior>
  );
}
