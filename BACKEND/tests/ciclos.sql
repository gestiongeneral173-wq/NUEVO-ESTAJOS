-- Las reglas de ciclo: bloques (0012 + 0015), candado global, arrastre y baja
-- con liquidacion. Si algo de esto se rompe, alguien cobra de menos o cobra un
-- ciclo que no le tocaba.

-- --- Limites de bloque ------------------------------------------------------
-- Quincenal: catorce dias SIEMPRE, encadenados. Sin organizacion en la sesion
-- la cadena se ancla en hoy (`ancla_quincena`), asi que los bloques son
-- [h, h+13], [h+14, h+27]... y hacia atras [h-14, h-1].
do $$
declare h date := hoy_local();
begin
  if periodo_inicio(h + 5,  'quincenal') <> h      then raise exception 'FALLO: h+5 es del bloque que empieza en h'; end if;
  if periodo_fin   (h + 5,  'quincenal') <> h + 13 then raise exception 'FALLO: el bloque quincenal dura 14 dias'; end if;
  if periodo_inicio(h + 20, 'quincenal') <> h + 14 then raise exception 'FALLO: h+20 es del bloque siguiente'; end if;
  if periodo_fin   (h + 20, 'quincenal') <> h + 27 then raise exception 'FALLO: el bloque siguiente cierra en h+27'; end if;

  -- Hacia atras: la division entera de Postgres trunca hacia cero, asi que sin
  -- floor el dia de ayer caeria en el bloque de hoy.
  if periodo_inicio(h - 1,  'quincenal') <> h - 14 then raise exception 'FALLO: ayer es del bloque anterior'; end if;
  if periodo_inicio(h - 14, 'quincenal') <> h - 14 then raise exception 'FALLO: el primer dia del bloque anterior es suyo'; end if;

  -- Lo que la regla prohibe: que un bloque pague mas de catorce dias. Se
  -- comprueba sobre dos meses seguidos, dia a dia, para pillar cualquier salto.
  for i in -60..60 loop
    if periodo_fin(h + i, 'quincenal') - periodo_inicio(h + i, 'quincenal') <> 13 then
      raise exception 'FALLO: el bloque de % paga % dias, no 14',
        h + i, periodo_fin(h + i, 'quincenal') - periodo_inicio(h + i, 'quincenal') + 1;
    end if;
    -- Y que no quede ningun hueco entre bloques.
    if periodo_inicio(periodo_fin(h + i, 'quincenal') + 1, 'quincenal')
       <> periodo_fin(h + i, 'quincenal') + 1 then
      raise exception 'FALLO: hay un hueco despues del bloque que cierra el %', periodo_fin(h + i, 'quincenal');
    end if;
  end loop;

  -- Encadenado.
  if siguiente_periodo(h, 'quincenal') <> h + 14 then raise exception 'FALLO: tras un bloque viene el de 14 dias despues'; end if;
  if periodo_anterior (h, 'quincenal') <> h - 14 then raise exception 'FALLO: el bloque anterior empieza 14 dias antes'; end if;
end $$;

-- Mensual (0018): el mes NATURAL COMPLETO. Del 1 al ultimo dia, se paga el 1
-- del mes siguiente. Ningun dia arrastra: cada uno cae en su propio mes.
do $$
begin
  -- Marzo tiene 31: acumula 1-31, se paga el 1 de abril.
  if periodo_inicio('2026-03-20', 'mensual') <> '2026-03-01' then raise exception 'FALLO: el bloque mensual empieza el 1'; end if;
  if periodo_fin   ('2026-03-20', 'mensual') <> '2026-03-31' then raise exception 'FALLO: un mes de 31 acaba el 31'; end if;

  -- El ultimo dia del mes ya NO arrastra: es un dia mas de su propio bloque.
  if periodo_inicio('2026-03-31', 'mensual') <> '2026-03-01' then raise exception 'FALLO: el 31 de marzo pertenece a marzo'; end if;
  if periodo_fin   ('2026-03-31', 'mensual') <> '2026-03-31' then raise exception 'FALLO: el bloque del 31 de marzo acaba el 31'; end if;

  -- Abril tiene 30: acumula 1-30, se paga el 1 de mayo.
  if periodo_inicio('2026-04-30', 'mensual') <> '2026-04-01' then raise exception 'FALLO: el 30 de abril pertenece a abril'; end if;
  if periodo_fin   ('2026-04-30', 'mensual') <> '2026-04-30' then raise exception 'FALLO: abril acaba el 30'; end if;

  -- Febrero de 28: acumula 1-28, se paga el 1 de marzo.
  if periodo_fin   ('2026-02-10', 'mensual') <> '2026-02-28' then raise exception 'FALLO: febrero de 28 acaba el 28'; end if;
  if periodo_inicio('2026-02-28', 'mensual') <> '2026-02-01' then raise exception 'FALLO: el 28 de febrero pertenece a febrero'; end if;

  -- El dia de pago cae fuera del bloque por construccion: el primer dia en que
  -- `hoy > periodo_fin` para marzo es el 1 de abril, que es lo que se pedia.
  if periodo_fin('2026-03-20', 'mensual') + 1 <> '2026-04-01' then raise exception 'FALLO: marzo deberia pagarse el 1 de abril'; end if;

  -- Encadenado: los bloques mensuales siguen empezando el dia 1.
  if siguiente_periodo('2026-03-01', 'mensual') <> '2026-04-01' then raise exception 'FALLO: tras un mensual viene el mes siguiente'; end if;
  if periodo_anterior ('2026-03-01', 'mensual') <> '2026-02-01' then raise exception 'FALLO: el mensual anterior es el mes de antes'; end if;
