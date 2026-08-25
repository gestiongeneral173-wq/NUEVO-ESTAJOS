-- Dos huecos que salieron al repasar la base contra lo que hace el front.
-- Los dos son de la base: por RLS no se veían, porque RLS no era quien
-- estaba mandando.

-- --- 1. Las vistas se saltaban RLS enteras -------------------------------
--
-- `v_jornadas_detalle`, `v_saldo_trabajador` y `v_saldo_vehiculo` se
-- crearon sin `security_invoker`. En Postgres eso significa que la vista
-- consulta con los permisos de su dueño (postgres), no con los de quien
-- pregunta — o sea que las políticas de `jornadas`, `partes`, `trabajadores`
-- y `vehiculos` no se evaluaban. Cualquier usuario autenticado (un
-- encargado, sin ir más lejos) podía leer por la vista lo que la tabla le
-- negaba, incluidas filas de OTRA organización: importes devengados, netos,
-- tarifas hora y los org_id ajenos.
--
-- Comprobado sobre el stack local: con dos organizaciones, un encargado de
-- la primera veía 11 filas por `v_jornadas_detalle` y 10 por `jornadas`, y
-- se traía el saldo de 792,00 € de la organización rival.
--
-- `security_invoker = on` hace que la vista consulte con los permisos de
-- quien pregunta, que es lo que se esperaba desde el principio. Las
-- funciones SECURITY DEFINER que usan estas vistas (liquidar_trabajador,
-- liquidar_vehiculo, generar_lista) siguen funcionando: dentro de ellas
-- quien consulta es el dueño de la función.

alter view v_jornadas_detalle set (security_invoker = on);
alter view v_saldo_trabajador set (security_invoker = on);
alter view v_saldo_vehiculo   set (security_invoker = on);

-- --- 2. Se podía reescribir lo ya pagado ---------------------------------
--
-- `jornadas_admin` y `adelantos_admin` son políticas `for all` sin mirar
-- `pago_id`, así que un administrador podía cambiar las horas de una jornada
-- ya liquidada o borrar un adelanto ya descontado. El importe de `pagos` no
-- se recalcula: quedaba un pago de 80,00 € cuyo detalle sumaba otra cosa, y
-- ningún sitio donde ver que eso había pasado.
--
-- Lo pendiente se sigue tocando igual que hasta ahora. Para deshacer un pago
-- ya existen `anular_pago()` y `cancelar_lista()`, que devuelven las filas a
-- pendiente antes de dejar tocarlas — ése es el camino bueno.

create or replace function proteger_liquidado()
 returns trigger
 language plpgsql
as $function$
begin
  if tg_op = 'DELETE' then
    if old.pago_id is not null then
      raise exception 'No se puede borrar algo ya liquidado. Anula el pago primero.';
    end if;
    return old;
  end if;

  -- Un UPDATE que sólo mueve `pago_id` es justo lo que hacen liquidar_*,
  -- anular_pago y cancelar_lista: eso sí se deja pasar.
  if old.pago_id is not null and new.pago_id is not distinct from old.pago_id then
    raise exception 'No se puede modificar algo ya liquidado. Anula el pago primero.';
  end if;
  return new;
end $function$;

-- `create or replace` (no `create` a secas) para que volver a pasar esta
-- migracion no reviente con "trigger ... already exists": el resto del
-- fichero ya se podia repetir sin dano y esto lo iguala.
create or replace trigger trg_proteger_liquidado before update or delete on jornadas
  for each row execute function proteger_liquidado();
create or replace trigger trg_proteger_liquidado before update or delete on adelantos
  for each row execute function proteger_liquidado();
create or replace trigger trg_proteger_liquidado before update or delete on plazas_vehiculo
  for each row execute function proteger_liquidado();

notify pgrst, 'reload schema';
