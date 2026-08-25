-- ============================================================
--  ESTAJOS · el lote actual, re-aplicable
--  Generado por DESPLIEGUE/generar.sh — no editar a mano.
--  Origen: BACKEND/supabase/migrations/
-- ============================================================
--
--  Contiene, en orden:
--    0015_correcciones.sql
--    0016_acompletar_jornada.sql
--    0017_encargado_a_bordo.sql
--    0018_mes_natural_y_ancla.sql
--    0019_horas_central_plus_chofer.sql
--    0020_parte_liberado_y_pin_visible.sql
--    0021_pines_sin_caducidad_y_chofer_configurable.sql
--    0022_temporales_ocupan_plaza.sql
--
--  Se aplica entero de una vez en el SQL Editor de Supabase.
--  Antes: Database → Backups, copia de seguridad.
--  Antes también: Database → Extensions, activar pg_cron (lo pide
--  0013 para la purga a 60 dias).
-- ============================================================


-- ─────────────────────────────────────────────────────────────
-- 0015_correcciones.sql
-- ─────────────────────────────────────────────────────────────

-- Correcciones sobre 0001-0014, del repaso de `correcciones.pdf` y de la regla
-- de ciclos tal como quedo fijada. Cuatro cosas independientes:
--
--   1. El quincenal paga SIEMPRE catorce dias: bloques rodantes encadenados.
--   2. El mensual corta el penultimo dia del mes y se paga el ultimo.
--   3. Las tarifas no pueden ser 0 ni negativas.
--   4. Un adelanto no puede fecharse en un ciclo ya cerrado.

-- ============================================================================
-- 1 y 2 · Los limites de un bloque
-- ============================================================================
--
-- Lo que hacia 0012 y estaba mal: partia el mes en 1-14 y 15-28 y mandaba los
-- dias 29, 30 y 31 al bloque 1-14 del mes siguiente. Ese bloque acababa pagando
-- DIECISIETE dias con la etiqueta "del 1 al 14". La regla es que el periodo que
-- se paga son siempre catorce dias.
--
-- Quincenal · bloques de 14 dias encadenados. La base es el 1-14; a partir de
-- ahi la cadena rueda y los limites dejan de caer en dias fijos del calendario:
--
--     1 - 14 sep   (se cobra desde el 15)
--    15 - 28 sep   (desde el 29)
--    29 sep - 12 oct
--    13 - 26 oct
--    27 oct - 9 nov ...
--
-- Ese desplazamiento ES el arrastre. Ningun dia queda fuera de un bloque y
-- ningun bloque paga de mas.
--
-- Mensual · sigue anclado al mes, pero el corte es el PENULTIMO dia y el dia de
-- pago el ultimo:
--
--    mes de 31 dias   acumula 1-30, se paga el 31
--    mes de 30 dias   acumula 1-29, se paga el 30
--    febrero de 28    acumula 1-27, se paga el 28
--
-- El ultimo dia del mes no tiene bloque propio: arrastra al mes siguiente.
--
-- El dia de pago de un bloque queda fuera del bloque por construccion, en los
-- dos ciclos: `liquidar_*` exige `hoy_local() > periodo_fin`.
--
-- No hay que migrar ningun dato: la cadena quincenal la define el puntero del
-- candado (`ultimo_ciclo_q_cerrado`), que ya apunta al inicio de un bloque. El
-- bloque abierto ahora mismo conserva su fecha de inicio. Lo ya pagado no se
-- toca: `pagos` guarda su rango escrito, no lo recalcula.

-- El ancla de la cadena quincenal: el inicio del ciclo vigente, o sea el
-- puntero del candado mas catorce. Como el puntero solo avanza de bloque en
-- bloque (`confirmar_ciclo`), la rejilla que define es estable para siempre y
-- no hace falta guardarla en ninguna columna.
--
-- Sin puntero, o sin sesion (semilla, migraciones), la cadena se ancla en hoy.
create or replace function ancla_quincena()
 returns date
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select coalesce((select ultimo_ciclo_q_cerrado + 14 from ajustes where org_id = mi_org()),
                  hoy_local())
$function$;

-- Donde arranca la cadena de una organizacion nueva: la quincena natural en la
-- que cae `f`, o sea el dia 1 o el dia 15. Asi el primer bloque es "la base"
-- —el 1-14 o el 15-28— y a partir de ahi la cadena rueda de catorce en
-- catorce. Sin esto, una organizacion creada un martes 7 tendria bloques
-- 7-20, 21-3... que no se parecen a nada de lo que la gente espera ver.
create or replace function base_quincena(f date)
 returns date
 language sql
 immutable
as $function$
  select case when extract(day from f) <= 14
              then date_trunc('month', f)::date
              else (date_trunc('month', f) + interval '14 days')::date
         end
$function$;

-- Bloque en el que se cobra el dia `f`.
--
-- `floor` y no la division entera de Postgres, que trunca hacia cero: sin eso
-- una fecha anterior al ancla caeria en el bloque de al lado.
create or replace function periodo_inicio(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then
      case when f = (date_trunc('month', f) + interval '1 month - 1 day')::date
           then (date_trunc('month', f) + interval '1 month')::date
           else  date_trunc('month', f)::date
      end
    else ancla_quincena() + (floor((f - ancla_quincena())::numeric / 14) * 14)::integer
  end
$function$;

create or replace function periodo_fin(f date, c ciclo_pago)
 returns date
 language sql
 stable
as $function$
  select case
    when c = 'mensual' then (periodo_inicio(f, c) + interval '1 month - 2 days')::date
    else periodo_inicio(f, c) + 13
  end
$function$;

-- Encadenado. `p_inicio` es siempre el inicio de un bloque, nunca una fecha
-- suelta, asi que aqui no hace falta el ancla.
create or replace function siguiente_periodo(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case when c = 'mensual' then (p_inicio + interval '1 month')::date
              else p_inicio + 14 end
$function$;

create or replace function periodo_anterior(p_inicio date, c ciclo_pago)
 returns date
 language sql
 immutable
as $function$
  select case when c = 'mensual' then (p_inicio - interval '1 month')::date
              else p_inicio - 14 end
$function$;

-- ============================================================================
-- 3 · Las tarifas tienen que ser mayores que cero
-- ============================================================================
--
-- La interfaz dejaba escribir 0 y numeros negativos en la tarifa por plaza, en
-- la tarifa por hora y en la del chofer. Se corrige tambien en las pantallas,
-- pero la comprobacion tiene que estar aqui: `adelantos`, `jornadas` y
-- `plazas_vehiculo` ya tienen su `check` y estas columnas no, y cualquiera con
-- la clave publica puede mandar el UPDATE directo saltandose el formulario.
--
-- `not valid` a proposito: obliga a las filas nuevas y a las que se modifiquen,
-- pero NO revisa las que ya existen. Las tres columnas nacieron con `default 0`
-- en el esquema original, asi que es muy probable que en una base con historia
-- haya filas a cero y un `check` normal haria fallar la migracion entera. Para
-- localizarlas:
--
--   select 'vehiculo' as que, id, nombre, tarifa_plaza from vehiculos where tarifa_plaza <= 0
--   union all
--   select 'trabajador', id, nombre, tarifa_hora from trabajadores where tarifa_hora <= 0;
--
-- Cuando eso salga vacio se pueden cerrar del todo con
-- `alter table ... validate constraint ...`.

alter table vehiculos    drop constraint if exists vehiculos_tarifa_positiva;
alter table vehiculos    add  constraint vehiculos_tarifa_positiva
  check (tarifa_plaza > 0) not valid;

alter table trabajadores drop constraint if exists trabajadores_tarifa_positiva;
alter table trabajadores add  constraint trabajadores_tarifa_positiva
  check (tarifa_hora > 0) not valid;

alter table ajustes      drop constraint if exists ajustes_tarifas_positivas;
alter table ajustes      add  constraint ajustes_tarifas_positivas
  check (tarifa_chofer > 0 and tarifa_temporal > 0) not valid;

-- `set_tarifas` daba por buenos el 0 y los negativos y los escribia. Ahora lo
-- dice con un mensaje que se puede enseñar, en vez de dejar que salte el check
-- con la jerga de Postgres.
create or replace function set_tarifas(p_chofer numeric default null, p_temporal numeric default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'Solo un administrador puede cambiar las tarifas'; end if;
  if v_org is null then raise exception 'Sesion sin organizacion'; end if;
  if p_chofer   is not null and p_chofer   <= 0 then
    raise exception 'La tarifa de chofer tiene que ser mayor que 0';
  end if;
  if p_temporal is not null and p_temporal <= 0 then
    raise exception 'La tarifa de temporales tiene que ser mayor que 0';
  end if;

  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal)
  values (v_org, coalesce(p_chofer, 10.00), coalesce(p_temporal, 8.00))
  on conflict (org_id) do update set
    tarifa_chofer   = coalesce(p_chofer,   ajustes.tarifa_chofer),
    tarifa_temporal = coalesce(p_temporal, ajustes.tarifa_temporal),
    actualizado_at  = now();

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'tarifas.cambiadas', 'ajustes', v_org,
          jsonb_build_object('chofer', p_chofer, 'temporal', p_temporal));
end $function$;

-- ============================================================================
-- 4 · Un adelanto no se puede fechar en un ciclo ya cerrado
-- ============================================================================
--
-- Poder elegir la fecha es deliberado: un adelanto entregado el dia 28 y
-- anotado el 2 pertenece al ciclo del 28. Lo que no puede es caer en un ciclo
-- que ya se cobro. Ese adelanto no se pierde —el arrastre lo recoge en el pago
-- siguiente— pero se descuenta de un ciclo que no es el suyo y estira hacia
-- atras la etiqueta de ese recibo, con lo que el recibo viejo, ya entregado,
-- deja de cuadrar.
--
-- Va como disparador y no dentro de una funcion porque el adelanto entra por un
-- INSERT directo contra la tabla desde el navegador (`useEstajos.js`), no por
-- ninguna RPC: este es el unico sitio que lo cierra de verdad.
--
-- El criterio es `fecha >= ciclo_vigente(ciclo)`: el vigente es el bloque mas
-- antiguo que un administrador todavia no ha confirmado como cerrado, asi que
-- todo lo anterior es, por definicion, un ciclo terminado. Es el mismo candado
-- que ya gobierna los pagos, no un concepto nuevo.

create or replace function adelanto_en_ciclo_abierto()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_ciclo ciclo_pago;
  v_ini   date;
begin
  -- Sin sesion de usuario no hay ciclo que consultar: es la semilla, una
  -- migracion o `service_role`, igual que en `fijar_org()`.
  if mi_org() is null then return new; end if;

  -- La furgoneta solo tiene ciclo quincenal; el empleado, el de su ficha.
  select coalesce((select payment_period from trabajadores where id = new.trabajador_id),
                  'quincenal')
    into v_ciclo;

  v_ini := ciclo_vigente(v_ciclo);

  if new.fecha < v_ini then
    raise exception 'Ese ciclo ya esta cerrado: el adelanto no puede ser anterior al %', v_ini
      using errcode = 'P0001';
  end if;

  return new;
end $function$;

drop trigger if exists trg_adelanto_ciclo_abierto on adelantos;
create trigger trg_adelanto_ciclo_abierto
  before insert or update of fecha on adelantos
  for each row execute function adelanto_en_ciclo_abierto();

-- La organizacion nueva arranca con la cadena sobre la base 1-14 / 15-28, no
-- sobre el dia suelto en que se creo. Es el unico cambio respecto a 0012.
create or replace function crear_organizacion(p_nombre text, p_correo_admin text, p_tarifa_chofer numeric default 10.00, p_tarifa_temporal numeric default 8.00)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_user uuid;
  v_org  uuid;
begin
  select id into v_user from auth.users where lower(email) = lower(p_correo_admin);
  if v_user is null then
    raise exception 'No existe ningun usuario con el correo %. Crealo primero en Authentication → Users.', p_correo_admin;
  end if;

  if exists (select 1 from perfiles where user_id = v_user) then
    raise exception 'Ese usuario ya tiene perfil en una organizacion';
  end if;

  if p_tarifa_chofer <= 0 or p_tarifa_temporal <= 0 then
    raise exception 'Las tarifas tienen que ser mayores que 0';
  end if;

  insert into organizaciones (nombre) values (p_nombre) returning id into v_org;

  -- El ultimo ciclo cerrado es el anterior al que esta corriendo: se empieza a
  -- cobrar por el bloque en curso, no por el historico.
  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                       ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado)
  values (v_org, p_tarifa_chofer, p_tarifa_temporal,
          periodo_anterior(base_quincena(hoy_local()), 'quincenal'),
          periodo_anterior(periodo_inicio(hoy_local(), 'mensual'), 'mensual'));

  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin');

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, v_user, 'org.creada', 'organizacion', v_org,
          jsonb_build_object('nombre', p_nombre, 'admin', p_correo_admin));

  return v_org;
