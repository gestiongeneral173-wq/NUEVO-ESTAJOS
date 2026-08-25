-- ============================================================================
--  REPARAR EL DESPLIEGUE
--  Se pega entero en el SQL Editor de Supabase. Primero mira, luego arregla.
-- ============================================================================
--
--  Para que existe: el despliegue se hizo aplicando `estajos-completo.sql`
--  sobre un proyecto vacio y creando el usuario administrador A MANO, sin
--  pasar por `crear_organizacion()`. Esa funcion no solo crea la fila de
--  `organizaciones`: tambien siembra el candado de ciclos y la fila de
--  `ajustes` con las tarifas y la contraseña del corte de emergencia.
--  Saltandosela, la base queda de pie pero coja:
--
--    · sin fila en `ajustes`   -> las tarifas de chofer y de temporales salen
--                                 a 0 y `ciclo_vigente()` no sabe por que
--                                 bloque empezar a cobrar
--    · sin punteros sembrados  -> el ciclo vigente arranca en el bloque de
--                                 HOY, asi que no se puede cobrar nada hasta
--                                 que ese bloque cierre
--    · sin `panico_hash`       -> el boton de panico existe en la pantalla y
--                                 no funciona
--    · sin fila en `perfiles`  -> el administrador no ve nada: `mi_org()`
--                                 devuelve null y RLS lo deja fuera de todo
--
--  Este script no pisa nada de lo que ya este bien: todo lo hace con
--  `coalesce` y `where ... is null`. Se puede pasar las veces que haga falta.
--
--  ANTES: Database -> Backups, copia de seguridad.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- EDITA ESTA LINEA Y NADA MAS: el correo con el que entras a Central.
-- (Se guarda en la sesion, asi que el resto del script lo lee solo. Nada de
--  `\set`: el editor SQL de Supabase no entiende los comandos de psql.)
-- ---------------------------------------------------------------------------
select set_config('estajos.correo_admin', 'admin@estajos.com', false);


-- ============================================================================
-- 1 · QUE HAY AHORA (no cambia nada)
-- ============================================================================

select 'organizaciones' as tabla, count(*)::text as filas from organizaciones
union all select 'ajustes',      count(*)::text from ajustes
union all select 'perfiles',     count(*)::text from perfiles
union all select 'trabajadores', count(*)::text from trabajadores
union all select 'vehiculos',    count(*)::text from vehiculos
order by 1;

-- El administrador: tiene usuario, ¿tiene perfil?
select u.email,
       u.id as user_id,
       u.email_confirmed_at is not null as correo_confirmado,
       p.org_id,
       p.rol::text,
       p.activo
from auth.users u
left join perfiles p on p.user_id = u.id
where lower(u.email) = lower(current_setting('estajos.correo_admin'));

-- El estado de la organizacion, con lo que le falte marcado.
select o.id as org_id,
       o.nombre,
       a.org_id is not null                     as tiene_ajustes,
       a.tarifa_chofer,
       a.tarifa_temporal,
       a.ultimo_ciclo_q_cerrado,
       a.ultimo_ciclo_m_cerrado,
       a.panico_hash is not null                as tiene_password_panico
from organizaciones o
left join ajustes a on a.org_id = o.id
order by o.nombre;


-- ============================================================================
-- 2 · LA REPARACION
-- ============================================================================

do $$
declare
  v_user   uuid;
  v_org    uuid;
  v_correo text := current_setting('estajos.correo_admin', true);
begin
  select id into v_user from auth.users where lower(email) = lower(v_correo);
  if v_user is null then
    raise exception 'No existe ningun usuario con el correo %. Crealo en Authentication -> Users.', v_correo;
  end if;

  -- --- La organizacion -----------------------------------------------------
  -- Si el perfil ya existe se respeta la organizacion que tenga; si no, se
  -- reutiliza la unica que haya, y si no hay ninguna se crea.
  select org_id into v_org from perfiles where user_id = v_user;

  if v_org is null then
    select id into v_org from organizaciones order by creado_at limit 1;
  end if;

  if v_org is null then
    insert into organizaciones (nombre) values ('Mi empresa') returning id into v_org;
    raise notice 'Creada la organizacion %', v_org;
  end if;

  -- --- El perfil del administrador ----------------------------------------
  insert into perfiles (user_id, org_id, rol)
  values (v_user, v_org, 'admin')
  on conflict (user_id) do update set
    org_id = excluded.org_id,
    rol    = 'admin',
    activo = true;

  -- --- La fila de ajustes, con el candado sembrado -------------------------
  -- El ultimo ciclo cerrado es el anterior al que esta corriendo: se empieza a
  -- cobrar por el bloque en curso, no por el historico. Es exactamente lo que
  -- hace `crear_organizacion()`.
  insert into ajustes (org_id, tarifa_chofer, tarifa_temporal,
                       ultimo_ciclo_q_cerrado, ultimo_ciclo_m_cerrado)
  values (v_org, 10.00, 8.00,
          periodo_anterior(base_quincena(hoy_local()), 'quincenal'),
          periodo_anterior(periodo_inicio(hoy_local(), 'mensual'), 'mensual'))
  on conflict (org_id) do nothing;

  -- Si la fila ya existia pero venia sin sembrar, se siembra sin tocar lo demas.
  update ajustes set
    ultimo_ciclo_q_cerrado = coalesce(ultimo_ciclo_q_cerrado,
      periodo_anterior(base_quincena(hoy_local()), 'quincenal')),
    ultimo_ciclo_m_cerrado = coalesce(ultimo_ciclo_m_cerrado,
      periodo_anterior(periodo_inicio(hoy_local(), 'mensual'),   'mensual')),
    tarifa_chofer   = case when tarifa_chofer   > 0 then tarifa_chofer   else 10.00 end,
    tarifa_temporal = case when tarifa_temporal > 0 then tarifa_temporal else  8.00 end,
    panico_hash     = coalesce(panico_hash,
                               extensions.crypt('another_brick', extensions.gen_salt('bf')))
  where org_id = v_org;

  insert into auditoria (org_id, user_id, accion, entidad, entidad_id, detalle)
  values (v_org, v_user, 'despliegue.reparado', 'organizacion', v_org,
          jsonb_build_object('correo', v_correo));

  raise notice 'Listo. Organizacion %, administrador %', v_org, v_correo;
