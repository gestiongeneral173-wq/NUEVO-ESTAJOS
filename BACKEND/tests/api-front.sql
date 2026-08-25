-- Recorre el camino que usa el front de verdad (ver FRONTEND/src/campo/useCampo.js
-- y FRONTEND/src/store/useEstajos.js): enviar_parte -> jornadas/plazas_vehiculo
-- -> liquidar_trabajador -> pagos. Si esto pasa, el contrato entre front y
-- base de datos sigue intacto.

begin;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'encargado@test', now(), now()),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'otro-encargado@test', now(), now()),
  ('00000000-0000-0000-0000-0000000000ad', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin@test', now(), now());

insert into organizaciones (id, nombre) values ('00000000-0000-0000-0000-0000000000f1', 'Org Test');
-- El candado se siembra igual que hace `crear_organizacion`: el ultimo ciclo
-- cerrado es el anterior al bloque del que se va a cobrar. Peon Uno es mensual
-- (el defecto de la tabla), asi que el bloque que va a cobrar es el mes pasado:
-- del 1 al ultimo dia del mes, pagado el 1 del mes siguiente (0018).
insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                     ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado) values
  ('00000000-0000-0000-0000-0000000000f1', 10.00, 8.00,
   hoy_local() - 42,
   periodo_anterior(periodo_anterior(date_trunc('month', hoy_local())::date, 'mensual'), 'mensual'));

insert into trabajadores (id, org_id, nombre, apellido, tarifa_hora, es_encargado) values
  ('00000000-0000-0000-0000-00000000e001', '00000000-0000-0000-0000-0000000000f1', 'Enc', 'Argado', 9.00, true),
  ('00000000-0000-0000-0000-00000000e002', '00000000-0000-0000-0000-0000000000f1', 'Peon', 'Uno', 9.00, false),
  ('00000000-0000-0000-0000-00000000e003', '00000000-0000-0000-0000-0000000000f1', 'Ana', 'Cara', 12.00, false),
  ('00000000-0000-0000-0000-00000000e004', '00000000-0000-0000-0000-0000000000f1', 'Otro', 'Encargado', 9.00, true),
  -- Cobra por debajo del umbral de 7,00: conducir le da el plus (0019).
  ('00000000-0000-0000-0000-00000000e005', '00000000-0000-0000-0000-0000000000f1', 'Barato', 'Peon', 6.00, false);

insert into vehiculos (id, org_id, nombre, plazas_totales, tarifa_plaza) values
  ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000f1', 'Furgo 1', 8, 5.00);

insert into perfiles (user_id, org_id, rol, trabajador_id) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000f1', 'encargado', '00000000-0000-0000-0000-00000000e001'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000f1', 'encargado', '00000000-0000-0000-0000-00000000e004'),
  ('00000000-0000-0000-0000-0000000000ad', '00000000-0000-0000-0000-0000000000f1', 'admin', null);

commit;

-- --- enviar_parte, como lo llama FRONTEND/src/campo/useCampo.js -----------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

-- Dia 5 del mes pasado: cae dentro del bloque mensual que se va a cobrar, que
-- ya cerro. Con fecha de hoy el ciclo estaria abierto y `liquidar_trabajador`
-- lo rechazaria, que es justo lo que se quiere que haga.
select enviar_parte(
  (date_trunc('month', current_date) - interval '1 month')::date + 4,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e001'::uuid,
  '[
    {"trabajador_id": "00000000-0000-0000-0000-00000000e001", "rol": "chofer",   "horas": 8, "destajo": 0},
    {"trabajador_id": "00000000-0000-0000-0000-00000000e002", "rol": "pasajero", "horas": 8, "destajo": 5},
    {"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "pasajero", "horas": 8, "destajo": 0}
  ]'::jsonb
);

-- El parte de un dia ya cerrado no se reescribe desde campo: es por donde se
-- combinaban dos jornadas cuando el asistente cruzaba la medianoche (0011).
do $$
begin
  perform enviar_parte(
    (date_trunc('month', current_date) - interval '1 month')::date + 4,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e001'::uuid,
    '[{"trabajador_id": "00000000-0000-0000-0000-00000000e002", "rol": "pasajero", "horas": 1, "destajo": 0}]'::jsonb);
  raise exception 'FALLO: se pudo reescribir el parte de un dia ya cerrado';
