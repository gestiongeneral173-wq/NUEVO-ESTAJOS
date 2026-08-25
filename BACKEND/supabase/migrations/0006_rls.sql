-- Row Level Security. Políticas transcritas de AUDITORIA/AUDITORIA SUPABASE
-- RESPONSE.md (sección 10). pines_encargado e intentos_pin no tenían
-- ninguna política ahí: quedan con RLS activo y sin políticas (nadie entra
-- por PostgREST; solo se tocan a través de funciones SECURITY DEFINER).

alter table organizaciones     enable row level security;
alter table ajustes            enable row level security;
alter table trabajadores       enable row level security;
alter table vehiculos          enable row level security;
alter table perfiles           enable row level security;
alter table partes             enable row level security;
alter table listas_pago        enable row level security;
alter table pagos              enable row level security;
alter table jornadas           enable row level security;
alter table temporales         enable row level security;
alter table plazas_vehiculo    enable row level security;
alter table listas_pago_items  enable row level security;
alter table adelantos          enable row level security;
alter table pines_encargado    enable row level security;
alter table intentos_pin       enable row level security;
alter table auditoria          enable row level security;

create policy org_lectura on organizaciones for select to authenticated
  using (id = mi_org());

create policy ajustes_lectura on ajustes for select to authenticated
  using (org_id = mi_org());
create policy ajustes_admin on ajustes for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy trabajadores_lectura on trabajadores for select to authenticated
  using (org_id = mi_org());
create policy trabajadores_admin on trabajadores for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy vehiculos_lectura on vehiculos for select to authenticated
  using (org_id = mi_org());
create policy vehiculos_admin on vehiculos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy perfil_propio on perfiles for select to authenticated
  using (user_id = auth.uid() or (es_admin() and org_id = mi_org()));
create policy perfil_admin_escribe on perfiles for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy partes_lectura on partes for select to authenticated
  using (org_id = mi_org());
create policy partes_admin on partes for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy partes_encargado_inserta on partes for insert to authenticated
  with check (
    org_id = mi_org() and mi_rol() = 'encargado' and
    encargado_id = mi_trabajador() and vehiculo_id is not null and
    fecha <= current_date
  );
create policy partes_encargado_actualiza on partes for update to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    encargado_id = mi_trabajador() and vehiculo_id is not null
  )
  with check (encargado_id = mi_trabajador() and vehiculo_id is not null);

create policy listas_admin on listas_pago for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy pagos_admin on pagos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy jornadas_lectura on jornadas for select to authenticated
  using (org_id = mi_org());
create policy jornadas_admin on jornadas for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy jornadas_encargado on jornadas for all to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and pago_id is null and
    exists (select 1 from partes p where p.id = jornadas.parte_id and p.encargado_id = mi_trabajador())
  )
  with check (
    org_id = mi_org() and pago_id is null and
    exists (select 1 from partes p where p.id = jornadas.parte_id and p.encargado_id = mi_trabajador())
  );

create policy temporales_lectura on temporales for select to authenticated
  using (org_id = mi_org());
create policy temporales_admin on temporales for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());
create policy temporales_encargado on temporales for all to authenticated
  using (
    org_id = mi_org() and mi_rol() = 'encargado' and
    exists (select 1 from partes p where p.id = temporales.parte_id and p.encargado_id = mi_trabajador())
  )
  with check (
    org_id = mi_org() and
    exists (select 1 from partes p where p.id = temporales.parte_id and p.encargado_id = mi_trabajador())
  );

create policy plazas_admin on plazas_vehiculo for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy listas_items_admin on listas_pago_items for all to authenticated
  using (exists (select 1 from listas_pago l where l.id = listas_pago_items.lista_id and l.org_id = mi_org() and es_admin()))
  with check (exists (select 1 from listas_pago l where l.id = listas_pago_items.lista_id and l.org_id = mi_org() and es_admin()));

create policy adelantos_admin on adelantos for all to authenticated
  using (es_admin() and org_id = mi_org())
  with check (es_admin() and org_id = mi_org());

create policy auditoria_lectura on auditoria for select to authenticated
  using (es_admin() and org_id = mi_org());