end $function$;

grant execute on function base_quincena(date) to anon, authenticated, service_role;
grant execute on function crear_organizacion(text, text, numeric, numeric) to anon, authenticated, service_role;
grant execute on function ancla_quincena() to anon, authenticated, service_role;
grant execute on function periodo_inicio(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function periodo_fin(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function siguiente_periodo(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function periodo_anterior(date, ciclo_pago) to anon, authenticated, service_role;
grant execute on function set_tarifas(numeric, numeric) to anon, authenticated, service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0016_acompletar_jornada.sql
-- ─────────────────────────────────────────────────────────────

-- Acompletar una jornada ya registrada, en vez de rehacer el parte entero.
--
-- El destajo se sabe a veces dias despues de trabajarlo, pero tiene que quedar
-- apuntado en el dia que se hizo. La unica via que habia era reenviar el parte,
-- y reenviar BORRA las jornadas del dia y las vuelve a escribir: eso es
-- rehacer, no acompletar, y por ahi se pierde lo que ya estaba puesto.
--
-- Queda asi:
--   · Un parte enviado no se reenvia desde campo. Ni el de ayer ni el de hoy.
--   · Lo unico que se toca es un campo que siga en 0, de una persona que ya
--     esta en el parte, y solo lo toca el encargado que registro ese parte.
--   · Central (admin) conserva la via de correccion completa.

-- --- 1. La funcion de acompletar ---------------------------------------------

create or replace function completar_jornada(
  p_fecha date,
  p_vehiculo uuid,
  p_trabajador uuid,
  p_horas numeric default 0,
  p_destajo numeric default 0)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_parte  uuid;
  v_duenno uuid;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if coalesce(p_horas, 0) <= 0 and coalesce(p_destajo, 0) <= 0 then
    raise exception 'No hay nada que acompletar: pon horas o destajo';
  end if;

  select id, encargado_id into v_parte, v_duenno
  from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo
    and enviado_at is not null;

  if v_parte is null then
    raise exception 'Esa furgoneta no tiene parte del %', p_fecha;
  end if;

  -- El parte es de quien lo registro. Al resto ni se les ofrece en la
  -- interfaz, pero la regla vive aqui, no en la pantalla.
  if v_duenno is distinct from mi_trabajador() and not es_admin() then
    raise exception 'Ese parte lo registro otra persona: solo quien lo registro puede acompletarlo';
  end if;

  -- Solo sube lo que vale 0. Nunca pisa un valor que ya significa algo, nunca
  -- da de alta a nadie y nunca baja una cifra.
  update jornadas
  set horas   = case when horas = 0   and coalesce(p_horas, 0)   > 0 then p_horas   else horas   end,
      destajo = case when destajo = 0 and coalesce(p_destajo, 0) > 0 then p_destajo else destajo end
  where parte_id = v_parte
    and trabajador_id = p_trabajador
    and pago_id is null
    and (   (horas = 0   and coalesce(p_horas, 0)   > 0)
         or (destajo = 0 and coalesce(p_destajo, 0) > 0));

  if not found then
    raise exception 'Esa jornada no se puede acompletar: o ya esta liquidada, o lo que intentas poner ya vale algo';
  end if;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'jornada.acompletada', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo,
                             'trabajador', p_trabajador,
                             'horas', p_horas, 'destajo', p_destajo));
end $function$;

grant execute on function completar_jornada(date, uuid, uuid, numeric, numeric)
  to anon, authenticated, service_role;

-- --- 2. `enviar_parte` deja de reescribir ------------------------------------
--
-- 0013 dejaba rellenar ceros desde el propio reenvio, pero solo en dias
-- pasados: el parte de HOY se reescribia entero, borrando el equipo que ya
-- hubiera. Ahora el reenvio se rechaza siempre y el relleno de ceros tiene su
-- propia puerta, `completar_jornada`, que ademas comprueba de quien es el
-- parte. El resto de la funcion no cambia.

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_encargado  uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_tarifa_ch  numeric(12,2);
  v_tarifa_tm  numeric(12,2);
  v_tarifa_pl  numeric(12,2);
  v_plazas     int;
  v_equipo     int;
  r            jsonb;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
  end if;

  select id, encargado_id into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  -- Un parte enviado no se rehace desde campo.
  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_encargado then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select tarifa_chofer, tarifa_temporal into v_tarifa_ch, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo = 0 then
    raise exception 'El parte no lleva a nadie';
  end if;
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

  -- Una jornada tiene que valer algo: o horas, o destajo.
  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                encargado_id = coalesce(excluded.encargado_id, partes.encargado_id)
  returning id into v_parte;

  -- Solo se sustituye lo que aun no se ha pagado.
  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La insignia de chofer es un suelo: ese dia se cobra la mayor de las
      -- dos tarifas, nunca menos de lo que la persona cobra normalmente.
      case when (r->>'rol') = 'chofer' then greatest(t.tarifa_hora, v_tarifa_ch) else t.tarifa_hora end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;   -- jornada ya liquidada: se respeta
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    if coalesce((r->>'horas')::numeric, 0) > 0 or coalesce((r->>'destajo')::numeric, 0) > 0 then
      insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
      values (v_org, v_parte, r->>'nombre',
              coalesce((r->>'horas')::numeric, 0),
              coalesce((r->>'destajo')::numeric, 0),
              v_tarifa_tm);
    end if;
  end loop;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_equipo, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo));

  return v_parte;
end $function$;

-- --- 3. Un encargado no edita jornadas por su cuenta -------------------------
--
-- `jornadas_encargado` y `temporales_encargado` eran `for all`: desde el
-- navegador se podia hacer un UPDATE directo sobre las horas de cualquier parte
-- propio, sin pasar por ninguna funcion. Mientras eso siga abierto, "no se
-- modifican las personas ya puestas" es un adorno de la pantalla.
--
-- La aplicacion de campo nunca escribe en estas tablas: todo va por
-- `enviar_parte` y `completar_jornada`, que son SECURITY DEFINER y no dependen
-- de estas politicas. Se quedan en lectura, que ya la da `*_lectura`.

drop policy if exists jornadas_encargado   on jornadas;
drop policy if exists temporales_encargado on temporales;


-- ─────────────────────────────────────────────────────────────
-- 0017_encargado_a_bordo.sql
-- ─────────────────────────────────────────────────────────────

-- El encargado deja de ser "quien entro con el PIN" y pasa a ser un rol que se
-- marca a mano, como el de chofer.
--
-- Hasta ahora `partes.encargado_id` significaba dos cosas a la vez:
--   1. quien registro el parte (la sesion del PIN), y
--   2. quien iba de encargado en esa furgoneta.
--
-- Eran lo mismo porque la base lo tomaba de la sesion, sin preguntar. En cuanto
-- el encargado a bordo se elige a mano —y puede no haberlo— las dos cosas se
-- separan, y hay que separarlas de verdad: la propiedad del parte (quien puede
-- acompletarlo) es de QUIEN LO REGISTRO, no de quien lleve la insignia.
--
--   · `partes.registrado_por`  -> la sesion del PIN. Es la propiedad.
--   · `partes.encargado_id`    -> el encargado a bordo. Opcional, elegido.

-- --- 1. La columna que faltaba -----------------------------------------------
--
-- Para todo lo ya registrado las dos cosas eran la misma, asi que el relleno es
-- exacto: no hay parte antiguo que cambie de dueño.

alter table partes add column if not exists registrado_por uuid
  references trabajadores(id) on delete set null;

update partes set registrado_por = encargado_id
where registrado_por is null and encargado_id is not null;

create index if not exists partes_registrado_idx on partes (org_id, registrado_por);

comment on column partes.registrado_por is
  'Encargado que envio el parte desde campo. Es quien puede acompletarlo.';
comment on column partes.encargado_id is
  'Encargado a bordo de la furgoneta ese dia. Opcional: puede no haberlo.';

-- --- 2. La vista lleva las dos -----------------------------------------------
--
-- Central agrupa el reporte diario por esta columna. Tiene que seguir
-- agrupando por quien registro, o cada furgoneta sin encargado a bordo caeria
-- en el mismo monton de "sin asignar".

