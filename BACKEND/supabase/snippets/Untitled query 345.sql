-- Pega esto en el SQL Editor de Supabase. No cambia nada: solo dice si las
-- migraciones 0008 a 0014 estan puestas. Todo debe salir 'OK'.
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
select '0011 · el parte de un dia cerrado no se reescribe',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%cerro a medianoche%'
            then 'OK' else 'FALTA' end
union all
select '0011 · la tarifa de chofer es un suelo',
       case when (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'enviar_parte') like '%greatest(t.tarifa_hora%'
            then 'OK' else 'ROTO: conducir baja la tarifa a quien cobra mas' end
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
select '0012 · todas las organizaciones con el candado sembrado',
       case when not exists (select 1 from ajustes
                             where ultimo_ciclo_q_cerrado is null or ultimo_ciclo_m_cerrado is null)
            then 'OK' else 'FALTA: alguna organizacion sin sembrar' end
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
select '0013 · las dos tareas nocturnas programadas',
       case when not exists (select 1 from pg_extension where extname = 'pg_cron')
              then 'SIN pg_cron: activalo en Database -> Extensions y vuelve a pasar 0013'
            when (xpath('/row/c/text()',
                  query_to_xml('select count(*) as c from cron.job where jobname like ''estajos-%''',
                               false, true, '')))[1]::text::int = 2
              then 'OK'
            else 'FALTA: vuelve a pasar 0013 con pg_cron ya activo' end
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
-- Si esto sale 'PANICO ACTIVO' es que el corte esta puesto: para volver a
-- abrir, BACKEND/scripts/restablecer-acceso.sql.
select '0014 · la aplicacion tiene acceso (no hay corte activo)',
       case when has_schema_privilege('authenticated', 'public', 'usage')
             and has_table_privilege('authenticated', 'trabajadores', 'select')
            then 'OK' else 'PANICO ACTIVO' end
order by 1;
