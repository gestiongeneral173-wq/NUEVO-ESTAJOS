// =====================================================================
// Capa de datos. Toda lectura y escritura del negocio pasa por aqui.
// Ningun componente llama a supabase directamente: asi el dia que
// cambie una tabla solo se toca este archivo.
// =====================================================================
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../lib/supabase';

const ok = ({ data, error }) => { if (error) throw error; return data; };

// --- Padron -----------------------------------------------------------
export const useTrabajadores = () =>
  useQuery({
    queryKey: ['trabajadores'],
    queryFn: () => supabase.from('trabajadores')
      .select('*').eq('activo', true).order('nombre').then(ok),
  });

export const useTrabajador = (id) =>
  useQuery({
    enabled: !!id,
    queryKey: ['trabajador', id],
    queryFn: () => supabase.from('trabajadores').select('*').eq('id', id).single().then(ok),
  });

export const useSaldos = () =>
  useQuery({
    queryKey: ['saldos'],
    queryFn: () => supabase.from('v_saldo_trabajador').select('*').then(ok),
    select: (filas) => Object.fromEntries(filas.map((f) => [f.trabajador_id, f])),
  });

export const useSaldosVehiculo = () =>
  useQuery({
    queryKey: ['saldos-vehiculo'],
    queryFn: () => supabase.from('v_saldo_vehiculo').select('*').then(ok),
    select: (filas) => Object.fromEntries(filas.map((f) => [f.vehiculo_id, f])),
  });

export const useVehiculos = () =>
  useQuery({
    queryKey: ['vehiculos'],
    queryFn: () => supabase.from('vehiculos').select('*').eq('activo', true).order('nombre').then(ok),
  });

export const useVehiculo = (id) =>
  useQuery({
    enabled: !!id,
    queryKey: ['vehiculo', id],
    queryFn: () => supabase.from('vehiculos').select('*').eq('id', id).single().then(ok),
  });

export const useAjustes = () =>
  useQuery({
    queryKey: ['ajustes'],
    queryFn: () => supabase.from('ajustes').select('*').maybeSingle().then(ok),
  });

// --- Partes -----------------------------------------------------------
export const usePartesDelDia = (fecha) =>
  useQuery({
    queryKey: ['partes', fecha],
    queryFn: () => supabase.from('partes')
      .select(`
        id, fecha, vehiculo_id, encargado_id, chofer_id, enviado_at,
        vehiculo:vehiculos(id, nombre, matricula, plazas_totales, tarifa_plaza),
        encargado:trabajadores!partes_encargado_id_fkey(id, nombre, apellido),
        jornadas(id, trabajador_id, rol, horas, destajo, tarifa_hora, origen,
                 trabajador:trabajadores(id, nombre, apellido, payment_period, es_encargado)),
        temporales(id, nombre, horas, destajo, tarifa_hora)
      `)
      .eq('fecha', fecha).order('creado_at').then(ok),
  });

export const useJornadasDeTrabajador = (id) =>
  useQuery({
    enabled: !!id,
    queryKey: ['jornadas', id],
    queryFn: () => supabase.from('v_jornadas_detalle')
      .select('*').eq('trabajador_id', id).order('fecha', { ascending: false }).limit(60).then(ok),
  });

// --- Dinero -----------------------------------------------------------
export const useAdelantos = (trabajadorId, vehiculoId) =>
  useQuery({
    enabled: !!(trabajadorId || vehiculoId),
    queryKey: ['adelantos', trabajadorId ?? vehiculoId],
    queryFn: () => {
      const q = supabase.from('adelantos').select('*').order('fecha', { ascending: false });
      return (trabajadorId ? q.eq('trabajador_id', trabajadorId) : q.eq('vehiculo_id', vehiculoId)).then(ok);
    },
  });

export const usePagos = (trabajadorId, vehiculoId) =>
  useQuery({
    enabled: !!(trabajadorId || vehiculoId),
    queryKey: ['pagos', trabajadorId ?? vehiculoId],
    queryFn: () => {
      const q = supabase.from('pagos').select('*').order('pagado_at', { ascending: false });
      return (trabajadorId ? q.eq('trabajador_id', trabajadorId) : q.eq('vehiculo_id', vehiculoId)).then(ok);
    },
  });

export const useListas = (tipo, ciclo) =>
  useQuery({
    queryKey: ['listas', tipo, ciclo],
    queryFn: () => supabase.from('listas_pago')
      .select('*, items:listas_pago_items(*)')
      .eq('tipo', tipo).eq('ciclo', ciclo)
      .order('creado_at', { ascending: false }).then(ok),
  });