end $$;

-- --- Escenario -------------------------------------------------------------
begin;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at) values
  ('00000000-0000-0000-0000-000000000cc1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin-ciclos@test', now(), now());

insert into organizaciones (id, nombre) values ('00000000-0000-0000-0000-000000000cc0', 'Org Ciclos');
-- Candado sembrado en el bloque anterior al primero que se va a cobrar, para
-- que el ciclo vigente sea uno ya cerrado: el quincenal [h-28, h-15] y el
-- mensual, el mes pasado. El puntero es lo unico que ancla la cadena.
insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                     ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado) values
  ('00000000-0000-0000-0000-000000000cc0', 10.00, 8.00,
   hoy_local() - 42,
   periodo_anterior(date_trunc('month', hoy_local())::date, 'mensual'));

-- Dos quincenales: uno cobra a su hora, el otro arrastra de un ciclo anterior.
insert into trabajadores (id, org_id, nombre, apellido, tarifa_hora, payment_period) values
  ('00000000-0000-0000-0000-000000000cc2', '00000000-0000-0000-0000-000000000cc0', 'Al', 'Dia',      10.00, 'quincenal'),
  ('00000000-0000-0000-0000-000000000cc3', '00000000-0000-0000-0000-000000000cc0', 'Con', 'Arrastre', 10.00, 'quincenal');

insert into perfiles (user_id, org_id, rol, trabajador_id) values
  ('00000000-0000-0000-0000-000000000cc1', '00000000-0000-0000-0000-000000000cc0', 'admin', null);

commit;

-- Trabajo en dos bloques distintos, los dos ya cerrados: el vigente
-- [h-28, h-15] y el siguiente [h-14, h-1].
insert into partes (id, org_id, fecha, enviado_at) values
  ('00000000-0000-0000-0000-000000000cca', '00000000-0000-0000-0000-000000000cc0',
   hoy_local() - 26, now()),
  ('00000000-0000-0000-0000-000000000ccb', '00000000-0000-0000-0000-000000000cc0',
   hoy_local() - 12, now());

insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen) values
  -- "Con Arrastre" trabajo en el bloque viejo y en el siguiente.
  ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000cca', '00000000-0000-0000-0000-000000000cc3', 'pasajero', 8, 0, 10.00, 'central'),
  ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000ccb', '00000000-0000-0000-0000-000000000cc3', 'pasajero', 8, 0, 10.00, 'central'),
  -- "Al Dia" solo en el segundo bloque.
  ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000ccb', '00000000-0000-0000-0000-000000000cc2', 'pasajero', 8, 0, 10.00, 'central');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000cc1';

-- --- El ciclo vigente sale del puntero, no de la fecha de hoy ---------------
do $$
declare
  v_ini date;
  v_esp date := hoy_local() - 28;
begin
  v_ini := ciclo_vigente('quincenal');
  if v_ini is distinct from v_esp then
    raise exception 'FALLO: el ciclo vigente deberia ser el bloque viejo %, salio %', v_esp, v_ini;
  end if;
end $$;

-- --- No se puede confirmar un ciclo con gente sin liquidar ------------------
do $$
begin
  perform confirmar_ciclo('quincenal');
  raise exception 'FALLO: se confirmo un ciclo con lineas sin liquidar';
exception
  when others then
    if sqlerrm not like 'Quedan%sin liquidar%' then raise; end if;
end $$;