exception
  when others then
    if sqlerrm not like '%no se rehace%' then raise; end if;
end $$;

-- --- completar_jornada (0016) ---------------------------------------------
-- El destajo diferido: Ana trabajo 8 h el dia 5 y el precio del destajo se
-- supo despues. Se rellena el cero SIN tocar las horas ni al resto del parte.
select completar_jornada(
  (date_trunc('month', current_date) - interval '1 month')::date + 4,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e003'::uuid,
  p_destajo => 12);

-- Lo que ya vale algo no se pisa: ni el destajo recien puesto, ni las horas.
do $$
begin
  perform completar_jornada(
    (date_trunc('month', current_date) - interval '1 month')::date + 4,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e003'::uuid,
    p_destajo => 99);
  raise exception 'FALLO: se pudo pisar un destajo que ya valia algo';
exception
  when others then
    if sqlerrm not like '%no se puede acompletar%' then raise; end if;
end $$;

do $$
begin
  perform completar_jornada(
    (date_trunc('month', current_date) - interval '1 month')::date + 4,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e003'::uuid,
    p_horas => 3);
  raise exception 'FALLO: se pudieron pisar unas horas que ya valian algo';
exception
  when others then
    if sqlerrm not like '%no se puede acompletar%' then raise; end if;
end $$;

reset role;

-- El parte es de quien lo registro: otro encargado de la misma organizacion
-- no lo acompleta, aunque lo vea.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';

do $$
begin
  perform completar_jornada(
    (date_trunc('month', current_date) - interval '1 month')::date + 4,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e002'::uuid,
    p_horas => 4);
  raise exception 'FALLO: un encargado acompleto el parte de otro';
exception
  when others then
    if sqlerrm not like '%lo registro otra persona%' then raise; end if;
end $$;

reset role;

do $$
declare v_horas numeric; v_destajo numeric;
begin
  select j.horas, j.destajo into v_horas, v_destajo
  from jornadas j join partes p on p.id = j.parte_id
  where j.trabajador_id = '00000000-0000-0000-0000-00000000e003'
    and p.fecha = (date_trunc('month', current_date) - interval '1 month')::date + 4;
  if v_destajo is distinct from 12.00 then
    raise exception 'FALLO: completar_jornada no puso el destajo (salio %)', v_destajo;
  end if;
  if v_horas is distinct from 8.00 then
    raise exception 'FALLO: completar_jornada toco las horas (salio %)', v_horas;
  end if;
end $$;

-- --- el encargado a bordo es un rol que se marca, no la sesion (0017) ------
--
-- El dia 6 lo registra el encargado e001, va a bordo Ana de chofer y NADIE de
-- encargado. El parte tiene que quedar sin encargado, pero con dueño.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

select enviar_parte(
  (date_trunc('month', current_date) - interval '1 month')::date + 6,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e003'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb
);

-- El dia 7: quien registra es e001 y el encargado a bordo es OTRO (e004).
select enviar_parte(
  (date_trunc('month', current_date) - interval '1 month')::date + 7,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e003'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0},
    {"trabajador_id": "00000000-0000-0000-0000-00000000e004", "rol": "pasajero", "horas": 8, "destajo": 0, "es_encargado": true}]'::jsonb
);

-- Dos encargados no caben.
do $$
begin
  perform enviar_parte(
    (date_trunc('month', current_date) - interval '1 month')::date + 8,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e003'::uuid,
    '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0, "es_encargado": true},
      {"trabajador_id": "00000000-0000-0000-0000-00000000e004", "rol": "pasajero", "horas": 8, "destajo": 0, "es_encargado": true}]'::jsonb);
  raise exception 'FALLO: se colaron dos encargados en la misma furgoneta';
exception
  when others then
    if sqlerrm not like '%Solo puede ir un encargado%' then raise; end if;
