-- Datos de arranque para desarrollo local. Se aplica solo en local (nunca
-- se sube a Supabase: `supabase db push` empuja migrations/, no seed.sql).
-- Cada `npm run reset` dentro de BACKEND/ deja esto listo desde cero.
--
-- Admin de Central:         admin@estajos.local / estajos123
-- PIN de Campo (Juan):      1234  (Furgo 1)
-- PIN de Campo (Pikachu):   2345  (Misty)
-- PIN de Campo (Squirtle):  3456  (May)
-- + 20 trabajadores (nombres Pokémon) y 6 furgonetas (entrenadoras Pokémon).

do $$
declare
  v_user  uuid := gen_random_uuid();
  v_org   uuid;
  v_juan  uuid;
  v_enc   uuid := gen_random_uuid();
  -- Inicio del bloque ANTERIOR al que está corriendo. El candado se siembra un
  -- bloque más atrás todavía, para que el ciclo vigente de la demo sea uno ya
  -- cerrado y se pueda probar el pago sin esperar a que pase la quincena.
  --
  -- El quincenal se cuenta desde `base_quincena` y no desde `periodo_inicio`
  -- porque aquí no hay sesión: `ancla_quincena()` no puede leer el candado y
  -- devolvería hoy, con lo que los dos bloques de esta semilla no cuadrarían
  -- entre sí.
  v_ciclo_q date := periodo_anterior(base_quincena(hoy_local()), 'quincenal');
  v_ciclo_m date := periodo_anterior(periodo_inicio(hoy_local(), 'mensual'), 'mensual');
begin
  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    created_at, updated_at
  ) values (
    v_user, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'admin@estajos.local', extensions.crypt('estajos123', extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{}',
    '', '', '', '',
    now(), now()
  );

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, created_at, updated_at
  ) values (
    gen_random_uuid(), v_user, v_user::text,
    jsonb_build_object('sub', v_user::text, 'email', 'admin@estajos.local'),
    'email', now(), now()
  );

  -- Lo mismo que hace crear_organizacion(), sin pasar por RLS: aquí no hay
  -- auth.uid() todavía porque el admin no ha iniciado sesión.
  insert into organizaciones (nombre) values ('Empresa Demo') returning id into v_org;
  -- El candado de ciclos arranca sembrado, igual que en crear_organizacion():
  -- el último ciclo cerrado es el anterior al que está corriendo.
  insert into ajustes (org_id, ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado)
  values (v_org,
          periodo_anterior(v_ciclo_q, 'quincenal'),
          periodo_anterior(v_ciclo_m, 'mensual'));
  insert into perfiles (user_id, org_id, rol) values (v_user, v_org, 'admin');

  insert into trabajadores (org_id, nombre, apellido, tarifa_hora, payment_period, es_encargado)
  values (v_org, 'Juan', 'Pérez', 9.50, 'quincenal', true)
  returning id into v_juan;

  insert into vehiculos (org_id, nombre, matricula, plazas_totales, tarifa_plaza)
  values (v_org, 'Furgo 1', '0000ABC', 8, 5.00);

  -- Identidad y PIN de Juan como encargado: lo mismo que hace generar_pin(),
  -- pero con un PIN fijo para que sea el mismo en cada reset.
  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data,
    confirmation_token, recovery_token, email_change, email_change_token_new,
    created_at, updated_at
  ) values (
    v_enc, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'encargado.' || v_juan::text || '@estajos.local', null, now(),
    '{"provider":"email","providers":["email"]}',
    jsonb_build_object('nombre', 'Juan Pérez'),
    '', '', '', '',
    now(), now()
  );

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, created_at, updated_at
  ) values (
    gen_random_uuid(), v_enc, v_enc::text,
    jsonb_build_object('sub', v_enc::text, 'email', 'encargado.' || v_juan::text || '@estajos.local'),
    'email', now(), now()
  );

  insert into perfiles (user_id, org_id, rol, trabajador_id)
  values (v_enc, v_org, 'encargado', v_juan);

  insert into pines_encargado (org_id, trabajador_id, pin_hash, pin_ultimos, pin_claro)
  values (v_org, v_juan, extensions.crypt('1234', extensions.gen_salt('bf', 10)), '34', '1234');
end $$;

-- Lista de trabajadores de relleno para probar listados/buscadores. A
-- propósito solo el alta: sin rol de encargado, sin jornadas, sin PIN, sin
-- nada más asignado.
do $$
declare
  v_org uuid;
