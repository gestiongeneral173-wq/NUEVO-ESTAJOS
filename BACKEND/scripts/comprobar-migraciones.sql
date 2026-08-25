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