end $$;

-- Dos choferes tampoco.
do $$
begin
  perform enviar_parte(
    (date_trunc('month', current_date) - interval '1 month')::date + 8,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e003'::uuid,
    '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0},
      {"trabajador_id": "00000000-0000-0000-0000-00000000e004", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb);
  raise exception 'FALLO: se colaron dos choferes en la misma furgoneta';
exception
  when others then
    if sqlerrm not like '%exactamente un chofer%' then raise; end if;
end $$;

reset role;

do $$
declare v_enc uuid; v_reg uuid;
begin
  select encargado_id, registrado_por into v_enc, v_reg from partes
  where fecha = (date_trunc('month', current_date) - interval '1 month')::date + 6;
  if v_enc is not null then
    raise exception 'FALLO: el parte sin encargado a bordo salio con encargado %', v_enc;
  end if;
  if v_reg is distinct from '00000000-0000-0000-0000-00000000e001' then
    raise exception 'FALLO: registrado_por deberia ser quien envio el parte, salio %', v_reg;
  end if;

  select encargado_id, registrado_por into v_enc, v_reg from partes
  where fecha = (date_trunc('month', current_date) - interval '1 month')::date + 7;
  if v_enc is distinct from '00000000-0000-0000-0000-00000000e004' then
    raise exception 'FALLO: el encargado a bordo deberia ser e004, salio %', v_enc;
  end if;
  if v_reg is distinct from '00000000-0000-0000-0000-00000000e001' then
    raise exception 'FALLO: la insignia de encargado se llevo la propiedad del parte';
  end if;
end $$;

-- El dueño sigue siendo quien registro, aunque el encargado a bordo sea otro:
-- e004 lleva la insignia del dia 7 y NO puede acompletarlo.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';

do $$
begin
  perform completar_jornada(
    (date_trunc('month', current_date) - interval '1 month')::date + 7,
    '00000000-0000-0000-0000-00000000c001'::uuid,
    '00000000-0000-0000-0000-00000000e004'::uuid,
    p_destajo => 30);
  raise exception 'FALLO: el encargado a bordo acompleto un parte que no registro';
exception
  when others then
    if sqlerrm not like '%lo registro otra persona%' then raise; end if;
end $$;

reset role;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

select completar_jornada(
  (date_trunc('month', current_date) - interval '1 month')::date + 7,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e004'::uuid,
  p_destajo => 30);

reset role;

do $$
declare
  v_horas_chofer numeric;
  v_tarifa_chofer numeric;
  v_plazas int;
begin
  select horas, tarifa_hora into v_horas_chofer, v_tarifa_chofer
  from jornadas where trabajador_id = '00000000-0000-0000-0000-00000000e001';
  if v_horas_chofer is null then raise exception 'FALLO: enviar_parte no creo la jornada del chofer'; end if;
  -- 0019: conducir ya NO toca la tarifa por hora. Enc Argado cobra 9,00 y por
  -- encima del umbral (7,00) no hay plus: ese dia cobra exactamente lo suyo.
  if v_tarifa_chofer <> 9.00 then
    raise exception 'FALLO: conducir le cambio la tarifa al chofer (salio %)', v_tarifa_chofer;
  end if;

  select plazas into v_plazas from plazas_vehiculo where vehiculo_id = '00000000-0000-0000-0000-00000000c001';
  if v_plazas <> 3 then
    raise exception 'FALLO: plazas_vehiculo deberia llevar 3 (equipo de 3), salio %', v_plazas;
  end if;
end $$;

-- --- conducir da un plus, no cambia la tarifa (0019) ---------------------
-- Ana cobra 12,00, muy por encima del umbral de 7,00: conduce y cobra lo suyo,
-- sin plus y sin que nadie le toque la tarifa.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

select enviar_parte(
  (date_trunc('month', current_date) - interval '1 month')::date + 5,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e003'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb
);

reset role;

do $$
declare v_tarifa numeric;
begin
  select j.tarifa_hora into v_tarifa
  from jornadas j
  where j.trabajador_id = '00000000-0000-0000-0000-00000000e003' and j.rol = 'chofer';
  if v_tarifa is distinct from 12.00 then
    raise exception 'FALLO: conducir le cambio la tarifa a Ana de 12.00 a %', v_tarifa;
  end if;
end $$;

-- El que si se lleva el plus: Barato Peon cobra 6,00, por debajo del umbral.
-- Su dia vale 8 h x 6,00 = 48,00 mas 6,00 de plus = 54,00.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

select enviar_parte(
  (date_trunc('month', current_date) - interval '1 month')::date + 9,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e005'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e005", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb
);

reset role;

do $$
declare v_tarifa numeric; v_plus numeric; v_total numeric;
begin
  select j.tarifa_hora, j.plus_chofer into v_tarifa, v_plus
  from jornadas j where j.trabajador_id = '00000000-0000-0000-0000-00000000e005';
  if v_tarifa is distinct from 6.00 then
    raise exception 'FALLO: al chofer barato le tocaron la tarifa (salio %)', v_tarifa;
  end if;
  if v_plus is distinct from 6.00 then
    raise exception 'FALLO: el chofer por debajo del umbral no cobro el plus (salio %)', v_plus;
  end if;

  select v.total into v_total from v_jornadas_detalle v
  where v.trabajador_id = '00000000-0000-0000-0000-00000000e005';
  if v_total is distinct from 54.00 then
    raise exception 'FALLO: el dia del chofer barato deberia valer 54.00, salio %', v_total;
  end if;
end $$;

-- --- Central suma, no pisa (0019) ----------------------------------------
-- Fecha RECIENTE a proposito: `registrar_horas_central` rechaza cualquier cosa
-- de hace mas de 30 dias, y el resto de este fichero trabaja con el mes pasado.
--
-- Ana ficha 8 h anteayer. Central le añade 2 h y 5 de destajo: las suyas siguen
-- intactas y lo añadido queda aparte, para poder enseñarlo como "8+2".
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';

select enviar_parte(
  hoy_local() - 2,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e003'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb
);

reset role;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';

select registrar_horas_central(
  '00000000-0000-0000-0000-00000000e003'::uuid,
  hoy_local() - 2,
  2, 5);

reset role;

do $$
declare v_h numeric; v_hc numeric; v_d numeric; v_dc numeric; v_total numeric; v_n int;
begin
  select count(*) into v_n
  from jornadas j join partes p on p.id = j.parte_id
  where j.trabajador_id = '00000000-0000-0000-0000-00000000e003'
    and p.fecha = hoy_local() - 2;
  if v_n <> 1 then
    raise exception 'FALLO: Central creo una jornada suelta en vez de sumar (hay %)', v_n;
  end if;

  select j.horas, j.horas_central, j.destajo, j.destajo_central, v.total
    into v_h, v_hc, v_d, v_dc, v_total
  from jornadas j
  join partes p on p.id = j.parte_id
  join v_jornadas_detalle v on v.id = j.id
  where j.trabajador_id = '00000000-0000-0000-0000-00000000e003'
    and p.fecha = hoy_local() - 2;

  if v_h is distinct from 8.00 or v_hc is distinct from 2.00 then
    raise exception 'FALLO: esperaba 8 fichadas + 2 de Central, salio % + %', v_h, v_hc;
  end if;
  if v_dc is distinct from 5.00 then
    raise exception 'FALLO: el destajo de Central no se guardo aparte (salio %)', v_dc;
  end if;
  -- (8 + 2) x 12,00 + 0 + 5 = 125,00
  if v_total is distinct from 125.00 then
    raise exception 'FALLO: el total con lo de Central deberia ser 125.00, salio %', v_total;
  end if;
end $$;

-- --- liquidar_trabajador, como lo llama pagarEmpleado() en el store -------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';

select liquidar_trabajador('00000000-0000-0000-0000-00000000e002'::uuid);

reset role;

do $$
declare
  v_neto numeric;
  v_ini  date;
  v_fin  date;
  -- `trabajadores.payment_period` es 'mensual' por defecto, asi que el bloque
  -- de Peon Uno es el mes pasado, no una quincena. Y desde 0018 el mensual es
  -- el mes natural completo: del 1 al ultimo dia, pagado el 1 del siguiente.
  v_esp_ini date := (date_trunc('month', current_date) - interval '1 month')::date;
  v_esp_fin date := date_trunc('month', current_date)::date - 1;
begin
  -- Peon Uno: 8h * 9.00 + 5 destajo = 77.00
  select neto, periodo_inicio, periodo_fin into v_neto, v_ini, v_fin
  from pagos where trabajador_id = '00000000-0000-0000-0000-00000000e002';
  if v_neto is distinct from 77.00 then
    raise exception 'FALLO: neto esperado 77.00, salio %', v_neto;
  end if;
  -- La etiqueta tiene que ser la del bloque que se cobra, no la del dia de hoy.
  if v_ini is distinct from v_esp_ini or v_fin is distinct from v_esp_fin then
    raise exception 'FALLO: periodo esperado % — %, salio % — %',
      v_esp_ini, v_esp_fin, v_ini, v_fin;
  end if;
end $$;

-- --- borrar_jornadas: sin pagar se borra, pagada se oculta (0019) ---------
-- El dia 4 lleva tres a bordo y la furgoneta factura 3 plazas. Al quitar gente,
-- ese dia tiene que valer lo que quede encima, no lo que valia al fichar.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';

do $$
declare
  v_fecha date := (date_trunc('month', current_date) - interval '1 month')::date + 4;
  v_j     uuid;
  v_b     int;
  v_o     int;
  v_pl    int;
  v_hay   int;
begin
  -- Ana no esta liquidada: su jornada del dia 4 se borra de verdad.
  select j.id into v_j from jornadas j join partes p on p.id = j.parte_id
   where j.trabajador_id = '00000000-0000-0000-0000-00000000e003' and p.fecha = v_fecha;

  select * into v_b, v_o from borrar_jornadas(array[v_j]);
  if v_b <> 1 or v_o <> 0 then
    raise exception 'FALLO: esperaba 1 borrada y 0 ocultadas, salio % y %', v_b, v_o;
  end if;

  select count(*) into v_hay from jornadas where id = v_j;
  if v_hay <> 0 then raise exception 'FALLO: la jornada sin pagar sigue ahi'; end if;

  select plazas into v_pl from plazas_vehiculo
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_pl <> 2 then
    raise exception 'FALLO: la furgoneta deberia facturar 2 plazas tras el borrado, factura %', v_pl;
  end if;

  -- Peon Uno SI esta liquidado (se le pago mas arriba): no se borra, se oculta.
  select j.id into v_j from jornadas j join partes p on p.id = j.parte_id
   where j.trabajador_id = '00000000-0000-0000-0000-00000000e002' and p.fecha = v_fecha;

  select * into v_b, v_o from borrar_jornadas(array[v_j]);
  if v_b <> 0 or v_o <> 1 then
    raise exception 'FALLO: una jornada pagada deberia ocultarse, no borrarse (% borradas, % ocultadas)', v_b, v_o;
  end if;

  select count(*) into v_hay from jornadas where id = v_j and oculta;
  if v_hay <> 1 then raise exception 'FALLO: la jornada pagada no quedo oculta'; end if;

  -- Y sigue sin verse por la vista, que es de donde mira todo el mundo.
  select count(*) into v_hay from v_jornadas_detalle where id = v_j;
  if v_hay <> 0 then raise exception 'FALLO: la jornada oculta se sigue viendo en la vista'; end if;

  -- Queda solo el chofer a bordo.
  select plazas into v_pl from plazas_vehiculo
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_pl <> 1 then
    raise exception 'FALLO: deberia quedar 1 plaza, quedan %', v_pl;
  end if;

  -- Pero el parte sigue vivo: queda la jornada oculta que respalda un pago.
  select count(*) into v_hay from partes
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_hay <> 1 then
    raise exception 'FALLO: el parte con una jornada pagada dentro no se borra';
  end if;
end $$;

reset role;

-- --- borrar_jornadas: el parte vacio se va (0020) -------------------------
-- Si no queda nada dentro, la ficha del parte tampoco: mientras existia, el
-- encargado veia esa furgoneta "ya enviada" y no podia reenviarla.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select enviar_parte(
  current_date - 3,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e001'::uuid,
  '[{"trabajador_id": "00000000-0000-0000-0000-00000000e001", "rol": "chofer", "horas": 8, "destajo": 0}]'::jsonb
);
reset role;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
do $$
declare v_hay int;
begin
  perform borrar_jornadas(array(
    select j.id from jornadas j join partes p on p.id = j.parte_id
     where p.fecha = current_date - 3
       and p.vehiculo_id = '00000000-0000-0000-0000-00000000c001'));

  select count(*) into v_hay from partes
   where fecha = current_date - 3
     and vehiculo_id = '00000000-0000-0000-0000-00000000c001';
  if v_hay <> 0 then
    raise exception 'FALLO: el parte vacio sigue ahi y la furgoneta no se libera';
  end if;
end $$;
reset role;

-- --- 0022: el temporal ocupa plaza y la furgoneta cobra por el ------------
-- Dos en nomina y dos temporales son cuatro asientos. Y como los temporales se
-- borran con un DELETE directo desde Central, el recuento tiene que seguirles
-- la pista solo.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select enviar_parte(
  current_date - 5,
  '00000000-0000-0000-0000-00000000c001'::uuid,
  '00000000-0000-0000-0000-00000000e001'::uuid,
  '[
    {"trabajador_id": "00000000-0000-0000-0000-00000000e001", "rol": "chofer",   "horas": 8, "destajo": 0},
    {"trabajador_id": "00000000-0000-0000-0000-00000000e003", "rol": "pasajero", "horas": 8, "destajo": 0}
  ]'::jsonb,
  '[
    {"nombre": "Eventual Uno", "horas": 6, "destajo": 0},
    {"nombre": "Eventual Dos", "horas": 0, "destajo": 40}
  ]'::jsonb
);
reset role;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
do $$
declare
  v_fecha date := current_date - 5;
  v_pl    int;
  v_tmp   uuid;
