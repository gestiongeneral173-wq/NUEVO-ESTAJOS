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