begin
  select id into v_org from organizaciones where nombre = 'Empresa Demo';

  insert into trabajadores (org_id, nombre, tarifa_hora)
  select v_org, nombre, tarifa_hora from (values
    ('Pikachu', 10.00), ('Bulbasaur', 9.00), ('Charmander', 9.50), ('Squirtle', 10.00),
    ('Jigglypuff', 8.50), ('Meowth', 9.00), ('Psyduck', 9.00), ('Snorlax', 11.00),
    ('Eevee', 9.00), ('Gengar', 9.00), ('Machamp', 9.00), ('Alakazam', 9.00),
    ('Gyarados', 9.00), ('Dragonite', 9.00), ('Mewtwo', 9.00), ('Lapras', 9.00),
    ('Vaporeon', 10.00), ('Jolteon', 9.00), ('Flareon', 9.00), ('Onix', 9.00)
  ) as t(nombre, tarifa_hora);

  -- Con tarifa por plaza: desde 0015 la columna no admite 0
  -- (`vehiculos_tarifa_positiva`). Misty y May son las que usa la actividad
  -- de ejemplo de más abajo, con 4,50 y 5,00.
  insert into vehiculos (org_id, nombre, plazas_totales, tarifa_plaza)
  select v_org, nombre, plazas, tarifa from (values
    ('Misty', 8, 4.50), ('May', 8, 5.00), ('Dawn', 8, 5.00),
    ('Iris', 8, 4.50), ('Serena', 8, 5.00), ('Lillie', 8, 4.50)
  ) as v(nombre, plazas, tarifa);
end $$;

-- Dos encargados más, cada uno con su propia furgoneta y su propio PIN. Con
-- uno solo (Juan) no se puede probar el caso normal del demo: varias
-- furgonetas abiertas el mismo día, cada una con su propio encargado.
--
-- PIN de Campo (Pikachu):  2345
-- PIN de Campo (Squirtle): 3456
do $$
declare
  v_org uuid;
  r     record;
  v_user uuid;
begin
  select id into v_org from organizaciones where nombre = 'Empresa Demo';

  for r in
    select * from (values ('Pikachu', '2345'), ('Squirtle', '3456')) as t(nombre, pin)
  loop
    v_user := gen_random_uuid();
    update trabajadores set es_encargado = true where org_id = v_org and nombre = r.nombre;

    insert into auth.users (
      id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data,
      confirmation_token, recovery_token, email_change, email_change_token_new,
      created_at, updated_at
    ) values (
      v_user, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      'encargado.' || v_user::text || '@estajos.local', null, now(),
      '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre', r.nombre),
      '', '', '', '',
      now(), now()
    );
    insert into auth.identities (
      id, user_id, provider_id, identity_data, provider, created_at, updated_at
    ) values (
      gen_random_uuid(), v_user, v_user::text,
      jsonb_build_object('sub', v_user::text, 'email', 'encargado.' || v_user::text || '@estajos.local'),
      'email', now(), now()
    );
    insert into perfiles (user_id, org_id, rol, trabajador_id)
    select v_user, v_org, 'encargado', id from trabajadores where org_id = v_org and nombre = r.nombre;
    insert into pines_encargado (org_id, trabajador_id, pin_hash, pin_ultimos, pin_claro)
    select v_org, id, extensions.crypt(r.pin, extensions.gen_salt('bf', 10)), right(r.pin, 2), r.pin
    from trabajadores where org_id = v_org and nombre = r.nombre;
  end loop;
end $$;

-- Actividad de ejemplo: partes ya enviados (hoy y ayer), con jornadas y
-- adelantos, más una liquidación ya pagada. Sin esto Central y Campo se ven
-- vacíos aunque el código sea el mismo — es lo que hacía que el prototipo
-- estático se viera "más lleno" que la base local recién creada.
do $$
declare
  v_org      uuid;
  v_juan     uuid;
  v_furgo1   uuid;
  v_misty    uuid;
  v_may      uuid;
  v_parte    uuid;
  v_pago     uuid;
  v_pikachu  uuid;
  v_vaporeon uuid;
  -- Inicio del bloque anterior al que está corriendo, o sea el ciclo vigente
  -- de la demo (ver la siembra del candado en el primer bloque).
  v_ciclo_q  date := periodo_anterior(base_quincena(hoy_local()), 'quincenal');
  v_ciclo_m  date := periodo_anterior(periodo_inicio(hoy_local(), 'mensual'), 'mensual');
