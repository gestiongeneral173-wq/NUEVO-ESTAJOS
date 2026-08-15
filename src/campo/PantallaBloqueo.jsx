import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useSesion } from '../auth/SesionProvider';
import { Button, PZ } from '../ui';

// Teclado de PIN. El valor vive en el estado del componente durante
// unos segundos y se descarta: no se escribe en almacenamiento alguno.
export default function PantallaBloqueo() {
  const [pin, setPin] = useState('');
  const [error, setError] = useState('');
  const [enviando, setEnviando] = useState(false);
  const { entrarConPin } = useSesion();
  const ir = useNavigate();

  const pulsar = async (d) => {
    if (enviando) return;
    setError('');
    const nuevo = (pin + d).slice(0, 4);
    setPin(nuevo);
    if (nuevo.length === 4) {
      setEnviando(true);
      try {
        await entrarConPin(nuevo);
        ir('/campo/inicio', { replace: true });
      } catch (e) {
        setError(e.message);
        setPin('');
      } finally {
        setEnviando(false);
      }
    }
  };

  return (
    <div className="min-h-screen flex flex-col items-center justify-center px-8" style={{ background: PZ.fondo }}>
      <h1 className="font-semibold text-lg tracking-[0.3em] mb-1" style={{ color: PZ.tinta }}>ESTAJOS</h1>
      <p className="text-[13px] mb-8" style={{ color: PZ.suave }}>Introduce el PIN de la furgoneta</p>

      <div className="flex gap-3 mb-2">
        {[0, 1, 2, 3].map((i) => (
          <span key={i} className="w-3 h-3 rounded-full transition-all"
            style={{ background: i < pin.length ? PZ.tinta : PZ.linea }} />
        ))}
      </div>
      <p className="text-[11px] h-4 mb-6" style={{ color: PZ.alerta }}>{error}</p>

      <div className="grid grid-cols-3 gap-3 w-full max-w-[276px]">
        {[1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => (
          <button key={n} onClick={() => pulsar(String(n))} disabled={enviando}
            className="h-16 rounded-xl bg-white border text-xl font-medium active:scale-95 transition-transform"
            style={{ borderColor: PZ.linea, color: PZ.tinta }}>
            {n}
          </button>
        ))}
        <span />
        <button onClick={() => pulsar('0')} disabled={enviando}
          className="h-16 rounded-xl bg-white border text-xl font-medium active:scale-95"
          style={{ borderColor: PZ.linea, color: PZ.tinta }}>0</button>
        <button onClick={() => setPin((p) => p.slice(0, -1))}
          className="h-16 rounded-xl text-sm" style={{ color: PZ.suave }}>Borrar</button>
      </div>

      <button onClick={() => ir('/central/acceso')} className="mt-10 text-xs" style={{ color: PZ.suave }}>
        Acceso de administrador
      </button>
    </div>
  );
}
