import { useState } from "react";
import { Check, KeyRound } from "lucide-react";
import { Button, Card, Input, SectionTitle } from "../../components/ui/primitives.jsx";
import { colors, hexToRgba } from "../../theme.js";

// La contraseña la guarda Supabase Auth, no la base de negocio: aquí no
// hay nada que hashear ni que comparar.
export function ConfigTab({ actions }) {
  const [pass, setPass] = useState("");
  const [pass2, setPass2] = useState("");
  const [error, setError] = useState(null);
  const [ok, setOk] = useState(false);
  const [guardando, setGuardando] = useState(false);

  const guardar = async (e) => {
    e.preventDefault();
    setError(null);
    if (pass.length < 6) return setError("La contraseña debe tener al menos 6 caracteres.");
    if (pass !== pass2) return setError("Las contraseñas no coinciden.");

    setGuardando(true);
    try {
      await actions.cambiarPassword(pass);
      setPass("");
      setPass2("");
      setOk(true);
      setTimeout(() => setOk(false), 2500);
    } catch (err) {
      setError(err.message);
    } finally {
      setGuardando(false);
    }
  };
  return (
    <div className="px-4 pt-4 pb-6 max-w-md mx-auto space-y-4">
      <Card>
        <div className="flex items-center gap-3 mb-4">
          <div
            className="w-10 h-10 rounded-full flex items-center justify-center"
            style={{
              background: hexToRgba(colors.navyDark, 0.06),
            }}
          >
            <KeyRound
              className="w-4 h-4"
              style={{
                color: colors.navyDark,
              }}
            />
          </div>
          <SectionTitle color="green" className="mb-0">
            Cambiar contraseña
          </SectionTitle>
        </div>
        {error && (
          <div className="p-3 mb-3 border border-red-200 bg-red-50 rounded-xl">
            <p
              className="text-xs font-medium text-center"
              style={{
                color: colors.danger,
              }}
            >
              {error}
            </p>
          </div>
        )}
        {ok && (
          <div className="flex items-center justify-center gap-2 p-3 mb-3 border border-green-200 bg-green-50 rounded-xl">
            <Check
              className="w-4 h-4"
              style={{
                color: colors.primary,
              }}
            />
            <p
              className="text-xs font-semibold"
              style={{
                color: colors.primary,
              }}
            >
              Contraseña actualizada
            </p>
          </div>
        )}
        <form onSubmit={guardar} className="space-y-3">
          <Input
            label="Nueva contraseña"
            type="password"
            value={pass}
            onChange={(h) => setPass(h.target.value)}
          />
          <Input
            label="Confirmar contraseña"
            type="password"
            value={pass2}
            onChange={(h) => setPass2(h.target.value)}
          />
          <Button variant="dark" type="submit">
            Guardar contraseña
          </Button>
        </form>
      </Card>
    </div>
  );
}