begin
  select plazas into v_pl from plazas_vehiculo
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_pl <> 4 then
    raise exception 'FALLO: 2 en nomina + 2 temporales son 4 plazas, la furgoneta factura %', v_pl;
  end if;

  -- Central borra un temporal mal apuntado: la plaza se va con el.
  select t.id into v_tmp from temporales t join partes p on p.id = t.parte_id
   where p.fecha = v_fecha and t.nombre = 'Eventual Dos';
  delete from temporales where id = v_tmp;

  select plazas into v_pl from plazas_vehiculo
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_pl <> 3 then
    raise exception 'FALLO: al borrar un temporal la furgoneta deberia facturar 3, factura %', v_pl;
  end if;

  -- Y al quitar a alguien de nomina, el temporal que queda sigue contando.
  perform borrar_jornadas(array(
    select j.id from jornadas j join partes p on p.id = j.parte_id
     where p.fecha = v_fecha
       and j.trabajador_id = '00000000-0000-0000-0000-00000000e003'));

  select plazas into v_pl from plazas_vehiculo
   where vehiculo_id = '00000000-0000-0000-0000-00000000c001' and fecha = v_fecha;
  if v_pl <> 2 then
    raise exception 'FALLO: borrar una jornada se llevo por delante la plaza del temporal (quedan %)', v_pl;
  end if;
