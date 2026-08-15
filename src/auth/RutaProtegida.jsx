import { Navigate, useLocation } from 'react-router-dom';
import { useSesion } from './SesionProvider';
import Cargando from '../ui/Cargando';

// Guarda de cliente. Es comodidad de navegacion, no seguridad: quien
// decide de verdad es RLS en la base. Si alguien fuerza la ruta, las
// consultas devuelven vacio.
export default function RutaProtegida({ rol, children }) {
  const { sesion, perfil, cargando } = useSesion();
  const donde = useLocation();

  if (cargando && sesion) return <Cargando />;

  if (!sesion || !perfil) {
    return <Navigate to={rol === 'admin' ? '/central/acceso' : '/campo'} replace state={{ desde: donde }} />;
  }

  if (rol && perfil.rol !== rol) {
    return <Navigate to={perfil.rol === 'admin' ? '/central/escanear' : '/campo/inicio'} replace />;
  }

  return children;
}