export const usePinesActivos = () =>
  useQuery({
    queryKey: ['pines'],
    // Solo se leen los ultimos dos digitos y la caducidad: el hash no
    // es accesible desde el cliente bajo ninguna politica.
    queryFn: () => supabase.rpc('pines_activos').then(ok),
  });

// --- Escrituras --------------------------------------------------------
function useAccion(fn, invalida = []) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: fn,
    onSuccess: () => invalida.forEach((k) => qc.invalidateQueries({ queryKey: [k] })),
  });
}

export const useCrearTrabajador = () =>
  useAccion((t) => supabase.from('trabajadores').insert(t).select().single().then(ok), ['trabajadores', 'saldos']);

export const useActualizarTrabajador = () =>
  useAccion(({ id, ...campos }) => supabase.from('trabajadores').update(campos).eq('id', id).then(ok),
    ['trabajadores', 'trabajador', 'saldos']);

export const useDarBajaTrabajador = () =>
  useAccion((id) => supabase.rpc('dar_baja_trabajador', { p_id: id }).then(ok), ['trabajadores', 'saldos']);

export const useCrearVehiculo = () =>
  useAccion((v) => supabase.from('vehiculos').insert(v).select().single().then(ok), ['vehiculos', 'saldos-vehiculo']);

export const useActualizarVehiculo = () =>
  useAccion(({ id, ...campos }) => supabase.from('vehiculos').update(campos).eq('id', id).then(ok),
    ['vehiculos', 'vehiculo', 'saldos-vehiculo']);

export const useDarBajaVehiculo = () =>
  useAccion((id) => supabase.rpc('dar_baja_vehiculo', { p_id: id }).then(ok), ['vehiculos', 'saldos-vehiculo']);

export const useEnviarParte = () =>
  useAccion(({ fecha, vehiculoId, choferId, jornadas, temporales }) =>
    supabase.rpc('enviar_parte', {
      p_fecha: fecha, p_vehiculo: vehiculoId, p_chofer: choferId,
      p_jornadas: jornadas, p_temporales: temporales ?? [],
    }).then(ok), ['partes', 'saldos', 'saldos-vehiculo']);

export const useCrearAdelanto = () =>
  useAccion((a) => supabase.from('adelantos').insert(a).select().single().then(ok),
    ['adelantos', 'saldos', 'saldos-vehiculo']);

export const useAgregarJornadaManual = () =>
  useAccion(async ({ trabajadorId, fecha, horas, destajo, vehiculoId, tarifaHora }) => {
    // Central puede anadir una jornada suelta sin parte de campo:
    // se cuelga del parte del dia de esa furgoneta, creandolo si falta.
    const { data: parte } = await supabase.from('partes')
      .select('id').eq('fecha', fecha).eq('vehiculo_id', vehiculoId).maybeSingle();

    let parteId = parte?.id;
    if (!parteId) {
      parteId = await supabase.from('partes')
        .insert({ fecha, vehiculo_id: vehiculoId }).select('id').single().then(ok).then((p) => p.id);
    }
    return supabase.from('jornadas').insert({
      parte_id: parteId, trabajador_id: trabajadorId,
      horas, destajo, tarifa_hora: tarifaHora, origen: 'central',
    }).then(ok);
  }, ['partes', 'saldos', 'jornadas']);

export const useLiquidarTrabajador = () =>
  useAccion((id) => supabase.rpc('liquidar_trabajador', { p_trabajador: id }).then(ok),
    ['saldos', 'pagos', 'jornadas', 'adelantos']);

export const useLiquidarVehiculo = () =>
  useAccion((id) => supabase.rpc('liquidar_vehiculo', { p_vehiculo: id }).then(ok),
    ['saldos-vehiculo', 'pagos', 'adelantos']);

export const useGenerarLista = () =>
  useAccion(({ tipo, ciclo, encargado, ids }) =>
    supabase.rpc('generar_lista', {
      p_tipo: tipo, p_ciclo: ciclo, p_encargado: encargado, p_ids: ids,
    }).then(ok), ['listas', 'saldos', 'saldos-vehiculo', 'pagos']);

export const useGenerarPin = () =>
  useAccion((trabajadorId) => supabase.rpc('generar_pin', { p_trabajador: trabajadorId }).then(ok), ['pines']);

export const useGuardarAjustes = () =>
  useAccion(({ orgId, ...campos }) =>
    supabase.from('ajustes').update({ ...campos, actualizado_at: new Date().toISOString() })
      .eq('org_id', orgId).then(ok), ['ajustes']);

export const useBorrarJornadas = () =>
  useAccion((ids) => supabase.from('jornadas').delete().in('id', ids).then(ok), ['partes', 'saldos']);