end $$;
reset role;

-- --- set_tarifas: el UPDATE directo que hacia el store no tocaba nada -----
-- cuando la organizacion no tenia fila en `ajustes`, y la pantalla se
-- quedaba enseñando 0,00 sin error. La funcion hace upsert.
delete from ajustes where org_id = '00000000-0000-0000-0000-0000000000f1';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select set_tarifas(p_temporal => 7.50);
select set_tarifas(p_chofer => 11.00);
reset role;

do $$
declare v_ch numeric; v_tm numeric;
begin
  select tarifa_chofer, tarifa_temporal into v_ch, v_tm
  from ajustes where org_id = '00000000-0000-0000-0000-0000000000f1';
  if v_tm is distinct from 7.50 then
    raise exception 'FALLO: set_tarifas no creo la fila con tarifa_temporal 7.50 (salio %)', v_tm;
  end if;
  if v_ch is distinct from 11.00 then
    raise exception 'FALLO: set_tarifas piso la tarifa que no tocaba (chofer salio %)', v_ch;
  end if;
end $$;

-- --- 0021: el umbral y el plus del chofer se cambian desde Central --------
-- Hasta 0021 los sembraba 0019 y no habia forma de tocarlos sin migracion.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select set_tarifas(p_umbral => 9.00, p_plus => 4.25);
reset role;