-- Entre `if` a proposito. `create or replace view` solo deja AÑADIR columnas
-- por el final, y 0019 le añade tres mas encima de esta version. Al repasar el
-- lote entero — que es como se sube un cambio en este proyecto — este bloque
-- se encontraba la vista de 0019 e intentaba dejarla en la de 0017: eso es
-- quitar columnas, y Postgres corta con `42P16: cannot drop columns from view`.
-- Soltar la vista tampoco vale: arrastraria a v_saldo_trabajador y
-- v_saldo_vehiculo, que cuelgan de ella.
--
-- Si `registrado_por` ya esta, esta migracion no tiene nada que hacer.
do $mig0017$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public'
                   and table_name   = 'v_jornadas_detalle'
                   and column_name  = 'registrado_por') then
    execute $vista$
      create or replace view v_jornadas_detalle as
      select
        j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
        j.tarifa_hora, j.origen, j.pago_id,
        p.fecha, p.vehiculo_id, p.encargado_id,
        round((j.horas * j.tarifa_hora) + j.destajo, 2) as total,
        p.registrado_por
      from jornadas j
      join partes p on p.id = j.parte_id
    $vista$;
    execute 'alter view v_jornadas_detalle set (security_invoker = on)';
  end if;
end $mig0017$;

-- --- 3. RLS: el parte es de quien lo registra --------------------------------
--
-- Las dos politicas exigian `encargado_id = mi_trabajador()`. Con el encargado
-- a bordo opcional eso es falso: un parte sin encargado tiene la columna a
-- null, y uno con encargado ajeno la tiene con el id de otro.

drop policy if exists partes_encargado_inserta  on partes;
drop policy if exists partes_encargado_actualiza on partes;

create policy partes_encargado_inserta on partes for insert to authenticated
  with check (
    org_id = mi_org() and mi_rol() = 'encargado' and
    registrado_por = mi_trabajador() and vehiculo_id is not null and
    fecha <= current_date
  );
create policy partes_encargado_actualiza on partes for update to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    registrado_por = mi_trabajador() and vehiculo_id is not null
  )
  with check (registrado_por = mi_trabajador() and vehiculo_id is not null);

-- --- 4. `enviar_parte`: los roles viajan con las personas --------------------
--
-- El encargado a bordo no lleva parametro propio: viaja dentro de `p_jornadas`
-- con `es_encargado: true`, igual que el chofer viaja con `rol: 'chofer'`. Asi
-- la firma no cambia (PostgREST no se queda con dos versiones de la funcion) y
-- la misma persona puede ser encargado y chofer, que es como estaba.
--
-- De paso se comprueban las dos reglas que antes no comprobaba nadie: un solo
-- chofer y un solo encargado por furgoneta.

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_registra   uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_encargados uuid[];
  v_encargado  uuid;
  v_choferes   int;
  v_tarifa_ch  numeric(12,2);
  v_tarifa_tm  numeric(12,2);
  v_tarifa_pl  numeric(12,2);
  v_plazas     int;
  v_equipo     int;
  r            jsonb;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
  end if;

  select id, registrado_por into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  -- Un parte enviado no se rehace desde campo.
  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_registra then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select tarifa_chofer, tarifa_temporal into v_tarifa_ch, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo = 0 then
    raise exception 'El parte no lleva a nadie';
  end if;
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

  -- Un solo chofer, y el que dice la cabecera.
  -- `e` y no `r`: `r` ya es la variable del bucle de mas abajo, y dentro de una
  -- consulta plpgsql no distingue el alias de la variable.
  select count(*) into v_choferes
  from jsonb_array_elements(p_jornadas) e where (e->>'rol') = 'chofer';
  if v_choferes <> 1 then
    raise exception 'Una furgoneta lleva exactamente un chofer, y este parte lleva %', v_choferes;
  end if;
  if not exists (
    select 1 from jsonb_array_elements(p_jornadas) e
    where (e->>'rol') = 'chofer' and (e->>'trabajador_id')::uuid = p_chofer
  ) then
    raise exception 'El chofer del parte no coincide con el marcado en el equipo';
  end if;

  -- Un encargado a bordo como mucho. Puede no haber ninguno.
  select array_agg((e->>'trabajador_id')::uuid) into v_encargados
  from jsonb_array_elements(p_jornadas) e
  where coalesce((e->>'es_encargado')::boolean, false);
  if coalesce(array_length(v_encargados, 1), 0) > 1 then
    raise exception 'Solo puede ir un encargado por furgoneta, y este parte lleva %',
      array_length(v_encargados, 1);
  end if;
  v_encargado := v_encargados[1];

  -- Una jornada tiene que valer algo: o horas, o destajo.
  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, registrado_por, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, v_registra, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                -- Sin coalesce: "no hay encargado a bordo" es una respuesta,
                -- no un hueco que haya que rellenar con la de antes.
                encargado_id = excluded.encargado_id,
                registrado_por = coalesce(excluded.registrado_por, partes.registrado_por)
  returning id into v_parte;

  -- Solo se sustituye lo que aun no se ha pagado.
  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La insignia de chofer es un suelo: ese dia se cobra la mayor de las
      -- dos tarifas, nunca menos de lo que la persona cobra normalmente.
      case when (r->>'rol') = 'chofer' then greatest(t.tarifa_hora, v_tarifa_ch) else t.tarifa_hora end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;   -- jornada ya liquidada: se respeta
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    if coalesce((r->>'horas')::numeric, 0) > 0 or coalesce((r->>'destajo')::numeric, 0) > 0 then
      insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
      values (v_org, v_parte, r->>'nombre',
              coalesce((r->>'horas')::numeric, 0),
              coalesce((r->>'destajo')::numeric, 0),
              v_tarifa_tm);
    end if;
  end loop;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_equipo, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- --- 5. `completar_jornada`: la propiedad tambien cambia de columna ----------

create or replace function completar_jornada(
  p_fecha date,
  p_vehiculo uuid,
  p_trabajador uuid,
  p_horas numeric default 0,
  p_destajo numeric default 0)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_parte  uuid;
  v_duenno uuid;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if coalesce(p_horas, 0) <= 0 and coalesce(p_destajo, 0) <= 0 then
    raise exception 'No hay nada que acompletar: pon horas o destajo';
  end if;

  select id, registrado_por into v_parte, v_duenno
  from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo
    and enviado_at is not null;

  if v_parte is null then
    raise exception 'Esa furgoneta no tiene parte del %', p_fecha;
  end if;

  -- El parte es de quien lo registro, lleve o no la insignia de encargado.
  if v_duenno is distinct from mi_trabajador() and not es_admin() then
    raise exception 'Ese parte lo registro otra persona: solo quien lo registro puede acompletarlo';
  end if;

  -- Solo sube lo que vale 0. Nunca pisa un valor que ya significa algo, nunca
  -- da de alta a nadie y nunca baja una cifra.
  update jornadas
  set horas   = case when horas = 0   and coalesce(p_horas, 0)   > 0 then p_horas   else horas   end,
      destajo = case when destajo = 0 and coalesce(p_destajo, 0) > 0 then p_destajo else destajo end
  where parte_id = v_parte
    and trabajador_id = p_trabajador
    and pago_id is null
    and (   (horas = 0   and coalesce(p_horas, 0)   > 0)
         or (destajo = 0 and coalesce(p_destajo, 0) > 0));

  if not found then
    raise exception 'Esa jornada no se puede acompletar: o ya esta liquidada, o lo que intentas poner ya vale algo';
  end if;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'jornada.acompletada', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo,
                             'trabajador', p_trabajador,
                             'horas', p_horas, 'destajo', p_destajo));
end $function$;


-- ─────────────────────────────────────────────────────────────
-- 0018_mes_natural_y_ancla.sql
-- ─────────────────────────────────────────────────────────────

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


-- ─────────────────────────────────────────────────────────────
-- 0019_horas_central_plus_chofer.sql
-- ─────────────────────────────────────────────────────────────

-- Cuatro cambios que van juntos porque los tres primeros tocan la misma suma:
--
--   1. Central puede AÑADIR horas y destajo a una jornada que ya existe, sin
--      pisar lo que fichó el encargado. Lo añadido se guarda aparte para poder
--      enseñarlo como "10+2".
--   2. La insignia de chofer deja de ser una tarifa y pasa a ser un PLUS fijo:
--      6 € al pago del dia, y solo si esa persona cobra menos de 7 €/h.
--   3. Borrar una jornada pagada ya no la borra: la oculta. Sin pagar, se borra
--      de verdad y se recuenta el dia de la furgoneta.
--   4. Los temporales dejan de borrarse cada noche.
--
-- IMPORTANTE — la formula del importe esta escrita en DOS sitios: aqui, en
-- `v_jornadas_detalle.total`, y en el front, en `calcEmpleado()`. Las dos
-- cambian en este lote. `FRONTEND/scripts/test-calculos.mjs` compara ahora las
-- dos con los mismos datos para que no puedan volver a separarse en silencio.

-- ============================================================================
-- 1 · Las columnas nuevas
-- ============================================================================

-- Lo que Central añade encima de lo fichado. Se guarda aparte, no sumado, para
-- que en pantalla se pueda distinguir "10 de campo + 2 de oficina".
alter table jornadas add column if not exists horas_central   numeric not null default 0;
alter table jornadas add column if not exists destajo_central numeric not null default 0;

alter table jornadas drop constraint if exists jornadas_central_no_negativo;
alter table jornadas add  constraint jornadas_central_no_negativo
  check (horas_central >= 0 and horas_central <= 24 and destajo_central >= 0);

-- El plus del chofer, congelado el dia que se registro. Si mañana cambian los
-- 6 € o el umbral, lo de ayer no se reescribe — igual que la tarifa por hora.
alter table jornadas add column if not exists plus_chofer numeric not null default 0;

alter table jornadas drop constraint if exists jornadas_plus_no_negativo;
alter table jornadas add  constraint jornadas_plus_no_negativo check (plus_chofer >= 0);

-- Una jornada pagada no se borra: se oculta. La fila sigue respaldando su pago
-- y la purga de 60 dias se la lleva como a todo lo demas.
alter table jornadas add column if not exists oculta boolean not null default false;
create index if not exists jornadas_visibles_idx on jornadas (org_id, trabajador_id) where not oculta;

comment on column jornadas.horas_central is
  'Horas añadidas desde Central sobre las ya fichadas. Se enseñan aparte ("10+2").';
comment on column jornadas.plus_chofer is
  'Plus por conducir, congelado al registrar. 0 si esa persona no llegaba al umbral.';
comment on column jornadas.oculta is
  'Borrada desde Central estando ya pagada: no se ve, pero respalda su pago.';

-- Los dos numeros de la regla del chofer. Van en `ajustes` y no en el codigo
-- para que el dia que pidan cambiarlos sea un UPDATE y no una migracion; por
-- ahora no hay pantalla que los toque, son fijos a efectos practicos.
--
-- `tarifa_chofer` se queda donde esta, sin uso: era el suelo de la regla vieja
-- y lo ya registrado con ella no se toca.
alter table ajustes add column if not exists umbral_chofer numeric not null default 7.00;
alter table ajustes add column if not exists plus_chofer   numeric not null default 6.00;

comment on column ajustes.tarifa_chofer is
  'OBSOLETA desde 0019: era el suelo por hora de la regla anterior. Sustituida por umbral_chofer + plus_chofer.';

