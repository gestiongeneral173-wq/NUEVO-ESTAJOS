import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { useSesion } from '../auth/SesionProvider';
import { PZ } from '../ui';

const TABS = [
  { ruta: 'escanear', label: 'Escanear' },
  { ruta: 'reporte', label: 'Reporte' },
  { ruta: 'resumen', label: 'Resumen' },
  { ruta: 'registros', label: 'Registros' },
  { ruta: 'vehiculos', label: 'Vehículos' },
  { ruta: 'config', label: 'Ajustes' },
];

export default function LayoutCentral() {
  const { salir } = useSesion();
  const ir = useNavigate();

  return (
    <div className="min-h-screen" style={{ background: PZ.fondo }}>
      <header className="px-4 pb-3 flex items-center justify-between sticky top-0 z-30 bg-white"
        style={{ paddingTop: 'calc(0.9rem + env(safe-area-inset-top, 0px))' }}>
        <div>
          <h1 className="font-semibold text-[15px] tracking-[0.22em] leading-none" style={{ color: PZ.tinta }}>ESTAJOS</h1>
          <p className="text-[11px] mt-1.5" style={{ color: PZ.suave }}>Central</p>
        </div>
        <button onClick={async () => { await salir(); ir('/campo'); }}
          className="px-3 min-h-[36px] rounded-lg text-[13px]" style={{ color: PZ.suave }}>Salir</button>
      </header>

      <nav className="bg-white border-b sticky z-20 overflow-x-auto" style={{ borderColor: PZ.linea, top: 0 }}>
        <div className="flex gap-1 px-3 py-2 min-w-max">
          {TABS.map((t) => (
            <NavLink key={t.ruta} to={`/central/${t.ruta}`}
              className="px-3 py-1.5 rounded-lg text-xs font-semibold whitespace-nowrap"
              style={({ isActive }) => (isActive
                ? { background: PZ.tinta, color: '#fff' }
                : { color: PZ.suave })}>
              {t.label}
            </NavLink>
          ))}
        </div>
      </nav>

      <Outlet />
    </div>
  );
}