do $$
declare v_um numeric; v_pl numeric; v_tm numeric;
begin
  select umbral_chofer, plus_chofer, tarifa_temporal into v_um, v_pl, v_tm
  from ajustes where org_id = '00000000-0000-0000-0000-0000000000f1';
  if v_um is distinct from 9.00 or v_pl is distinct from 4.25 then
    raise exception 'FALLO: set_tarifas no guardo la regla del chofer (umbral %, plus %)', v_um, v_pl;
  end if;
  if v_tm is distinct from 7.50 then
    raise exception 'FALLO: set_tarifas piso la tarifa de temporales (salio %)', v_tm;
  end if;
end $$;

-- Un plus a 0 apaga la regla; negativo no pasa.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select set_tarifas(p_plus => 0);
do $$
begin
  begin
    perform set_tarifas(p_umbral => -1);
    raise exception 'FALLO: set_tarifas acepto un umbral negativo';
  exception when others then
    if position('negativo' in sqlerrm) = 0 then raise; end if;
  end;
end $$;
reset role;

-- --- 0021: el PIN no caduca ----------------------------------------------
do $$
declare v_def text;
begin
  select column_default into v_def from information_schema.columns
  where table_schema = 'public' and table_name = 'pines_encargado'
    and column_name = 'expira_at';
  if v_def not like '%infinity%' then
    raise exception 'FALLO: el PIN vuelve a caducar (default %)', v_def;
  end if;
  if exists (select 1 from pines_encargado where activo and expira_at <= now()) then
    raise exception 'FALLO: hay PINes activos ya caducados';
  end if;
