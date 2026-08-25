-- Vistas de sólo lectura. Van antes que las funciones porque
-- liquidar_trabajador/liquidar_vehiculo/generar_lista las usan.

create view v_jornadas_detalle as
select
  j.id, j.org_id, j.parte_id, j.trabajador_id, j.rol, j.horas, j.destajo,
  j.tarifa_hora, j.origen, j.pago_id,
  p.fecha, p.vehiculo_id, p.encargado_id,
  round((j.horas * j.tarifa_hora) + j.destajo, 2) as total
from jornadas j
join partes p on p.id = j.parte_id;

create view v_saldo_trabajador as
select
  t.id as trabajador_id,
  t.org_id,
  t.payment_period as ciclo,
  coalesce(dev.total, 0::numeric) as devengado,
  coalesce(ade.total, 0::numeric) as adelantos,
  round(coalesce(dev.total, 0::numeric) - coalesce(ade.total, 0::numeric), 2) as neto,
  coalesce(dev.dias, 0::bigint) as dias
from trabajadores t
left join lateral (
  select sum(v.total) as total, count(*) as dias
  from v_jornadas_detalle v
  where v.trabajador_id = t.id and v.pago_id is null
) dev on true
left join lateral (
  select sum(a.monto) as total
  from adelantos a
  where a.trabajador_id = t.id and a.pago_id is null
) ade on true
where t.activo;

create view v_saldo_vehiculo as
select
  v.id as vehiculo_id,
  v.org_id,
  coalesce(dev.total, 0::numeric) as devengado,
  coalesce(ade.total, 0::numeric) as adelantos,
  round(coalesce(dev.total, 0::numeric) - coalesce(ade.total, 0::numeric), 2) as neto,
  coalesce(dev.dias, 0::bigint) as dias
from vehiculos v
left join lateral (
  select sum(pv.plazas::numeric * pv.tarifa_aplicada) as total, count(*) as dias
  from plazas_vehiculo pv
  where pv.vehiculo_id = v.id and pv.pago_id is null
) dev on true
left join lateral (
  select sum(a.monto) as total
  from adelantos a
  where a.vehiculo_id = v.id and a.pago_id is null
) ade on true
where v.activo;