-- ============================================================================
-- 2 · La vista, que es de donde sale todo el dinero
-- ============================================================================
--
-- `liquidar_trabajador` y `v_saldo_trabajador` suman `total`, asi que con
-- cambiarlo aqui la nomina entera se entera sola.
--
-- Las columnas nuevas van AL FINAL: `create or replace view` solo deja añadir
-- por ahi, y soltar la vista arrastraria a las dos de saldo.

create or replace view v_jornadas_detalle as
select
  j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
  j.tarifa_hora, j.origen, j.pago_id,
  p.fecha, p.vehiculo_id, p.encargado_id,
  round(((j.horas + j.horas_central) * j.tarifa_hora)
        + j.destajo + j.destajo_central + j.plus_chofer, 2) as total,
  p.registrado_por,
  j.horas_central, j.destajo_central, j.plus_chofer
from jornadas j
join partes p on p.id = j.parte_id
where not j.oculta;

alter view v_jornadas_detalle set (security_invoker = on);

-- ============================================================================
-- 3 · La insignia de chofer, ahora un plus
-- ============================================================================
--
-- Antes: `tarifa_hora = greatest(tarifa, tarifa_chofer)` — conducir te subia la
-- tarifa al suelo de 10 €/h.
-- Ahora: la tarifa no se toca nunca, y quien cobra menos del umbral se lleva el
-- plus fijo por conducir ese dia.

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_registra   uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_encargados uuid[];
  v_encargado  uuid;
  v_choferes   int;
  v_umbral     numeric(12,2);
  v_plus       numeric(12,2);
  v_tarifa_tm  numeric(12,2);
  v_tarifa_pl  numeric(12,2);
  v_plazas     int;
  v_equipo     int;
  r            jsonb;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
  end if;

  select id, registrado_por into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_registra then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select umbral_chofer, plus_chofer, tarifa_temporal
    into v_umbral, v_plus, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo = 0 then
    raise exception 'El parte no lleva a nadie';
  end if;
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

  select count(*) into v_choferes
  from jsonb_array_elements(p_jornadas) e where (e->>'rol') = 'chofer';
  if v_choferes <> 1 then
    raise exception 'Una furgoneta lleva exactamente un chofer, y este parte lleva %', v_choferes;
  end if;
  if not exists (
    select 1 from jsonb_array_elements(p_jornadas) e
    where (e->>'rol') = 'chofer' and (e->>'trabajador_id')::uuid = p_chofer
  ) then
    raise exception 'El chofer del parte no coincide con el marcado en el equipo';
  end if;

  select array_agg((e->>'trabajador_id')::uuid) into v_encargados
  from jsonb_array_elements(p_jornadas) e
  where coalesce((e->>'es_encargado')::boolean, false);
  if coalesce(array_length(v_encargados, 1), 0) > 1 then
    raise exception 'Solo puede ir un encargado por furgoneta, y este parte lleva %',
      array_length(v_encargados, 1);
  end if;
  v_encargado := v_encargados[1];

  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) < 0 or coalesce((r->>'destajo')::numeric, 0) < 0 then
      raise exception 'Ni las horas ni el destajo pueden ser negativos';
    end if;
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, registrado_por, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, v_registra, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                encargado_id = excluded.encargado_id,
                registrado_por = coalesce(excluded.registrado_por, partes.registrado_por)
  returning id into v_parte;

  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo,
                          tarifa_hora, plus_chofer, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La tarifa por hora ya no se toca por conducir.
      t.tarifa_hora,
      -- El plus, congelado: solo para quien no llega al umbral.
      case when (r->>'rol') = 'chofer' and t.tarifa_hora < v_umbral then v_plus else 0 end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    if coalesce((r->>'horas')::numeric, 0) > 0 or coalesce((r->>'destajo')::numeric, 0) > 0 then
      insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
      values (v_org, v_parte, r->>'nombre',
              coalesce((r->>'horas')::numeric, 0),
              coalesce((r->>'destajo')::numeric, 0),
              v_tarifa_tm);
    end if;
  end loop;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_equipo, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- ============================================================================
-- 4 · Que hay ya ese dia: la consulta previa de "Agregar horas"
-- ============================================================================
--
-- Central la llama al elegir fecha, ANTES de que el admin rellene nada, para
-- decidir que pantalla enseñar. Una jornada al dia por persona, mire donde
-- mire: puede estar en el parte de una furgoneta o en el de oficina.

create or replace function estado_jornada(p_trabajador uuid, p_fecha date)
 returns table (
   jornada_id      uuid,
   existe          boolean,
   liquidada       boolean,
   horas           numeric,
   destajo         numeric,
   horas_central   numeric,
   destajo_central numeric,
   origen          text,
   vehiculo        text
 )
 language sql
 stable
 security definer
 set search_path to 'public'
as $function$
  select j.id, true, j.pago_id is not null,
         j.horas, j.destajo, j.horas_central, j.destajo_central,
         j.origen::text, v.nombre
  from jornadas j
  join partes p on p.id = j.parte_id
  left join vehiculos v on v.id = p.vehiculo_id
  where j.org_id = mi_org()
    and j.trabajador_id = p_trabajador
    and p.fecha = p_fecha
    and not j.oculta
  limit 1
$function$;

-- ============================================================================
-- 5 · Agregar horas desde Central: suma, no pisa
-- ============================================================================
--
-- Si ese dia no hay nada, se crea la jornada en el parte de oficina.
-- Si ya hay algo —lo fichara campo o la oficina—, lo nuevo se SUMA en las
-- columnas `_central`, sin tocar lo que ya estaba. Corregir un error es otra
-- cosa y tiene su sitio: el lapiz del Reporte Diario.

create or replace function registrar_horas_central(p_trabajador uuid, p_fecha date, p_horas numeric, p_destajo numeric default 0)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org    uuid := mi_org();
  v_tarifa numeric(12,2);
  v_parte  uuid;
  v_jorn   uuid;
  v_pagada boolean;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede registrar horas desde Central';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar una jornada con fecha futura';
  end if;
  -- Mismo limite que rige cualquier alta: esta puerta no reabre lo viejo.
  if p_fecha < hoy_local() - 30 then
    raise exception 'No se pueden apuntar horas de hace mas de 30 dias (% es de hace % dias)',
      p_fecha, hoy_local() - p_fecha;
  end if;
  if coalesce(p_horas, 0) < 0 or coalesce(p_destajo, 0) < 0 then
    raise exception 'Ni las horas ni el destajo pueden ser negativos';
  end if;
  if coalesce(p_horas, 0) <= 0 and coalesce(p_destajo, 0) <= 0 then
    raise exception 'Pon horas o destajo: algo tiene que valer';
  end if;

  select tarifa_hora into v_tarifa
  from trabajadores where id = p_trabajador and org_id = v_org and activo;
  if v_tarifa is null then
    raise exception 'Trabajador no encontrado';
  end if;

  -- ¿Ya tiene jornada ese dia, en cualquier parte?
  select j.id, j.pago_id is not null into v_jorn, v_pagada
  from jornadas j
  join partes p on p.id = j.parte_id
  where j.org_id = v_org and j.trabajador_id = p_trabajador
    and p.fecha = p_fecha and not j.oculta
  limit 1;

  if v_jorn is not null then
    if v_pagada then
      raise exception 'Esa jornada ya esta liquidada: no se le puede añadir nada';
    end if;

    update jornadas
       set horas_central   = horas_central   + coalesce(p_horas, 0),
           destajo_central = destajo_central + coalesce(p_destajo, 0)
     where id = v_jorn;

    insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
    values (v_org, auth.uid(), 'horas.central.sumadas', 'trabajador', p_trabajador,
            jsonb_build_object('fecha', p_fecha, 'jornada', v_jorn,
                               'horas', p_horas, 'destajo', p_destajo));
    return v_jorn;
  end if;

  -- No hay nada ese dia: se da de alta en el parte de oficina.
  select id into v_parte from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id is null;

  if v_parte is null then
    insert into partes (org_id, fecha, vehiculo_id, enviado_at, creado_por)
    values (v_org, p_fecha, null, now(), auth.uid())
    returning id into v_parte;
  end if;

  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  values (v_org, v_parte, p_trabajador, 'pasajero',
          coalesce(p_horas, 0), coalesce(p_destajo, 0), v_tarifa, 'central')
  returning id into v_jorn;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'horas.central', 'trabajador', p_trabajador,
          jsonb_build_object('fecha', p_fecha, 'horas', p_horas, 'destajo', p_destajo));

  return v_jorn;
end $function$;

-- ============================================================================
-- 6 · Borrar jornadas: pagada se oculta, sin pagar se borra y se recuenta
-- ============================================================================
--
-- La furgoneta cobra por plazas OCUPADAS. Hasta ahora el borrado se hacia
-- contra la tabla desde el navegador y dejaba `plazas_vehiculo` intacta: si
-- borrabas a 2 de 8, la furgoneta seguia facturando 8. Ahora se recuenta.

create or replace function borrar_jornadas(p_ids uuid[])
 returns table (borradas int, ocultadas int)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org     uuid := mi_org();
  v_partes  uuid[];
  v_borr    int := 0;
  v_ocul    int := 0;
  r         record;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede borrar jornadas';
  end if;
  if p_ids is null or array_length(p_ids, 1) is null then
    raise exception 'No hay nada que borrar';
  end if;

  -- Los partes tocados, para recontar despues.
  select array_agg(distinct parte_id) into v_partes
  from jornadas where id = any(p_ids) and org_id = v_org;

  -- Pagada: se oculta. La fila se queda respaldando su pago.
  update jornadas set oculta = true
   where id = any(p_ids) and org_id = v_org and pago_id is not null and not oculta;
  get diagnostics v_ocul = row_count;

  -- Sin pagar: fuera de verdad.
  delete from jornadas
   where id = any(p_ids) and org_id = v_org and pago_id is null;
  get diagnostics v_borr = row_count;

  -- El dia de cada furgoneta afectada vuelve a valer lo que lleve encima.
  for r in
    select p.id as parte_id, p.vehiculo_id, p.fecha,
           (select count(*) from jornadas j where j.parte_id = p.id and not j.oculta) as quedan
    from partes p
    where p.id = any(v_partes) and p.vehiculo_id is not null
  loop
    if r.quedan = 0 then
      -- Un dia sin nadie a bordo no es un dia de cero euros: es que no salio.
      delete from plazas_vehiculo
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    else
      update plazas_vehiculo
         set plazas = r.quedan
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    end if;
  end loop;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'jornadas.borradas', 'jornada',
          jsonb_build_object('borradas', v_borr, 'ocultadas', v_ocul, 'ids', p_ids));

  return query select v_borr, v_ocul;
end $function$;

