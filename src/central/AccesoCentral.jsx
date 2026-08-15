import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useSesion } from '../auth/SesionProvider';
import { Card, Input, Button, Eyebrow, PZ } from '../ui';

export default function AccesoCentral() {
  const [correo, setCorreo] = useState('');
  const [contrasena, setContrasena] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const { entrarComoAdmin } = useSesion();
  const ir = useNavigate();

  const entrar = async (e) => {
    e.preventDefault();
    setError(''); setEnviando(true);
    try {
      await entrarComoAdmin(correo, contrasena);
      setContrasena('');            // se descarta en cuanto deja de hacer falta
      ir('/central/escanear', { replace: true });
    } catch (err) {
      setError(err.message);
      setContrasena('');
    } finally {
      setEnviando(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center px-5" style={{ background: PZ.fondo }}>
      <Card className="w-full max-w-sm">
        <Eyebrow>Acceso de administrador</Eyebrow>
        <form onSubmit={entrar} className="space-y-3">
          <Input label="Correo" type="email" autoComplete="username" required
            value={correo} onChange={(e) => setCorreo(e.target.value)} />
          <Input label="Contraseña" type="password" autoComplete="current-password" required
            value={contrasena} onChange={(e) => setContrasena(e.target.value)} />
          {error && <p className="text-[12px]" style={{ color: PZ.alerta }}>{error}</p>}
          <Button variant="dark" type="submit" disabled={enviando}>{enviando ? 'Entrando…' : 'Entrar'}</Button>
        </form>
        <button onClick={() => ir('/campo')} className="w-full text-xs pt-4" style={{ color: PZ.suave }}>
          Volver al acceso de furgoneta
        </button>
      </Card>
    </div>
  );
}
