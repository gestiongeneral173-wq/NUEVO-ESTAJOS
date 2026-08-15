import { useState } from 'react';
import { useAjustes, useGuardarAjustes } from '../datos/consultas';
import { useSesion } from '../auth/SesionProvider';
import { supabase } from '../lib/supabase';
import { Card, Input, Button, Eyebrow, PZ } from '../ui';
import { euros } from '../lib/formato';

export default function PantallaConfiguracion() {
  const { data: ajustes } = useAjustes();
  const { perfil, sesion } = useSesion();
  const guardar = useGuardarAjustes();

  const [tarifaTemporal, setTarifaTemporal] = useState('');
  const [tarifaChofer, setTarifaChofer] = useState('');
  const [nueva, setNueva] = useState('');
  const [repetir, setRepetir] = useState('');
  const [aviso, setAviso] = useState('');
  const [error, setError] = useState('');

  // El cambio de contrasena lo hace GoTrue: la aplicacion nunca ve ni
  // guarda la contrasena anterior, y la nueva se descarta del estado
  // en cuanto se confirma.
  const cambiarContrasena = async () => {
    setError(''); setAviso('');
    if (nueva.length < 10) { setError('Usa al menos 10 caracteres.'); return; }
    if (nueva !== repetir) { setError('Las contraseñas no coinciden.'); return; }
    const { error: e } = await supabase.auth.updateUser({ password: nueva });
    if (e) { setError(e.message); return; }
    setNueva(''); setRepetir('');
    setAviso('Contraseña actualizada');
  };

  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-3">
      <Card>
        <Eyebrow>Tarifas</Eyebrow>
        <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>
          Temporales: {euros(ajustes?.tarifa_temporal ?? 0)} · Chofer: {euros(ajustes?.tarifa_chofer ?? 0)}
        </p>
        <div className="space-y-2.5">
          <Input label="Tarifa de temporales (€/h)" type="number" inputMode="decimal"
            value={tarifaTemporal} onChange={(e) => setTarifaTemporal(e.target.value)} />
          <Input label="Tarifa de chofer (€/h)" type="number" inputMode="decimal"
            value={tarifaChofer} onChange={(e) => setTarifaChofer(e.target.value)} />
          <Button variant="dark" disabled={!Number(tarifaTemporal) && !Number(tarifaChofer)}
            onClick={async () => {
              const campos = { orgId: perfil.org_id };
              if (Number(tarifaTemporal)) campos.tarifa_temporal = Number(tarifaTemporal);
              if (Number(tarifaChofer)) campos.tarifa_chofer = Number(tarifaChofer);
              await guardar.mutateAsync(campos);
              setTarifaTemporal(''); setTarifaChofer('');
            }}>Guardar tarifas</Button>
        </div>
      </Card>

      <Card>
        <Eyebrow>Cambiar contraseña</Eyebrow>
        <p className="text-[11px] mb-3" style={{ color: PZ.suave }}>Sesión de {sesion?.user?.email}</p>
        <div className="space-y-2.5">
          <Input label="Nueva contraseña" type="password" autoComplete="new-password"
            value={nueva} onChange={(e) => setNueva(e.target.value)} />
          <Input label="Confirmar contraseña" type="password" autoComplete="new-password"
            value={repetir} onChange={(e) => setRepetir(e.target.value)} />
          {error && <p className="text-[12px]" style={{ color: PZ.alerta }}>{error}</p>}
          {aviso && <p className="text-[12px]" style={{ color: PZ.acento }}>{aviso}</p>}
          <Button variant="dark" onClick={cambiarContrasena}>Guardar contraseña</Button>
        </div>
      </Card>
    </div>
  );
}