-- `proteger_liquidado` prohibe TODO update sobre una fila con pago, y eso
-- incluye la marca de ocultar. Se le abre una rendija de un solo dedo: se deja
-- pasar el update que no cambia nada mas que `oculta`. Cualquier otra columna
-- que se mueva sigue rechazada, que es lo que protege el dinero.
--
-- En `adelantos` y `plazas_vehiculo`, que no tienen esa columna, la comparacion
-- se reduce a "no ha cambiado nada" y el comportamiento es el de siempre.
create or replace function proteger_liquidado()
 returns trigger
 language plpgsql
as $function$
begin
  if coalesce(current_setting('estajos.purga', true), '') = 'on' then
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  if tg_op = 'DELETE' then
    if old.pago_id is not null then
      raise exception 'No se puede borrar algo ya liquidado. Anula el pago primero.';
    end if;
    return old;
  end if;

  if old.pago_id is not null and new.pago_id is not distinct from old.pago_id then
    if to_jsonb(new) - 'oculta' = to_jsonb(old) - 'oculta' then
      return new;
    end if;
    raise exception 'No se puede modificar algo ya liquidado. Anula el pago primero.';
  end if;
  return new;
end $function$;

-- ============================================================================
-- 7 · Los temporales dejan de borrarse cada noche
-- ============================================================================
--
-- Se quedan hasta que la purga de 60 dias se los lleve, como todo lo demas.
-- `borrar_temporales_pasados()` se conserva por si hiciera falta a mano, pero
-- ya no la llama nadie sola.

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('estajos-temporales');
  end if;
exception when others then
  null;   -- ni pg_cron ni la tarea: no habia nada que desprogramar
end $$;

grant execute on function estado_jornada(uuid, date) to anon, authenticated, service_role;
grant execute on function borrar_jornadas(uuid[])   to anon, authenticated, service_role;


-- ─────────────────────────────────────────────────────────────
-- 0020_parte_liberado_y_pin_visible.sql
-- ─────────────────────────────────────────────────────────────

-- ============================================================================
-- 0020 · Dos arreglos sueltos
-- ============================================================================
--
--   1. Al borrar en Central todas las jornadas de un dia, la ficha del `parte`
--      sobrevivia con su `enviado_at` puesto. El encargado volvia a esa fecha
--      y seguia viendo la furgoneta "ya enviada", sin poder reenviarla.
--   2. Central ve el PIN entero, no los dos ultimos digitos. Para eso hay que
--      guardarlo en claro: bcrypt no se deshace.

-- ============================================================================
-- 1 · El parte se borra cuando se queda sin nada dentro
-- ============================================================================

create or replace function borrar_jornadas(p_ids uuid[])
 returns table (borradas int, ocultadas int)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org     uuid := mi_org();
  v_partes  uuid[];
  v_borr    int := 0;
  v_ocul    int := 0;
  r         record;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede borrar jornadas';
  end if;
  if p_ids is null or array_length(p_ids, 1) is null then
    raise exception 'No hay nada que borrar';
  end if;

  -- Los partes tocados, para recontar despues.
  select array_agg(distinct parte_id) into v_partes
  from jornadas where id = any(p_ids) and org_id = v_org;

  -- Pagada: se oculta. La fila se queda respaldando su pago.
  update jornadas set oculta = true
   where id = any(p_ids) and org_id = v_org and pago_id is not null and not oculta;
  get diagnostics v_ocul = row_count;

  -- Sin pagar: fuera de verdad.
  delete from jornadas
   where id = any(p_ids) and org_id = v_org and pago_id is null;
  get diagnostics v_borr = row_count;

  -- El dia de cada furgoneta afectada vuelve a valer lo que lleve encima.
  for r in
    select p.id as parte_id, p.vehiculo_id, p.fecha,
           (select count(*) from jornadas j
              where j.parte_id = p.id and not j.oculta)  as quedan,
           (select count(*) from jornadas j
              where j.parte_id = p.id)                   as quedan_total,
           (select count(*) from temporales t
              where t.parte_id = p.id)                   as quedan_temp
    from partes p
    where p.id = any(v_partes) and p.vehiculo_id is not null
  loop
    if r.quedan = 0 then
      -- Un dia sin nadie a bordo no es un dia de cero euros: es que no salio.
      delete from plazas_vehiculo
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;

      -- Y si no queda NADA (ni jornadas ocultas respaldando un pago, ni
      -- temporales), el parte tampoco pinta nada: se va, y el encargado
      -- puede volver a mandar esa furgoneta ese dia.
      if r.quedan_total = 0 and r.quedan_temp = 0 then
        delete from partes where id = r.parte_id and org_id = v_org;
      end if;
    else
      update plazas_vehiculo
         set plazas = r.quedan
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    end if;
  end loop;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'jornadas.borradas', 'jornada',
          jsonb_build_object('borradas', v_borr, 'ocultadas', v_ocul, 'ids', p_ids));

  return query select v_borr, v_ocul;
end $function$;

-- Los partes que ya quedaron atascados antes de este cambio: vacios por
-- dentro y todavia marcados como enviados.
delete from partes p
 where not exists (select 1 from jornadas j where j.parte_id = p.id)
   and not exists (select 1 from temporales t where t.parte_id = p.id)
   and not exists (select 1 from plazas_vehiculo pv where pv.parte_id = p.id);

-- ============================================================================
-- 2 · El PIN entero a la vista en Central
-- ============================================================================
--
-- El hash se queda: es lo que compara `verificar_pin`. Al lado va el PIN en
-- claro, que solo sale por `pines_activos()` — SECURITY DEFINER y con
-- `es_admin()` dentro. Es un PIN de cuatro cifras para entrar a fichar
-- horas, no una contrasena.

alter table pines_encargado add column if not exists pin_claro text;

create or replace function generar_pin(p_trabajador uuid)
 returns text
 language plpgsql
 security definer
 set search_path to 'public', 'extensions'
as $function$
declare
  v_org    uuid;
  v_pin    text;
  v_user   uuid;
  v_correo text;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede generar PINs';
  end if;

  select org_id into v_org from trabajadores
  where id = p_trabajador and org_id = mi_org() and activo;

  if v_org is null then
    raise exception 'El trabajador no existe o no esta activo';
  end if;

  select p.user_id into v_user from perfiles p
  where p.trabajador_id = p_trabajador and p.org_id = v_org;

  if v_user is null then
    v_user   := gen_random_uuid();
    v_correo := 'encargado.' || p_trabajador::text || '@estajos.local';

    -- Las columnas de token van a cadena vacia a proposito: GoTrue las
    -- lee como texto plano y un NULL rompe la lectura de la fila entera.
    insert into auth.users (
      id, instance_id, aud, role, email,
      encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data,
      confirmation_token, recovery_token,
      email_change, email_change_token_new,
      created_at, updated_at
    ) values (
      v_user, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      v_correo, null, now(),
      '{"provider":"email","providers":["email"]}',
      jsonb_build_object('nombre', (select nombre || coalesce(' ' || apellido, '')
                                    from trabajadores where id = p_trabajador)),
      '', '',
      '', '',
      now(), now()
    );

    insert into auth.identities (
      id, user_id, provider_id, identity_data, provider, created_at, updated_at
    ) values (
      gen_random_uuid(), v_user, v_user::text,
      jsonb_build_object('sub', v_user::text, 'email', v_correo),
      'email', now(), now()
    );

    insert into perfiles (user_id, org_id, rol, trabajador_id)
    values (v_user, v_org, 'encargado', p_trabajador);

    insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
    values (v_org, auth.uid(), 'encargado.alta', 'trabajador', p_trabajador);
  else
    -- Reactivar a quien fue encargado antes y vuelve a serlo.
    update perfiles set activo = true where user_id = v_user and not activo;
  end if;

  update trabajadores set es_encargado = true
  where id = p_trabajador and not es_encargado;

  -- --- PIN -----------------------------------------------------------
  v_pin := lpad((floor(random() * 9000) + 1000)::int::text, 4, '0');

  update pines_encargado set activo = false
  where trabajador_id = p_trabajador and activo;

  insert into pines_encargado (org_id, trabajador_id, pin_hash, pin_ultimos, pin_claro)
  values (v_org, p_trabajador, crypt(v_pin, gen_salt('bf', 10)), right(v_pin, 2), v_pin);

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id)
  values (v_org, auth.uid(), 'pin.generado', 'trabajador', p_trabajador);

  return v_pin;
end $function$;

-- Sale una columna nueva, asi que la firma cambia y hay que tirarla antes.
drop function if exists pines_activos();

create or replace function pines_activos()
 returns table(trabajador_id uuid, nombre text, ultimos text, pin text, expira_at timestamptz)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select pe.trabajador_id,
         (t.nombre || ' ' || t.apellido) as nombre,
         pe.pin_ultimos,
         pe.pin_claro,
         pe.expira_at
  from pines_encargado pe
  join trabajadores t on t.id = pe.trabajador_id
  where pe.activo and pe.expira_at > now()
    and pe.org_id = mi_org() and es_admin()
  order by t.nombre
$function$;

grant execute on function pines_activos() to anon, authenticated, service_role;


-- ─────────────────────────────────────────────────────────────
-- 0021_pines_sin_caducidad_y_chofer_configurable.sql
-- ─────────────────────────────────────────────────────────────

-- ============================================================================
-- 0021 · Los PINes dejan de caducar y la regla del chofer se toca desde Central
-- ============================================================================
--
--   1. `pines_encargado.expira_at` nacia a 30 dias. Pasado ese plazo el PIN
--      desaparecia de la lista y dejaba de abrir Campo sin que nadie lo
--      borrara. Ahora no caduca: dura hasta que se genera otro o se da de baja
--      al encargado, que son las dos formas de retirarlo a proposito.
--   2. `umbral_chofer` y `plus_chofer` los sembro 0019 y no habia pantalla que
--      los tocara. `set_tarifas` los admite ahora, que es lo que usa Central.
--
-- Los temporales ya dejaron de borrarse cada noche en 0019 (seccion 7). Aqui no
-- se toca: siguen hasta que la purga de 60 dias se los lleva.

-- ============================================================================
-- 1 · El PIN no caduca
-- ============================================================================
--
-- `'infinity'` en vez de quitar la columna o las comprobaciones: `verificar_pin`
-- y `pines_activos()` filtran por `expira_at > now()` y siguen valiendo tal
-- cual. Si algun dia vuelve a hacer falta caducidad, es un UPDATE.

alter table pines_encargado alter column expira_at set default 'infinity'::timestamptz;

-- Los que ya estan puestos, incluidos los que caducaron solos: vuelven a valer.
update pines_encargado set expira_at = 'infinity'::timestamptz
where activo and expira_at <> 'infinity'::timestamptz;

