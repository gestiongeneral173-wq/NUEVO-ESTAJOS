-- Triggers de fila. En producción cada tabla tenía el trigger de fijar_org()
-- duplicado (p.ej. adelantos_org y adelantos_org_org): aquí se deja uno solo
-- por tabla, con el mismo efecto.

create trigger trg_fijar_org before insert on adelantos
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on jornadas
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on listas_pago
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on partes
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on plazas_vehiculo
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on temporales
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on trabajadores
  for each row execute function fijar_org();
create trigger trg_fijar_org before insert on vehiculos
  for each row execute function fijar_org();

create trigger trg_sincronizar_encargado after update on trabajadores
  for each row execute function sincronizar_encargado();

-- Red de seguridad: cualquier tabla nueva en public nace con RLS activado.
drop event trigger if exists rls_auto_enable;
create event trigger rls_auto_enable on ddl_command_end
  when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
  execute function rls_auto_enable();