-- --- "Al Dia" no puede cobrar todavia: su trabajo es del ciclo siguiente ----
-- El candado es global: aunque el no deba nada del bloque viejo, el corte de
-- fecha sigue anclado ahi y su jornada del bloque siguiente queda fuera.
do $$
begin
  perform liquidar_trabajador('00000000-0000-0000-0000-000000000cc2');
  raise exception 'FALLO: se pudo cobrar trabajo de un ciclo posterior al vigente';
exception
  when others then
    if sqlerrm not like 'No hay nada pendiente%' then raise; end if;
end $$;

-- --- El pago del ciclo viejo solo recoge el ciclo viejo ---------------------
select liquidar_trabajador('00000000-0000-0000-0000-000000000cc3');

do $$
declare
  v_neto numeric; v_ini date; v_fin date;
  v_esp date := hoy_local() - 28;
begin
  select neto, periodo_inicio, periodo_fin into v_neto, v_ini, v_fin
  from pagos where trabajador_id = '00000000-0000-0000-0000-000000000cc3';
  if v_neto is distinct from 80.00 then
    raise exception 'FALLO: solo debia cobrar el bloque viejo (80.00), salio %', v_neto;
  end if;
  if v_ini <> v_esp or v_fin <> v_esp + 13 then
    raise exception 'FALLO: etiqueta esperada % — %, salio % — %', v_esp, v_esp + 13, v_ini, v_fin;
  end if;
end $$;

-- --- Ahora si avanza el ciclo ----------------------------------------------
do $$
declare
  v_nuevo date;
  v_esp   date := hoy_local() - 14;
begin
  v_nuevo := confirmar_ciclo('quincenal');
  if v_nuevo is distinct from v_esp then
    raise exception 'FALLO: tras confirmar, el vigente deberia ser %, salio %', v_esp, v_nuevo;
  end if;
end $$;

-- --- Y el arrastre etiqueta el rango real, no el del ciclo ------------------
-- "Con Arrastre" ya cobro el bloque viejo, asi que su pago del bloque nuevo
-- empieza donde toca. "Al Dia" no habia cobrado nada: su pago tiene que
-- ensancharse hacia atras hasta su fecha real mas antigua.
select liquidar_trabajador('00000000-0000-0000-0000-000000000cc2');

do $$
declare
  v_ini date; v_fin date;
  v_esp_ini date := hoy_local() - 14;
begin
  select periodo_inicio, periodo_fin into v_ini, v_fin
  from pagos where trabajador_id = '00000000-0000-0000-0000-000000000cc2';
  if v_ini <> v_esp_ini or v_fin <> v_esp_ini + 13 then
    raise exception 'FALLO: etiqueta esperada % — %, salio % — %', v_esp_ini, v_esp_ini + 13, v_ini, v_fin;
  end if;
end $$;

-- --- La lista de pago es solo quincenal ------------------------------------
do $$
begin
  perform generar_lista('empleado', 'mensual', 'Quien Reparte', array['00000000-0000-0000-0000-000000000cc2']::uuid[]);
  raise exception 'FALLO: se genero una lista de pago mensual';
exception
  when others then
    if sqlerrm not like '%solo existe para el ciclo quincenal%' then raise; end if;
end $$;

-- --- El cambio de periodicidad espera al proximo pago -----------------------
update trabajadores set payment_period = 'mensual'
where id = '00000000-0000-0000-0000-000000000cc2';

do $$
declare v_actual ciclo_pago; v_pend ciclo_pago;
begin
  select payment_period, payment_period_pendiente into v_actual, v_pend
  from trabajadores where id = '00000000-0000-0000-0000-000000000cc2';
  if v_actual <> 'quincenal' then
    raise exception 'FALLO: la periodicidad cambio a mitad de ciclo (salio %)', v_actual;
  end if;
  if v_pend is distinct from 'mensual' then
    raise exception 'FALLO: el cambio no quedo en espera (salio %)', v_pend;
  end if;
end $$;

-- --- La baja liquida lo pendiente en vez de esconderlo ----------------------
-- Antes solo ponia activo = false: lo que se le debiera desaparecia de todas
-- las pantallas sin haberse pagado.
insert into partes (id, org_id, fecha, enviado_at) values
  ('00000000-0000-0000-0000-000000000ccc', '00000000-0000-0000-0000-000000000cc0', current_date, now());
insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen) values
  ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000ccc',
   '00000000-0000-0000-0000-000000000cc3', 'pasajero', 4, 0, 10.00, 'central');

select dar_baja_trabajador('00000000-0000-0000-0000-000000000cc3');