comment on column pines_encargado.expira_at is
  'Desde 0021 nace a infinity: el PIN no caduca. Se retira poniendo activo=false (generar otro, o dar de baja al encargado).';

-- ============================================================================
-- 2 · El umbral y el plus del chofer, editables
-- ============================================================================
--
-- La regla, recordatorio de 0019: quien cobre MENOS de `umbral_chofer` €/h se
-- lleva `plus_chofer` € el dia que conduce. El plus se congela en la jornada al
-- registrarla, asi que cambiar estos numeros no reescribe lo de ayer.
--
-- Se aceptan >= 0: `plus_chofer = 0` es la forma de apagar la regla sin
-- migracion. `tarifa_chofer` sigue sin uso desde 0019.

-- Cambia la firma (dos parametros mas), asi que hay que tirar la vieja.
drop function if exists set_tarifas(numeric, numeric);

create or replace function set_tarifas(
  p_chofer   numeric default null,
  p_temporal numeric default null,
  p_umbral   numeric default null,
  p_plus     numeric default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org uuid := mi_org();
begin
  if not es_admin() then raise exception 'Solo un administrador puede cambiar las tarifas'; end if;
  if v_org is null then raise exception 'Sesion sin organizacion'; end if;
  if p_chofer   is not null and p_chofer   <= 0 then
    raise exception 'La tarifa de chofer tiene que ser mayor que 0';
  end if;
  if p_temporal is not null and p_temporal <= 0 then
    raise exception 'La tarifa de temporales tiene que ser mayor que 0';
  end if;
  if p_umbral is not null and p_umbral < 0 then
    raise exception 'El umbral de chofer no puede ser negativo';
  end if;
  if p_plus is not null and p_plus < 0 then
    raise exception 'El plus de chofer no puede ser negativo';
  end if;

  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal, umbral_chofer, plus_chofer)
  values (v_org, coalesce(p_chofer, 10.00), coalesce(p_temporal, 8.00),
                 coalesce(p_umbral, 7.00),  coalesce(p_plus, 6.00))
  on conflict (org_id) do update set
    tarifa_chofer   = coalesce(p_chofer,   ajustes.tarifa_chofer),
    tarifa_temporal = coalesce(p_temporal, ajustes.tarifa_temporal),
    umbral_chofer   = coalesce(p_umbral,   ajustes.umbral_chofer),
    plus_chofer     = coalesce(p_plus,     ajustes.plus_chofer),
    actualizado_at  = now();

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'tarifas.cambiadas', 'ajustes', v_org,
          jsonb_build_object('chofer', p_chofer, 'temporal', p_temporal,
                             'umbral', p_umbral, 'plus', p_plus));
end $function$;

grant execute on function set_tarifas(numeric, numeric, numeric, numeric) to anon, authenticated, service_role;

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- 0022_temporales_ocupan_plaza.sql
-- ─────────────────────────────────────────────────────────────

-- ============================================================================
-- 0022 · El temporal ocupa plaza, y la furgoneta cobra por ella
-- ============================================================================
--
-- Hasta ahora la furgoneta facturaba `tarifa_plaza x jornadas`: los temporales
-- iban a bordo pero no contaban para nadie. Ocupan sitio como cualquiera, asi
-- que ocupan plaza y se pagan.
--
--   1. `enviar_parte` cuenta jornadas + temporales al escribir las plazas.
--   2. Un trigger recuenta cuando se agrega o se borra un temporal, que es
--      como Central corrige un error. El borrado se hace con un DELETE directo
--      desde el navegador, sin pasar por ninguna funcion, asi que el recuento
--      tiene que vivir en la tabla — la misma enfermedad que 0019 curo para
--      las jornadas.
--   3. `borrar_jornadas` recontaba solo jornadas: borrar a un empleado se
--      llevaba por delante las plazas de los temporales del mismo parte.
--   4. Los partes ya enviados y sin pagar se recalculan al final.
--
-- Lo que NO cambia: el limite de plazas de la furgoneta se sigue comprobando
-- contra el equipo en nomina. `plazas_totales` es informativo — lo que importa
-- es el coste por plaza, no si caben ocho o once.
-- Tampoco cambia lo del temporal: la app sigue sin pagarle a el. Lo que se
-- paga es el asiento, y el asiento es de la furgoneta.

-- ============================================================================
-- 1 · enviar_parte: las plazas son el equipo entero
-- ============================================================================

create or replace function enviar_parte(p_fecha date, p_vehiculo uuid, p_chofer uuid, p_jornadas jsonb, p_temporales jsonb default '[]'::jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org        uuid := mi_org();
  v_registra   uuid := mi_trabajador();
  v_parte      uuid;
  v_duenno     uuid;
  v_encargados uuid[];
  v_encargado  uuid;
  v_choferes   int;
  v_umbral     numeric(12,2);
  v_plus       numeric(12,2);
  v_tarifa_tm  numeric(12,2);
  v_tarifa_pl  numeric(12,2);
  v_plazas     int;
  v_equipo     int;
  v_ocupadas   int;
  r            jsonb;
begin
  if v_org is null then
    raise exception 'Sesion sin organizacion';
  end if;
  if p_fecha > hoy_local() then
    raise exception 'No se puede registrar un parte con fecha futura';
  end if;
  if p_chofer is null then
    raise exception 'Falta asignar un chofer';
  end if;

  select id, registrado_por into v_parte, v_duenno from partes
  where org_id = v_org and fecha = p_fecha and vehiculo_id = p_vehiculo and enviado_at is not null;

  if v_parte is not null and not es_admin() then
    if v_duenno is distinct from v_registra then
      raise exception 'Esa furgoneta ya la registro otra persona el %', p_fecha;
    end if;
    raise exception 'Ya registraste esa furgoneta el %. El parte no se rehace: para rellenar horas o destajo que sigan en cero, entra a acompletar la jornada.', p_fecha;
  end if;

  select umbral_chofer, plus_chofer, tarifa_temporal
    into v_umbral, v_plus, v_tarifa_tm
  from ajustes where org_id = v_org;

  select plazas_totales, tarifa_plaza into v_plazas, v_tarifa_pl
  from vehiculos where id = p_vehiculo and org_id = v_org and activo;
  if v_plazas is null then
    raise exception 'Vehiculo no disponible';
  end if;

  -- El limite se mide contra el equipo en nomina, no contra el equipo entero:
  -- los temporales van y vienen y no van a bloquear un parte por un asiento.
  v_equipo := jsonb_array_length(p_jornadas);
  if v_equipo = 0 then
    raise exception 'El parte no lleva a nadie';
  end if;
  if v_equipo > v_plazas then
    raise exception 'El equipo (%) supera las plazas de la furgoneta (%)', v_equipo, v_plazas;
  end if;

  select count(*) into v_choferes
  from jsonb_array_elements(p_jornadas) e where (e->>'rol') = 'chofer';
  if v_choferes <> 1 then
    raise exception 'Una furgoneta lleva exactamente un chofer, y este parte lleva %', v_choferes;
  end if;
  if not exists (
    select 1 from jsonb_array_elements(p_jornadas) e
    where (e->>'rol') = 'chofer' and (e->>'trabajador_id')::uuid = p_chofer
  ) then
    raise exception 'El chofer del parte no coincide con el marcado en el equipo';
  end if;

  select array_agg((e->>'trabajador_id')::uuid) into v_encargados
  from jsonb_array_elements(p_jornadas) e
  where coalesce((e->>'es_encargado')::boolean, false);
  if coalesce(array_length(v_encargados, 1), 0) > 1 then
    raise exception 'Solo puede ir un encargado por furgoneta, y este parte lleva %',
      array_length(v_encargados, 1);
  end if;
  v_encargado := v_encargados[1];

  for r in select * from jsonb_array_elements(p_jornadas) loop
    if coalesce((r->>'horas')::numeric, 0) < 0 or coalesce((r->>'destajo')::numeric, 0) < 0 then
      raise exception 'Ni las horas ni el destajo pueden ser negativos';
    end if;
    if coalesce((r->>'horas')::numeric, 0) <= 0 and coalesce((r->>'destajo')::numeric, 0) <= 0 then
      raise exception 'Hay alguien en el parte sin horas ni destajo: quitalo o ponle lo que le toca';
    end if;
  end loop;

  insert into partes (org_id, fecha, vehiculo_id, encargado_id, registrado_por, chofer_id, enviado_at, creado_por)
  values (v_org, p_fecha, p_vehiculo, v_encargado, v_registra, p_chofer, now(), auth.uid())
  on conflict (org_id, fecha, vehiculo_id) where vehiculo_id is not null
  do update set enviado_at = now(),
                chofer_id  = excluded.chofer_id,
                encargado_id = excluded.encargado_id,
                registrado_por = coalesce(excluded.registrado_por, partes.registrado_por)
  returning id into v_parte;

  delete from jornadas   where parte_id = v_parte and pago_id is null;
  delete from temporales where parte_id = v_parte;

  for r in select * from jsonb_array_elements(p_jornadas) loop
    insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo,
                          tarifa_hora, plus_chofer, origen)
    select
      v_org, v_parte, (r->>'trabajador_id')::uuid,
      coalesce((r->>'rol')::rol_en_parte, 'pasajero'),
      coalesce((r->>'horas')::numeric, 0),
      coalesce((r->>'destajo')::numeric, 0),
      -- La tarifa por hora ya no se toca por conducir.
      t.tarifa_hora,
      -- El plus, congelado: solo para quien no llega al umbral.
      case when (r->>'rol') = 'chofer' and t.tarifa_hora < v_umbral then v_plus else 0 end,
      'campo'
    from trabajadores t
    where t.id = (r->>'trabajador_id')::uuid and t.org_id = v_org and t.activo
    on conflict (parte_id, trabajador_id) do nothing;
  end loop;

  for r in select * from jsonb_array_elements(p_temporales) loop
    if coalesce((r->>'horas')::numeric, 0) > 0 or coalesce((r->>'destajo')::numeric, 0) > 0 then
      insert into temporales (org_id, parte_id, nombre, horas, destajo, tarifa_hora)
      values (v_org, v_parte, r->>'nombre',
              coalesce((r->>'horas')::numeric, 0),
              coalesce((r->>'destajo')::numeric, 0),
              v_tarifa_tm);
    end if;
  end loop;

  -- Lo que se factura: quien iba dentro, en nomina o no. Se cuenta contra la
  -- tabla y no contra el jsonb porque los temporales sin horas ni destajo se
  -- descartan arriba, y un duplicado en jornadas lo descarta el `on conflict`.
  select (select count(*) from jornadas   j where j.parte_id = v_parte and not j.oculta)
       + (select count(*) from temporales t where t.parte_id = v_parte)
    into v_ocupadas;

  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, p_vehiculo, v_parte, p_fecha, v_ocupadas, v_tarifa_pl)
  on conflict (vehiculo_id, fecha) do update
    set plazas   = excluded.plazas,
        parte_id = excluded.parte_id
    where not plazas_vehiculo.editada_manual and plazas_vehiculo.pago_id is null;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, auth.uid(), 'parte.enviado', 'parte', v_parte,
          jsonb_build_object('fecha', p_fecha, 'vehiculo', p_vehiculo, 'equipo', v_equipo,
                             'plazas', v_ocupadas, 'encargado_a_bordo', v_encargado));

  return v_parte;