end $$;

-- --- verificar_pin: un acierto suelta el freno de esa huella --------------
-- Escenario real: al encargado se le da un PIN nuevo porque no entraba con
-- el viejo; para entonces ya lleva 5 fallos y el nuevo tampoco entraba.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select generar_pin('00000000-0000-0000-0000-00000000e002') as pin_viejo \gset
select generar_pin('00000000-0000-0000-0000-00000000e002') as pin_nuevo \gset
reset role;

select verificar_pin(:'pin_viejo', 'huella-test') from generate_series(1, 4);

do $$
declare v_fallos int; v_trab uuid;
begin
  select count(*) into v_fallos from intentos_pin where huella = 'huella-test' and not exito;
  if v_fallos <> 4 then raise exception 'FALLO: esperaba 4 fallos, hay %', v_fallos; end if;
end $$;

select trabajador_id from verificar_pin(:'pin_nuevo', 'huella-test');

do $$
declare v_fallos int;
begin
  select count(*) into v_fallos from intentos_pin where huella = 'huella-test' and not exito;
  if v_fallos <> 0 then
    raise exception 'FALLO: el acierto deberia limpiar los fallos, quedan %', v_fallos;
  end if;
end $$;

-- --- las vistas ya no se saltan RLS (0009) --------------------------------
-- Antes, `v_jornadas_detalle` y `v_saldo_trabajador` consultaban con los
-- permisos de su dueño: un encargado veia filas de OTRA organizacion.
insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at) values
  ('00000000-0000-0000-0000-0000000000f9', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rival@test', now(), now());
insert into organizaciones (id, nombre) values ('00000000-0000-0000-0000-0000000000f8', 'Org Rival');
insert into trabajadores (id, org_id, nombre, apellido, tarifa_hora) values
  ('00000000-0000-0000-0000-0000000000f7', '00000000-0000-0000-0000-0000000000f8', 'Secreto', 'Rival', 99.00);
insert into partes (id, org_id, fecha, enviado_at) values
  ('00000000-0000-0000-0000-0000000000f6', '00000000-0000-0000-0000-0000000000f8', current_date, now());
insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen) values
  ('00000000-0000-0000-0000-0000000000f8', '00000000-0000-0000-0000-0000000000f6',
   '00000000-0000-0000-0000-0000000000f7', 'pasajero', 8, 0, 99.00, 'central');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';   -- encargado de la otra org