do $$
declare v_pend int; v_activo boolean;
begin
  select count(*) into v_pend from jornadas
  where trabajador_id = '00000000-0000-0000-0000-000000000cc3' and pago_id is null;
  if v_pend <> 0 then
    raise exception 'FALLO: la baja dejo % jornadas pendientes e invisibles', v_pend;
  end if;

  select activo into v_activo from trabajadores where id = '00000000-0000-0000-0000-000000000cc3';
  if v_activo then raise exception 'FALLO: la baja no desactivo al trabajador'; end if;
end $$;

-- --- Una lista de un ciclo confirmado no se cancela, solo se oculta ---------
-- Devolver a pendiente algo de un ciclo ya cerrado lo haria reaparecer como
-- abierto y desharia el candado.
reset role;
insert into listas_pago (id, org_id, tipo, ciclo, periodo_inicio, periodo_fin, encargado, estado)
values ('00000000-0000-0000-0000-000000000cd1', '00000000-0000-0000-0000-000000000cc0',
        'empleado', 'quincenal',
        hoy_local() - 42, hoy_local() - 29,
        'Quien Reparte', 'pagada');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000cc1';

do $$
begin
  perform cancelar_lista('00000000-0000-0000-0000-000000000cd1');
  raise exception 'FALLO: se cancelo una lista de un ciclo ya confirmado';
exception
  when others then
    if sqlerrm not like '%ya esta confirmado%' then raise; end if;
end $$;

select ocultar_lista('00000000-0000-0000-0000-000000000cd1');

do $$
declare v_oculta boolean;
begin
  select oculta into v_oculta from listas_pago
  where id = '00000000-0000-0000-0000-000000000cd1';
  if not v_oculta then raise exception 'FALLO: ocultar_lista no la ocultó'; end if;
end $$;

-- --- La baja de una furgoneta tambien liquida -------------------------------
reset role;
insert into vehiculos (id, org_id, nombre, plazas_totales, tarifa_plaza)
values ('00000000-0000-0000-0000-000000000cf1', '00000000-0000-0000-0000-000000000cc0', 'Furgo Baja', 8, 5.00);
insert into plazas_vehiculo (org_id, vehiculo_id, fecha, plazas, tarifa_aplicada)
values ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000cf1',
        current_date, 4, 5.00);

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000cc1';

select dar_baja_vehiculo('00000000-0000-0000-0000-000000000cf1');

do $$
declare v_pend int; v_neto numeric;
begin
  select count(*) into v_pend from plazas_vehiculo
  where vehiculo_id = '00000000-0000-0000-0000-000000000cf1' and pago_id is null;
  if v_pend <> 0 then
    raise exception 'FALLO: la baja de la furgoneta dejo % dias sin liquidar', v_pend;
  end if;

  select neto into v_neto from pagos where vehiculo_id = '00000000-0000-0000-0000-000000000cf1';
  if v_neto is distinct from 20.00 then
    raise exception 'FALLO: la furgoneta debia cobrar 20.00 (4 plazas x 5.00), salio %', v_neto;
  end if;
end $$;

-- --- Un adelanto no se puede fechar en un ciclo ya cerrado (0015) ----------
-- El vigente es [h-14, h-1] tras confirmar el anterior, asi que h-20 cae en un
-- ciclo terminado.
do $$
begin
  insert into adelantos (org_id, trabajador_id, monto, fecha)
  values ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000cc2',
          25.00, hoy_local() - 20);
  raise exception 'FALLO: se acepto un adelanto en un ciclo ya cerrado';
exception
  when others then
    if sqlerrm not like '%ciclo ya esta cerrado%' then raise; end if;
end $$;

-- Y dentro del vigente si entra.
insert into adelantos (org_id, trabajador_id, monto, fecha)
values ('00000000-0000-0000-0000-000000000cc0', '00000000-0000-0000-0000-000000000cc2',
        25.00, hoy_local() - 5);

-- --- Las tarifas no pueden ser 0 ni negativas (0015) -----------------------
do $$
begin
  update trabajadores set tarifa_hora = 0 where id = '00000000-0000-0000-0000-000000000cc2';
  raise exception 'FALLO: se guardo una tarifa por hora de 0';
exception
  when check_violation then null;
end $$;

do $$
begin
  perform set_tarifas(p_chofer => 0);
  raise exception 'FALLO: se guardo una tarifa de chofer de 0';
exception
  when others then
    if sqlerrm not like '%mayor que 0%' then raise; end if;
end $$;

reset role;

select 'PASS ciclos' as resultado;
