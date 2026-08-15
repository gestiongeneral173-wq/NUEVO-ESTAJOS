import { Link } from 'react-router-dom';

export default function NoEncontrado() {
  return (
    <div className="min-h-screen flex flex-col items-center justify-center px-8 text-center">
      <p className="cifra text-3xl mb-2" style={{ color: '#2C3E50' }}>404</p>
      <p className="text-sm mb-6" style={{ color: '#5A6C7D' }}>Esta dirección no existe.</p>
      <Link to="/" className="text-sm font-semibold" style={{ color: '#4A7C7E' }}>Volver al inicio</Link>
    </div>
  );
}