end $function$;

-- ============================================================================
-- 2 · Agregar o quitar un temporal recuenta el dia de esa furgoneta
-- ============================================================================
--
-- Se busca la fila por vehiculo+fecha, no por `parte_id`: las plazas que
-- Central escribe a mano pueden no tener parte detras. Y no se toca lo pagado
-- ni lo ajustado a mano, que es la guarda de siempre.

create or replace function recontar_plazas_del_parte()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_parte uuid := coalesce(new.parte_id, old.parte_id);
  v_quedan int;
begin
  select (select count(*) from jornadas   j where j.parte_id = v_parte and not j.oculta)
       + (select count(*) from temporales t where t.parte_id = v_parte)
    into v_quedan;

  if v_quedan = 0 then
    -- `plazas` tiene un check de > 0 desde 0013: un dia a cero no se escribe,
    -- se borra. Es la misma regla que `borrar_jornadas` — un dia sin nadie
    -- dentro no es un dia de cero euros, es que la furgoneta no salio.
    delete from plazas_vehiculo pv
     using partes p
     where p.id = v_parte
       and pv.vehiculo_id = p.vehiculo_id
       and pv.fecha       = p.fecha
       and pv.pago_id is null
       and not pv.editada_manual;
  else
    update plazas_vehiculo pv
       set plazas = v_quedan
      from partes p
     where p.id = v_parte
       and pv.vehiculo_id = p.vehiculo_id
       and pv.fecha       = p.fecha
       and pv.pago_id is null
       and not pv.editada_manual;
  end if;
  return null;
end $function$;

create or replace trigger trg_recontar_plazas
  after insert or delete on temporales
  for each row execute function recontar_plazas_del_parte();

-- ============================================================================
-- 3 · borrar_jornadas: al recontar, los temporales siguen a bordo
-- ============================================================================
--
-- Solo cambia `plazas = r.quedan` por `r.quedan + r.quedan_temp`. Sin esto,
-- borrar a un empleado del parte le quitaba a la furgoneta tambien las plazas
-- de los temporales, que ahi siguen.

create or replace function borrar_jornadas(p_ids uuid[])
 returns table (borradas int, ocultadas int)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_org     uuid := mi_org();
  v_partes  uuid[];
  v_borr    int := 0;
  v_ocul    int := 0;
  r         record;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede borrar jornadas';
  end if;
  if p_ids is null or array_length(p_ids, 1) is null then
    raise exception 'No hay nada que borrar';
  end if;

  -- Los partes tocados, para recontar despues.
  select array_agg(distinct parte_id) into v_partes
  from jornadas where id = any(p_ids) and org_id = v_org;

  -- Pagada: se oculta. La fila se queda respaldando su pago.
  update jornadas set oculta = true
   where id = any(p_ids) and org_id = v_org and pago_id is not null and not oculta;
  get diagnostics v_ocul = row_count;

  -- Sin pagar: fuera de verdad.
  delete from jornadas
   where id = any(p_ids) and org_id = v_org and pago_id is null;
  get diagnostics v_borr = row_count;

  -- El dia de cada furgoneta afectada vuelve a valer lo que lleve encima.
  for r in
    select p.id as parte_id, p.vehiculo_id, p.fecha,
           (select count(*) from jornadas j
              where j.parte_id = p.id and not j.oculta)  as quedan,
           (select count(*) from jornadas j
              where j.parte_id = p.id)                   as quedan_total,
           (select count(*) from temporales t
              where t.parte_id = p.id)                   as quedan_temp
    from partes p
    where p.id = any(v_partes) and p.vehiculo_id is not null
  loop
    if r.quedan = 0 then
      -- Un dia sin nadie en nomina a bordo no es un dia de cero euros: es que
      -- no salio. Los temporales que queden sueltos no sostienen el dia solos.
      delete from plazas_vehiculo
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;

      -- Y si no queda NADA (ni jornadas ocultas respaldando un pago, ni
      -- temporales), el parte tampoco pinta nada: se va, y el encargado
      -- puede volver a mandar esa furgoneta ese dia.
      if r.quedan_total = 0 and r.quedan_temp = 0 then
        delete from partes where id = r.parte_id and org_id = v_org;
      end if;
    else
      update plazas_vehiculo
         set plazas = r.quedan + r.quedan_temp
       where vehiculo_id = r.vehiculo_id and fecha = r.fecha
         and pago_id is null and not editada_manual;
    end if;
  end loop;

  insert into auditoria (org_id, user_id, accion, entidad, detalle)
  values (v_org, auth.uid(), 'jornadas.borradas', 'jornada',
          jsonb_build_object('borradas', v_borr, 'ocultadas', v_ocul, 'ids', p_ids));

  return query select v_borr, v_ocul;
end $function$;

-- ============================================================================
-- 4 · Los partes ya enviados
-- ============================================================================
--
-- Todavia no se ha pagado ninguna furgoneta con la regla nueva, asi que lo
-- pendiente se corrige para que ensene el importe real. Lo liquidado
-- (`pago_id`) y lo que Central ajusto a mano se quedan como estan: uno porque
-- ya es historia y lo prohibe `proteger_liquidado`, el otro porque alguien
-- decidio ese numero a proposito.

update plazas_vehiculo pv
   set plazas = (select count(*) from jornadas   j where j.parte_id = p.id and not j.oculta)
              + (select count(*) from temporales t where t.parte_id = p.id)
  from partes p
 where p.vehiculo_id = pv.vehiculo_id
   and p.fecha       = pv.fecha
   and pv.pago_id is null
   and not pv.editada_manual
   and exists (select 1 from temporales t where t.parte_id = p.id);

notify pgrst, 'reload schema';


-- ─────────────────────────────────────────────────────────────
-- Comprobación final: todo debe salir OK.
-- ─────────────────────────────────────────────────────────────

-- Pega esto en el SQL Editor de Supabase. No cambia nada: solo dice si las
-- migraciones 0008 a 0015 estan puestas. Todo debe salir 'OK'.
select '0008 · set_tarifas existe' as comprobacion,
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'set_tarifas')
            then 'OK' else 'FALTA' end as estado
union all
select '0008 · verificar_pin limpia los fallos',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'verificar_pin') like '%delete from intentos_pin%'
            then 'OK' else 'FALTA' end
union all
select '0009 · las 3 vistas con security_invoker',
       case when (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
                  where n.nspname = 'public' and c.relkind = 'v'
                    and c.relname in ('v_jornadas_detalle','v_saldo_trabajador','v_saldo_vehiculo')
                    and array_to_string(c.reloptions, ',') like '%security_invoker=%on%') = 3
            then 'OK' else 'FALTA' end
union all
select '0009 · los 3 disparadores de lo liquidado',
       case when (select count(*) from pg_trigger
                  where tgname = 'trg_proteger_liquidado' and not tgisinternal) = 3
            then 'OK' else 'FALTA' end
union all
select '0010 · verificar_pin cerrada a anon',
       case when has_function_privilege('anon', 'public.verificar_pin(text,text)', 'execute')
            then 'FALTA' else 'OK' end
union all
select '0010 · verificar_pin cerrada a authenticated',
       case when has_function_privilege('authenticated', 'public.verificar_pin(text,text)', 'execute')
            then 'FALTA' else 'OK' end
union all
select '0010 · verificar_pin abierta a service_role',
       case when has_function_privilege('service_role', 'public.verificar_pin(text,text)', 'execute')
            then 'OK' else 'ROTO: la Edge Function no podra entrar' end
union all
select '0011 · hoy_local existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'hoy_local')
            then 'OK' else 'FALTA' end
union all
-- La sonda de 0011 buscaba el texto 'cerro a medianoche' dentro de
-- `enviar_parte`. 0016 cambio ese mensaje y la reescribio entera, asi que la
-- sonda daba FALTA sobre una base perfectamente al dia. Lo que comprobaba lo
-- comprueba ahora la fila '0016 · un parte enviado no se rehace desde campo'.
-- 0019 sustituyo la regla de 0011: conducir ya no sube la tarifa por hora, da
-- un plus fijo a quien no llega al umbral. Lo ya registrado con la regla vieja
-- conserva su tarifa congelada y no se toca.
select '0019 · conducir da un plus, no cambia la tarifa',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%v_umbral then v_plus%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0019_horas_central_plus_chofer.sql' end
union all
select '0019 · la vista suma lo que añade Central y el plus',
       case when (select pg_get_viewdef('v_jornadas_detalle'::regclass)) like '%horas_central%'
             and (select pg_get_viewdef('v_jornadas_detalle'::regclass)) like '%plus_chofer%'
            then 'OK' else 'ROTO: la nomina no cuenta lo de Central ni el plus' end
union all
select '0020 · borrar_jornadas libera el parte vacio',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'borrar_jornadas') like '%delete from partes%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0020_parte_liberado_y_pin_visible.sql' end
union all
select '0020 · Central ve el PIN entero',
       case when exists (select 1 from information_schema.columns
                         where table_schema = 'public' and table_name = 'pines_encargado'
                           and column_name = 'pin_claro')
             and (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'pines_activos') like '%pin_claro%'
            then 'OK' else 'FALTA: vuelve a pasar 0020_parte_liberado_y_pin_visible.sql' end
union all
select '0019 · borrar_jornadas y estado_jornada existen',
       case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public'
                    and p.proname in ('borrar_jornadas', 'estado_jornada')) = 2
            then 'OK' else 'FALTA' end
union all
select '0012 · los punteros del candado de ciclos',
       case when (select count(*) from information_schema.columns
                  where table_schema = 'public' and table_name = 'ajustes'
                    and column_name in ('ultimo_ciclo_q_cerrado','ultimo_ciclo_m_cerrado')) = 2
            then 'OK' else 'FALTA' end
union all
select '0012 · confirmar_ciclo existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'confirmar_ciclo')
            then 'OK' else 'FALTA' end
union all
select '0012 · liquidar_trabajador liquida por rango',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'liquidar_trabajador') like '%between v_ini and v_fin%'
            then 'OK' else 'ROTO: barre todo lo pendiente y la etiqueta miente' end
union all
select '0012 · la baja liquida antes de desactivar',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'dar_baja_trabajador') like '%liquidar_trabajador%'
            then 'OK' else 'ROTO: la deuda pendiente se esconde al dar de baja' end