do $$
declare v_fuga int;
begin
  select count(*) into v_fuga from v_jornadas_detalle
  where org_id = '00000000-0000-0000-0000-0000000000f8';
  if v_fuga <> 0 then
    raise exception 'FALLO: v_jornadas_detalle deja ver % filas de otra organizacion', v_fuga;
  end if;

  select count(*) into v_fuga from v_saldo_trabajador
  where org_id = '00000000-0000-0000-0000-0000000000f8';
  if v_fuga <> 0 then
    raise exception 'FALLO: v_saldo_trabajador deja ver % filas de otra organizacion', v_fuga;
  end if;
end $$;

reset role;

-- --- no se puede reescribir lo ya liquidado (0009) ------------------------
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';

do $$
begin
  update jornadas set horas = 3 where trabajador_id = '00000000-0000-0000-0000-00000000e002' and pago_id is not null;
  raise exception 'FALLO: se pudo editar una jornada ya liquidada';
exception
  when others then
    if sqlerrm not like 'No se puede modificar%' then raise; end if;
end $$;

do $$
begin
  delete from jornadas where trabajador_id = '00000000-0000-0000-0000-00000000e002' and pago_id is not null;
  raise exception 'FALLO: se pudo borrar una jornada ya liquidada';
exception
  when others then
    if sqlerrm not like 'No se puede borrar%' then raise; end if;
end $$;

-- anular_pago devuelve las filas a pendiente y entonces si se pueden tocar
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select anular_pago((select id from pagos where trabajador_id = '00000000-0000-0000-0000-00000000e002'));
update jornadas set horas = 3 where trabajador_id = '00000000-0000-0000-0000-00000000e002';
reset role;

-- --- verificar_pin ya no la puede llamar el navegador (0010) --------------
-- Con la clave anon se saltaba la Edge Function y, eligiendo la huella, el
-- freno de 5 intentos no frenaba: 9 000 PINes se recorren en un rato.
do $$
begin
  set local role anon;
  perform verificar_pin('1234', 'la-que-yo-diga');
  raise exception 'FALLO: anon todavia puede llamar a verificar_pin';
exception
  when insufficient_privilege then null;   -- lo que se espera
end $$;

do $$
begin
  set local role authenticated;
  perform verificar_pin('1234', 'la-que-yo-diga');
  raise exception 'FALLO: un usuario logueado todavia puede llamar a verificar_pin';
exception
  when insufficient_privilege then null;
end $$;

reset role;

-- --- lo que puede hacer el navegador ANTES de que nadie entre --------------
-- La aplicación sondea la base sin sesión para saber si el corte de emergencia
-- está puesto. `anon` NUNCA ha tenido permiso sobre las tablas —sólo
-- `authenticated`—, así que una sonda contra una tabla da 42501 siempre y deja
-- la pantalla de login bloqueada con la base intacta. Ya pasó una vez.
do $$
begin
  if has_table_privilege('anon', 'organizaciones', 'select') then
    raise exception 'FALLO: anon puede leer tablas; eso no era asi y cambia el modelo de acceso';
  end if;

  if not has_function_privilege('anon', 'public.hoy_local()', 'execute') then
    raise exception 'FALLO: anon no puede llamar a hoy_local(); la sonda del corte no funcionara sin sesion';
  end if;
end $$;

select 'PASS flujo_parte_a_pago' as resultado;
