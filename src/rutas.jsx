// =====================================================================
// Mapa de rutas. Es la traduccion literal del documento
// "Estajos · Mapa de paginas y direcciones".
// =====================================================================
import { createBrowserRouter, Navigate } from 'react-router-dom';
import RutaProtegida from './auth/RutaProtegida';
import Raiz from './Raiz';

import PantallaBloqueo from './campo/PantallaBloqueo';
import InicioCampo from './campo/InicioCampo';
import FlujoRegistro from './campo/FlujoRegistro';

import AccesoCentral from './central/AccesoCentral';
import LayoutCentral from './central/LayoutCentral';
import PantallaEscanear from './central/PantallaEscanear';
import ReporteDiario from './central/ReporteDiario';
import PantallaResumen from './central/PantallaResumen';
import PantallaRegistros from './central/PantallaRegistros';
import FichaTrabajador from './central/FichaTrabajador';
import PantallaVehiculos from './central/PantallaVehiculos';
import FichaVehiculo from './central/FichaVehiculo';
import PantallaConfiguracion from './central/PantallaConfiguracion';
import NoEncontrado from './NoEncontrado';

const campo = (el) => <RutaProtegida rol="encargado">{el}</RutaProtegida>;
const central = (el) => <RutaProtegida rol="admin">{el}</RutaProtegida>;

export const rutas = createBrowserRouter([
  { path: '/', element: <Raiz /> },

  // --- App de Campo ---------------------------------------------------
  { path: '/campo', element: <PantallaBloqueo /> },
  { path: '/campo/inicio', element: campo(<InicioCampo />) },
  { path: '/campo/parte/:fecha', element: campo(<InicioCampo />) },
  { path: '/campo/registro', element: <Navigate to="/campo/registro/furgoneta" replace /> },
  { path: '/campo/registro/:paso', element: campo(<FlujoRegistro />) },

  // --- App Central ----------------------------------------------------
  { path: '/central/acceso', element: <AccesoCentral /> },
  {
    path: '/central',
    element: central(<LayoutCentral />),
    children: [
      { index: true, element: <Navigate to="escanear" replace /> },
      { path: 'escanear', element: <PantallaEscanear /> },
      { path: 'escanear/:trabajadorId', element: <PantallaEscanear /> },
      { path: 'escanear/:trabajadorId/:accion', element: <PantallaEscanear /> },
      { path: 'reporte', element: <ReporteDiario /> },
      { path: 'resumen', element: <PantallaResumen /> },
      { path: 'registros', element: <PantallaRegistros /> },
      { path: 'registros/:trabajadorId', element: <FichaTrabajador /> },
      { path: 'vehiculos', element: <PantallaVehiculos /> },
      { path: 'vehiculos/:vehiculoId', element: <FichaVehiculo /> },
      { path: 'config', element: <PantallaConfiguracion /> },
    ],
  },

  { path: '*', element: <NoEncontrado /> },
]);
