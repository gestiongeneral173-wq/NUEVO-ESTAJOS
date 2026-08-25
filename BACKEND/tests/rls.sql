-- Aislamiento entre organizaciones. Dos orgs, un admin cada una: el admin
-- de la A no debe poder leer ni escribir nada de la B por RLS.
--
-- Se ejecuta como el rol de la tabla (postgres) sólo para el setup; las
-- comprobaciones cambian a `authenticated` con SET ROLE, que es a quien de
-- verdad le aplican las políticas (el owner de las tablas nunca las ve).

begin;

insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin.a@test', now(), now()),
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'admin.b@test', now(), now());

insert into organizaciones (id, nombre) values
  ('00000000-0000-0000-0000-00000000000a', 'Org A'),
  ('00000000-0000-0000-0000-00000000000b', 'Org B');

insert into perfiles (user_id, org_id, rol) values
  ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-00000000000a', 'admin'),
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-00000000000b', 'admin');

-- Con tarifa: desde 0015 la columna no admite 0 (`trabajadores_tarifa_positiva`).
insert into trabajadores (id, org_id, nombre, apellido, tarifa_hora) values
  ('00000000-0000-0000-0000-00000000a001', '00000000-0000-0000-0000-00000000000a', 'Ana', 'A', 9.00),
  ('00000000-0000-0000-0000-00000000b001', '00000000-0000-0000-0000-00000000000b', 'Bea', 'B', 9.00);

commit;

-- --- Como admin de la Org A ------------------------------------------------
-- SET (no SET LOCAL): psql ejecuta cada sentencia suelta en su propia
-- transacción implícita, así que un SET LOCAL no sobreviviría a la
-- siguiente sentencia.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';

do $$
declare v_veo_a boolean; v_veo_b boolean;
begin
  select exists(select 1 from trabajadores where id = '00000000-0000-0000-0000-00000000a001') into v_veo_a;
  select exists(select 1 from trabajadores where id = '00000000-0000-0000-0000-00000000b001') into v_veo_b;
  if not v_veo_a then raise exception 'FALLO: admin A no ve su propio trabajador'; end if;
  if v_veo_b then raise exception 'FALLO: admin A ve un trabajador de la Org B (RLS roto)'; end if;
end $$;

-- Tampoco puede escribir en la organización ajena.
do $$
begin
  begin
    update trabajadores set nombre = 'hackeado'
    where id = '00000000-0000-0000-0000-00000000b001';
    if found then
      raise exception 'FALLO: admin A pudo modificar un trabajador de la Org B';
    end if;
  end;
end $$;

reset role;
select 'PASS aislamiento_por_organizacion' as resultado;