union all
select '0012 · el cambio de periodicidad se difiere',
       case when exists (select 1 from pg_trigger
                         where tgname = 'trg_diferir_cambio_periodicidad' and not tgisinternal)
            then 'OK' else 'FALTA' end
union all
-- Ojo con el caso vacio: la primera version preguntaba `not exists (... from
-- ajustes where puntero is null)`, y sobre una tabla `ajustes` SIN FILAS eso es
-- cierto, o sea 'OK'. Una organizacion sin fila de ajustes pasaba la revision
-- con la nomina anclada en el dia en que se mirase la pantalla.
select '0012 · todas las organizaciones con el candado sembrado',
       case when not exists (select 1 from organizaciones) then 'OK'
            when exists (select 1 from organizaciones o
                         where not exists (select 1 from ajustes a where a.org_id = o.id))
              then 'FALTA: hay una organizacion sin fila en ajustes, mira reparar-despliegue.sql'
            when exists (select 1 from ajustes
                         where ultimo_ciclo_q_cerrado is null or ultimo_ciclo_m_cerrado is null)
              then 'FALTA: puntero de ciclo sin sembrar'
            else 'OK' end
union all
select '0013 · una jornada tiene que valer algo',
       case when exists (select 1 from pg_constraint where conname = 'jornadas_algo_que_pagar')
            then 'OK' else 'FALTA' end
union all
select '0013 · un dia de furgoneta lleva entre 1 y 99 plazas',
       case when exists (select 1 from pg_constraint where conname = 'plazas_vehiculo_plazas_rango')
            then 'OK' else 'FALTA' end
union all
select '0013 · dia_corte_mensual retirado',
       case when not exists (select 1 from information_schema.columns
                             where table_schema = 'public' and table_name = 'ajustes'
                               and column_name = 'dia_corte_mensual')
            then 'OK' else 'FALTA' end
union all
select '0013 · purga y borrado de temporales existen',
       case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public'
                    and p.proname in ('purgar_liquidados', 'borrar_temporales_pasados')) = 2
            then 'OK' else 'FALTA' end
union all
-- `cron.job` se resuelve al ANALIZAR la consulta, no al ejecutarla, asi que
-- nombrarla directamente rompe el script entero donde no este pg_cron. Con
-- query_to_xml la consulta es una cadena y solo se mira si hace falta.
-- Desde 0019 la tarea nocturna es UNA: `estajos-purga`. La de temporales se
-- desprogramo a proposito — ya no se borran cada noche, duran los 60 dias.
select '0019 · la tarea nocturna de purga programada',
       case when not exists (select 1 from pg_extension where extname = 'pg_cron')
              then 'SIN pg_cron: activalo en Database -> Extensions y vuelve a pasar 0013'
            when (xpath('/row/c/text()',
                  query_to_xml('select count(*) as c from cron.job where jobname = ''estajos-purga''',
                               false, true, '')))[1]::text::int = 1
              then 'OK'
            else 'FALTA: vuelve a pasar 0013 con pg_cron ya activo' end
union all
select '0019 · los temporales ya no se borran cada noche',
       case when not exists (select 1 from pg_extension where extname = 'pg_cron')
              then 'OK'
            when (xpath('/row/c/text()',
                  query_to_xml('select count(*) as c from cron.job where jobname = ''estajos-temporales''',
                               false, true, '')))[1]::text::int = 0
              then 'OK'
            else 'FALTA: sigue programada, vuelve a pasar 0019' end
union all
select '0013 · el sobrante de adelantos no se pierde',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'liquidar_trabajador') like '%Sobrante de adelantos%'
            then 'OK' else 'ROTO: un neto negativo borra la deuda' end
union all
select '0014 · la contraseña de panico esta puesta',
       case when not exists (select 1 from ajustes where panico_hash is null)
            then 'OK' else 'FALTA: alguna organizacion sin contraseña' end
union all
select '0014 · activar_panico cerrada a anon',
       case when has_function_privilege('anon', 'public.activar_panico(text)', 'execute')
            then 'FALTA' else 'OK' end
union all
-- El corte tiene que alcanzar al pseudo-rol PUBLIC: Postgres le concede USAGE
-- del esquema y EXECUTE de las funciones por defecto, asi que quitarselo solo a
-- anon y authenticated NO les quita nada. La primera version de 0014 no lo
-- hacia: el boton parecia funcionar y no cortaba.
select '0014 · el corte alcanza a PUBLIC',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'activar_panico')
                 like '%revoke usage on schema public from public%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0014_panico.sql, el corte no corta' end
union all
-- Igual para 0012: la primera version no sembraba el candado al crear la
-- organizacion, y el ciclo vigente avanzaba solo al llegar a cero.
select '0012 · crear_organizacion siembra el candado',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'crear_organizacion')
                 like '%ultimo_ciclo_q_cerrado%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0012_ciclos.sql' end
union all
-- La sonda del corte se lanza SIN sesion, asi que corre como `anon`. Si esta
-- fila falla, la pantalla de login se queda en el logo con la base intacta.
select '0014 · anon puede llamar a hoy_local (sonda del corte)',
       case when has_function_privilege('anon', 'public.hoy_local()', 'execute')
            then 'OK' else 'ROTO: la pantalla de login se quedara bloqueada' end
union all
-- 0015: el quincenal paga siempre 14 dias (bloques rodantes). Si esta fila
-- falla, el bloque 1-14 sigue tragandose los dias 29, 30 y 31 y paga 17.
select '0015 · el quincenal paga siempre 14 dias',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'periodo_inicio') like '%ancla_quincena%'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0015_correcciones.sql' end
union all
-- 0018: el mensual es el mes natural completo y se paga el 1 del siguiente.
-- (0015 lo cortaba el penultimo dia; esa regla ya no vale.)
select '0018 · el mensual es el mes completo',
       case when periodo_fin('2026-03-20', 'mensual') = '2026-03-31'
             and periodo_inicio('2026-03-31', 'mensual') = '2026-03-01'
            then 'OK' else 'DESACTUALIZADA: vuelve a pasar 0018_mes_natural_y_ancla.sql' end
union all
select '0015 · las tarifas no admiten 0 ni negativos',
       case when (select count(*) from pg_constraint
                  where conname in ('vehiculos_tarifa_positiva','trabajadores_tarifa_positiva',
                                    'ajustes_tarifas_positivas')) = 3
            then 'OK' else 'FALTA' end
union all
select '0015 · el adelanto no entra en un ciclo cerrado',
       case when exists (select 1 from pg_trigger
                         where tgname = 'trg_adelanto_ciclo_abierto' and not tgisinternal)
            then 'OK' else 'FALTA' end
union all
-- Informativa, no es un fallo: las filas con tarifa 0 anteriores a 0015 siguen
-- ahi (el check entro como NOT VALID para no romper el despliegue). Mientras
-- haya, esas fichas no se pueden guardar sin ponerles tarifa.
select '0015 · tarifas a 0 heredadas',
       case when (select count(*) from vehiculos where tarifa_plaza <= 0)
               + (select count(*) from trabajadores where tarifa_hora <= 0 and activo) = 0
            then 'OK'
            else 'REVISAR: hay fichas con tarifa 0, mira BACKEND/scripts/reparar-despliegue.sql' end
union all
select '0016 · completar_jornada existe',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'completar_jornada')
            then 'OK' else 'FALTA' end
union all
-- Si esta fila falla, el parte de una furgoneta se puede volver a registrar
-- encima del que ya habia, borrando las jornadas del dia.
select '0016 · un parte enviado no se rehace desde campo',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%no se rehace%'
            then 'OK' else 'FALTA: vuelve a pasar 0016_acompletar_jornada.sql' end
union all
select '0016 · el encargado no edita jornadas por su cuenta',
       case when not exists (select 1 from pg_policies
                             where schemaname = 'public' and tablename = 'jornadas'
                               and policyname = 'jornadas_encargado')
            then 'OK' else 'FALTA' end
union all
select '0017 · partes.registrado_por existe',
       case when exists (select 1 from information_schema.columns
                         where table_schema = 'public' and table_name = 'partes'
                           and column_name = 'registrado_por')
            then 'OK' else 'FALTA' end
union all
-- Si esta fila falla, el encargado del parte lo sigue poniendo la sesion del
-- PIN y el interruptor de la pantalla no se guarda en ningun sitio.
select '0017 · el encargado a bordo se marca a mano',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%es_encargado%'
            then 'OK' else 'FALTA: vuelve a pasar 0017_encargado_a_bordo.sql' end
union all
-- Todo parte de furgoneta tiene que saber de quien es, o su encargado no
-- podra acompletarlo nunca.
select '0017 · ningun parte de furgoneta sin dueño',
       case when not exists (select 1 from partes
                             where vehiculo_id is not null and enviado_at is not null
                               and registrado_por is null)
            then 'OK' else 'REVISAR: hay partes sin registrado_por' end
union all
-- 0021: el PIN ya no caduca a los 30 dias. Si esta fila falla, los PINes que
-- se generen a partir de ahora se apagaran solos al mes.
select '0021 · los PINes no caducan',
       case when (select column_default from information_schema.columns
                  where table_schema = 'public' and table_name = 'pines_encargado'
                    and column_name = 'expira_at') like '%infinity%'
            then 'OK' else 'FALTA: vuelve a pasar 0021_pines_sin_caducidad_y_chofer_configurable.sql' end
union all
select '0021 · ningun PIN activo caducado',
       case when not exists (select 1 from pines_encargado where activo and expira_at <= now())
            then 'OK' else 'REVISAR: hay PINes activos ya caducados, vuelve a pasar 0021' end
union all
-- Si esta fila falla, la pantalla de chofer de Central guarda y no cambia nada.
select '0021 · set_tarifas admite umbral y plus',
       case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'public' and p.proname = 'set_tarifas'
                           and p.pronargs = 4)
            then 'OK' else 'FALTA: vuelve a pasar 0021_pines_sin_caducidad_y_chofer_configurable.sql' end
union all
-- 0022: si esta fila falla, la furgoneta vuelve a cobrar solo por la gente en
-- nomina y los temporales viajan gratis.
select '0022 · el temporal ocupa plaza',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%v_ocupadas%'
             and exists (select 1 from pg_trigger where tgname = 'trg_recontar_plazas' and not tgisinternal)
            then 'OK' else 'FALTA: vuelve a pasar 0022_temporales_ocupan_plaza.sql' end
union all
-- Si esto sale 'PANICO ACTIVO' es que el corte esta puesto: para volver a
-- abrir, BACKEND/scripts/restablecer-acceso.sql.
select '0014 · la aplicacion tiene acceso (no hay corte activo)',
       case when has_schema_privilege('authenticated', 'public', 'usage')
             and has_table_privilege('authenticated', 'trabajadores', 'select')
            then 'OK' else 'PANICO ACTIVO' end
order by 1;
