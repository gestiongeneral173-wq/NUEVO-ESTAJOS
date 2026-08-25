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