end $$;


-- ============================================================================
-- 3 · POR QUE EL PIN DICE "PIN INCORRECTO"
-- ============================================================================
--
--  Antes de tocar SQL: el PIN NO se valida contra la base desde el navegador.
--  Va por la Edge Function `campo-login`, que es la unica pieza que ve la
--  SERVICE_ROLE_KEY. En un proyecto de Supabase recien creado NO HAY ninguna
--  Edge Function: hay que desplegarla a mano, y hasta que no este, el teclado
--  de campo va a fallar con cualquier PIN aunque la base este perfecta.
--
--      supabase link --project-ref <tu-ref>
--      supabase functions deploy campo-login
--
--  Si ademas la aplicacion se sirve desde un dominio propio:
--      supabase secrets set ORIGEN_PERMITIDO=https://tu-dominio
--
--  Lo que sigue comprueba la mitad de la base, que es la que se puede mirar
--  desde aqui. Si todo sale OK y el PIN sigue fallando, el problema es la
--  Edge Function o la compilacion del frontend, no el SQL.

-- ¿Existe la funcion con los dos argumentos que llama `campo-login`?
select p.oid::regprocedure::text as firma,
       case when p.pronargs = 2 then 'OK'
            else 'VIEJA (un solo argumento): falta 0008' end as estado
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'verificar_pin';

-- ¿Puede llamarla la Edge Function, y NO puede llamarla el navegador?
select 'service_role puede (tiene que poder)' as quien,
       has_function_privilege('service_role', 'public.verificar_pin(text,text)', 'execute')::text as puede
union all
select 'anon puede (NO tiene que poder)',
       has_function_privilege('anon', 'public.verificar_pin(text,text)', 'execute')::text;

-- Los PINes vivos y las tres condiciones que `verificar_pin` exige a la vez.
-- Si a una fila le falta cualquiera de ellas, la funcion devuelve 0 filas y el
-- teclado dice "PIN incorrecto" aunque el PIN este bien tecleado.
select t.nombre || ' ' || coalesce(t.apellido, '') as trabajador,
       pe.pin_ultimos                              as acaba_en,
       pe.activo                                   as pin_activo,
       pe.expira_at > now()                        as no_caducado,
       pf.user_id is not null                      as tiene_identidad,
       coalesce(pf.activo, false)                  as identidad_activa,
       case when pe.activo and pe.expira_at > now()
                 and pf.user_id is not null and pf.activo
            then 'OK' else 'ESTE PIN NO VA A ENTRAR' end as veredicto
from pines_encargado pe
join trabajadores t on t.id = pe.trabajador_id
left join perfiles pf on pf.trabajador_id = pe.trabajador_id
where pe.activo
order by t.nombre;

-- Los ultimos intentos, para distinguir "PIN malo" de "ni siquiera llego".
-- Si esta tabla esta VACIA despues de haber probado un PIN, la llamada no
-- llego nunca a la base: es la Edge Function.
select creado_at, huella, exito
from intentos_pin
order by creado_at desc
limit 10;

-- El freno de fuerza bruta: 5 fallos en 15 minutos desde la misma huella
-- bloquean, y desde 0008 un acierto los limpia. Para desbloquear a mano:
--   delete from intentos_pin where huella = '<la huella>' and not exito;
select huella, count(*) as fallos_recientes
from intentos_pin
where not exito and creado_at > now() - interval '15 minutes'
group by huella
having count(*) >= 5;


-- ============================================================================
-- 4 · TARIFAS A 0 HEREDADAS (0015)
-- ============================================================================
--
--  El `check` de 0015 entro como NOT VALID: obliga a las filas nuevas y a las
--  que se modifiquen, pero no revisa las que ya existian. Estas son las que
--  quedaron a 0; mientras esten asi, sus fichas no se pueden guardar sin
--  ponerles tarifa.

select 'furgoneta' as que, id, nombre, tarifa_plaza as tarifa
from vehiculos where tarifa_plaza <= 0
union all
select 'trabajador', id, nombre || ' ' || coalesce(apellido, ''), tarifa_hora
from trabajadores where tarifa_hora <= 0 and activo;

--  Cuando esa consulta salga vacia, se pueden cerrar del todo:
--
--    alter table vehiculos    validate constraint vehiculos_tarifa_positiva;
--    alter table trabajadores validate constraint trabajadores_tarifa_positiva;
--    alter table ajustes      validate constraint ajustes_tarifas_positivas;
