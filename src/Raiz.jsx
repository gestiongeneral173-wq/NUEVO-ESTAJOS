import { Navigate } from 'react-router-dom';
import { useSesion } from './auth/SesionProvider';
import Cargando from './ui/Cargando';

// Decide el destino segun la sesion guardada. Es el start_url del
// manifiesto: al abrir la aplicacion instalada se entra por aqui.
export default function Raiz() {
  const { sesion, perfil, cargando } = useSesion();
  if (cargando && sesion) return <Cargando />;
  if (perfil?.rol === 'admin') return <Navigate to="/central/escanear" replace />;
  if (perfil?.rol === 'encargado') return <Navigate to="/campo/inicio" replace />;
  return <Navigate to="/campo" replace />;
}
