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
