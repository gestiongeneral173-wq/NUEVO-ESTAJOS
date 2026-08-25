-- Dos ajustes de calendario, pedidos tras el despliegue.
--
--   1. El mensual pasa a ser el MES NATURAL COMPLETO. Se acumula del 1 al
--      ultimo dia del mes y se paga el 1 del mes siguiente.
--   2. La cadena quincenal se realinea: el bloque abierto ahora mismo empieza
--      el 17 de agosto de 2026.
--
-- La 1 son dos funciones; la 2 es un dato. Nada mas cambia: `ciclo_vigente`,
-- `confirmar_ciclo`, `periodos_activos`, `liquidar_*` y `crear_organizacion`
-- se apoyan en `periodo_inicio`/`periodo_fin` y siguen a lo suyo.

-- ============================================================================
-- 1 · El mensual es el mes entero
-- ============================================================================
--
-- 0015 cortaba el PENULTIMO dia y pagaba el ultimo, asi que el ultimo dia del
-- mes no tenia bloque propio: arrastraba al mes siguiente. Eso desaparece.
--
--    mes de 31 dias   acumula 1-31, se paga el 1 del mes siguiente
--    mes de 30 dias   acumula 1-30, se paga el 1 del mes siguiente
--    febrero de 28    acumula 1-28, se paga el 1 de marzo
--
-- El dia de pago sigue quedando fuera del bloque por construccion, sin tener
-- que escribirlo en ningun sitio: `liquidar_*` y `confirmar_ciclo` exigen
-- `hoy_local() > periodo_fin`, y el primer dia en que eso se cumple para un
-- bloque que acaba el ultimo dia del mes es justo el 1 del mes siguiente.

create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    -- Sin caso especial para el ultimo dia del mes: ya no arrastra, cae en su
    -- propio mes como cualquier otro dia.
    when c = 'mensual' then date_trunc('month', f)::date
    else ancla_quincena() + (floor((f - ancla_quincena())::numeric / 14) * 14)::integer
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then (periodo_inicio(f, c) + interval '1 month - 1 day')::date
    else periodo_inicio(f, c) + 13
  end
$function$;

-- ============================================================================
-- 2 · La quincena vigente empieza el 17 de agosto de 2026
-- ============================================================================
--
-- La cadena quincenal no vive en una columna de fechas: la define el puntero
-- del candado. `ancla_quincena()` es `ultimo_ciclo_q_cerrado + 14`, o sea el
-- inicio del bloque abierto. Para que ese bloque empiece el 17 de agosto, el
-- puntero tiene que quedar catorce dias antes: el 3 de agosto.
--
-- A partir de ahi la cadena rueda sola:
--
--    17 - 30 ago   (se cobra desde el 31)
--    31 ago - 13 sep
--    14 - 27 sep
--    28 sep - 11 oct ...
--
-- El `where` es el que hace que volver a pasar esta migracion sea inofensivo:
-- en cuanto se confirme el bloque del 17 el puntero avanzara solo, y entonces
-- esta linea ya no toca nada. Sin el, re-aplicar el fichero reabriria un ciclo
-- que ya se cerro y se podria pagar dos veces.

do $$
declare
  v_inicio date := date '2026-08-17';   -- el unico numero que hay que cambiar
  v_n      int;
begin
  -- `is null or` no es adorno: con la columna nula, `NULL < v_inicio` no es
  -- falso sino nulo, la fila no entra en el where y el puntero se queda sin
  -- sembrar. Y sin puntero, `ancla_quincena()` ancla la cadena en hoy, que es
  -- como el bloque acaba empezando el dia en que uno mira la pantalla.
  update ajustes
     set ultimo_ciclo_q_cerrado = v_inicio - 14
   where ultimo_ciclo_q_cerrado is null
      or ultimo_ciclo_q_cerrado < v_inicio;
  get diagnostics v_n = row_count;

  if v_n > 0 then
    raise notice 'Cadena quincenal realineada: el bloque abierto va del % al %',
      v_inicio, v_inicio + 13;
  else
    raise notice 'Cadena quincenal sin tocar: el puntero ya esta en % o mas alla', v_inicio;
  end if;
end $$;