begin
  select id into v_org from organizaciones where nombre = 'Empresa Demo';
  select id into v_juan from trabajadores where org_id = v_org and nombre = 'Juan';
  select id into v_furgo1 from vehiculos where org_id = v_org and nombre = 'Furgo 1';
  select id into v_misty from vehiculos where org_id = v_org and nombre = 'Misty';
  select id into v_may from vehiculos where org_id = v_org and nombre = 'May';
  select id into v_pikachu from trabajadores where org_id = v_org and nombre = 'Pikachu';
  select id into v_vaporeon from trabajadores where org_id = v_org and nombre = 'Vaporeon';

  -- Hoy, Furgo 1: Juan de chofer/encargado + Psyduck y Snorlax de pasajeros.
  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at)
  values (v_org, current_date, v_furgo1, v_juan, v_juan, now())
  returning id into v_parte;
  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  select v_org, v_parte, t.id, r.rol::rol_en_parte, r.horas, r.destajo, t.tarifa_hora, 'campo'
  from (values ('Juan', 'chofer', 8, 0), ('Psyduck', 'pasajero', 8, 0), ('Snorlax', 'pasajero', 7, 2))
    as r(nombre, rol, horas, destajo)
  join trabajadores t on t.org_id = v_org and t.nombre = r.nombre;
  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, v_furgo1, v_parte, current_date, 3, 5.00);

  -- Hoy, Misty: Pikachu es su propio encargado y chofer (PIN 2345) +
  -- Bulbasaur y Charmander de pasajeros. No lleva a Juan como encargado_id:
  -- Juan ya está en Furgo 1 ese día, y "ocupado" en dos furgonetas a la vez
  -- no tiene sentido — el wizard lo bloquea correctamente si se intenta.
  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at)
  values (v_org, current_date, v_misty, v_pikachu, v_pikachu, now())
  returning id into v_parte;
  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  select v_org, v_parte, t.id, r.rol::rol_en_parte, r.horas, r.destajo, t.tarifa_hora, 'campo'
  from (values ('Pikachu', 'chofer', 8, 0), ('Bulbasaur', 'pasajero', 8, 1), ('Charmander', 'pasajero', 6, 0))
    as r(nombre, rol, horas, destajo)
  join trabajadores t on t.org_id = v_org and t.nombre = r.nombre;
  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, v_misty, v_parte, current_date, 3, 4.50);

  -- Ayer, May: Squirtle es su propio encargado y chofer (PIN 3456) +
  -- Jigglypuff y Meowth de pasajeros.
  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at)
  select v_org, current_date - 1, v_may, t.id, t.id, now() - interval '1 day'
  from trabajadores t where t.org_id = v_org and t.nombre = 'Squirtle'
  returning id into v_parte;
  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  select v_org, v_parte, t.id, r.rol::rol_en_parte, r.horas, r.destajo, t.tarifa_hora, 'campo'
  from (values ('Squirtle', 'chofer', 8, 0), ('Jigglypuff', 'pasajero', 7, 0), ('Meowth', 'pasajero', 8, 3))
    as r(nombre, rol, horas, destajo)
  join trabajadores t on t.org_id = v_org and t.nombre = r.nombre;
  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, v_may, v_parte, current_date - 1, 3, 5.00);

  -- Un par de adelantos pendientes, para ver saldos negativos en Escanear/Registros.
  insert into adelantos (org_id, trabajador_id, monto, concepto)
  select v_org, id, 20.00, 'Adelanto en efectivo' from trabajadores where org_id = v_org and nombre = 'Bulbasaur';
  insert into adelantos (org_id, trabajador_id, monto, concepto)
  select v_org, id, 15.00, 'Adelanto en efectivo' from trabajadores where org_id = v_org and nombre = 'Meowth';

  -- Vaporeon: una jornada de hace tres días, ya liquidada — para ver el
  -- estado "al día"/"Pagado" además de "por pagar". Se inserta el pago
  -- directamente (lo mismo que hace liquidar_trabajador()) porque esa
  -- función exige sesión de admin, que no existe todavía al sembrar.
  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at)
  values (v_org, v_ciclo_m + 2, v_furgo1, v_juan, v_juan, now() - interval '3 days')
  returning id into v_parte;
  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  values (v_org, v_parte, v_vaporeon, 'pasajero', 8, 0,
          (select tarifa_hora from trabajadores where id = v_vaporeon), 'campo');

  insert into pagos (org_id, trabajador_id, ciclo, periodo_inicio, periodo_fin,
                     total_devengado, total_adelantos, neto)
  values (v_org, v_vaporeon, 'mensual', v_ciclo_m, periodo_fin(v_ciclo_m, 'mensual'),
          80.00, 0, 80.00)
  returning id into v_pago;
  update jornadas set pago_id = v_pago where trabajador_id = v_vaporeon and pago_id is null;

  -- Un parte dentro del ciclo quincenal vigente (ya cerrado): sin esto, todo lo
  -- sembrado caería en el bloque en curso y el botón de pago respondería
  -- siempre "el ciclo todavía no ha cerrado".
  insert into partes (org_id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at)
  values (v_org, v_ciclo_q + 2, v_furgo1, v_juan, v_juan, now() - interval '20 days')
  returning id into v_parte;
  insert into jornadas (org_id, parte_id, trabajador_id, rol, horas, destajo, tarifa_hora, origen)
  select v_org, v_parte, t.id, 'pasajero', 8, 0, t.tarifa_hora, 'campo'
  from trabajadores t
  where t.org_id = v_org and t.payment_period = 'quincenal' and t.activo
  limit 4;
  insert into plazas_vehiculo (org_id, vehiculo_id, parte_id, fecha, plazas, tarifa_aplicada)
  values (v_org, v_furgo1, v_parte, v_ciclo_q + 2, 4, 5.00);
end $$;
