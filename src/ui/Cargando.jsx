export default function Cargando({ texto = 'Cargando' }) {
  return (
    <div className="flex items-center justify-center py-16">
      <p className="text-xs" style={{ color: '#8B98A5' }}>{texto}…</p>
    </div>
  );
}
