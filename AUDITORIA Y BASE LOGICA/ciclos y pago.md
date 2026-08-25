Uso ancla = 1 sep 2026 para los ejemplos, y bloques quincenales de 14 días:

- Bloque A: 1 → 14 sep
- Bloque B: 15 → 28 sep
- Bloque C: 29 sep → 12 oct

El documento dice que un bloque se paga el primer día del bloque siguiente. Así que A se paga el 15 sep, B el 29 sep.

---

1. Cierre de pago: fin o fin − 1

Qué pasa con cada opción

Opción fin — el cierre de pago de A es el 14 sep

El 15 de septiembre pagas el bloque A completo: días 1 al 14, catorce días. Lo que alguien
trabaje ese mismo 15, o el adelras le pagas, cae en el bloqueB. Eso es exactamente lo que el documento explica que quiere evitar: que el día de pago se
cuele en el ciclo que estás cer

Opción fin − 1 — el cierre de p

El 15 de septiembre pagas del 1septiembre no se paga.

Ese día 14 no se pierde — sigueanismo de arrastre lo recoge.Pero mira lo que pasa después:

┌──────────┬────────────────┬───────────────────────────┬──────┐
│   Pago   │ Fecha del pago │ Ras │
├──────────┼────────────────┼───────────────────────────┼──────┤
│ Bloque A │ 15 sep         │ 1   │
├──────────┼────────────────┼───────────────────────────┼──────┤
│ Bloque B │ 29 sep         │ 1   │
├──────────┼────────────────┼───────────────────────────┼──────┤                           │ Bloque C │ 13 oct         │ 2   │

Ese día 14 no se pierde — sigue con pago_id is null y el mecanismo de arrastre lo recoge. Pero mira lo que pasa después:

┌──────────┬────────────────┬───────────────────────────┬──────┐
│   Pago   │ Fecha del pago │ Rango real que se liquida │ Días │
├──────────┼────────────────┼───────────────────────────┼──────┤
│ Bloque A │ 15 sep         │ 1 – 13 sep                │ 13   │
├──────────┼────────────────┼───────────────────────────┼──────┤
│ Bloque B │ 29 sep         │ 14 – 27 sep               │ 14   │
├──────────┼────────────────┼───────────────────────────┼──────┤                           │ Bloque C │ 13 oct         │ 2   │
├──────────┼────────────────┼───────────────────────────┼──────┤                           │ Bloque D │ 27 oct         │ 1   │
└──────────┴────────────────┴───────────────────────────┴──────┘                           
A partir del segundo pago, ningún recibo coincide nunca con ningún bloque oficial. Todos vadesplazados un día y todos cruzues.
                                                                                           Por qué esto importa más de lo
                                                                                           El documento dedica una secciónas atrasados o de más») almecanismo de arrastre, y lo presenta como algo excepcional: alguien que faltó el día de la liquidación, o un ciclo en el qa de «la etiqueta del períodonunca miente» existe para que, cuando eso ocurra, el recibo diga la verdad.

Con fin − 1, ese mecanismo excepcional se dispara en todos los ciclos, para todas las
personas, para siempre. La etiq ya nunca dirá "del 1 al 14 deseptiembre". Dirá "del 28 de septiembre al 11 de octubre". Y entonces los bloques oficiales
dejan de significar nada en el sten sólo dentro de la base dedatos.

Un caso concreto de gente enfadada

Marcos trabaja únicamente el 14 de septiembre — ocho horas, 76 €.

Llega el 15, día de pago de la quincena. Con fin − 1, su cierre es el 13, así que Marcos no
tiene nada dentro del rango. Elshabilitado por la regla debloqueo de pago anticipado (sección 6 de control de pagos.md), y el sistema le dice
literalmente que no tiene nada ptiembre, catorce días despuésde haber trabajado, junto con la quincena siguiente.

Con fin, cobra sus 76 € el 15.

Lo único que justificaría fin − 1                                                           
Que el margen sea deliberado y operativo: que quien prepara la nómina necesite un día para  contar, cuadrar y sacar el efecos con un día de antelación. Sies eso, fin − 1 es correcto y el desplazamiento permanente es un precio asumido a sabiendas.
Si no es eso, la fórmula está mal escrita y lo que vale es la razón que la acompaña, que da fin.

---

2. El chofer del día

Aquí hay dos discrepancias distorque una es de cuánto cobra yla otra es de si queda rastro.

Discrepancia A: hoy el chofer cobra menos, no más

enviar_parte (0004_funciones.sql, dentro del bucle de jornadas):

case when (r->>'rol') = 'chofer' then v_tarifa_ch else t.tarifa_hora end

La tarifa de chofer sustituye la tarifa de la persona ese día. No suma nada.

Con ajustes.tarifa_chofer = 10,00 €:

┌────────────────┬───────────┬──────────────────┬───────────────────────┬────────────┐
│    Persona     │ Su tarifa │ nduce (8 h) │ Diferencia │
├────────────────┼───────────┼──────────────────┼───────────────────────┼────────────┤
│ Juan, peón     │ 9,50      │             │ +4,00 €    │
├────────────────┼───────────┼──────────────────┼───────────────────────┼────────────┤
│ Ana, encargada │ 12,00     │             │ −16,00 €   │
└────────────────┴───────────┴──────────────────┴───────────────────────┴────────────┘

A Ana conducir le cuesta dinero. Cada vez que coge el volante pierde 16 €. Nadie con tarifa
por encima de 10 €/h querrá conevisa su recibo, tiene una queja legítima.

Y el documento está de tu lado aquí, aunque de pasada: dice «alguien que además de su trabajo normal maneja la furgon de chofer es un plus encima desus horas, no un reemplazo de su tarifa. Hoy es un reemplazo.

Esto lo considero un error del código con o sin el resto de la reforma.

Discrepancia B: el documento quiere que se borre al pagarlo

Esa es la parte que sí necesita tu decisión. El documento pide tres cosas:

▎ No se acumula por ciclos · Es puramente informativo, nunca aparece en totales pendientes
▎ ni en listas de pago · Al pag en vez de marcarse comoliquidados

Casos concretos de lo que ocurre con eso:

Pago duplicado indetectable. El martes pagas a Juan sus 10 € de chofer. Las filas se boEl miércoles abres la misma pane. No hay forma de distinguirentre «ese día se pagó» y «ese día nadie registró que condujera». Le pagas otra vez. Noqueda rastro de ninguno de los
                                                                                       Pregunta sin respuesta posible.os gastado en choferes?». No hay filas, no hay entrada en pagos, no hay nada en auditoria. La cifra no existe en ningún sitio.

Reclamación sin defensa. Un choconduciendo sin cobrar. No haynada contra lo que contrastarlo, en ninguna dirección — ni para darle la razón ni para
quitársela.

Contradice la migración 0009. Eo para lo contrario:trg_proteger_liquidado impide borrar o modificar cualquier cosa ya liquidada, y el criterio que dejaste escrito fue «liquidste sería el único concepto dedinero del sistema que hace lo opuesto.                                                     
Las tres formas posibles                                                                    
┌─────────────────────┬────────────────────────────────┬─────────────┬─────────────────┐     │                     │ Cuánto Queda    │  ¿Entra en su   │
│                     │          conducir 8 h          │   rastro?   │     nómina?     │     ├─────────────────────┼─────────────────┼─────────────────┤
│ A — hoy             │ 80,00 € (pierde 16)            │ Sí          │ Sí              │     ├─────────────────────┼─────────────────┼─────────────────┤
│ B — el documento    │ 10,00 € aparte, + 96,00 € de   │ No, se      │ No, va aparte   │     │                     │ sus horra       │                 │
├─────────────────────┼────────────────────────────────┼─────────────┼─────────────────┤     │ C — plus dentro del │ 96,00 €         │ Sí              │
│  ciclo              │                                │             │                 │     └─────────────────────┴─────────────────┴─────────────────┘
                                                                                             C es lo que creo que quiere dece «además de su trabajo normal», y es el cambio más pequeño de los tres: una columna plus_chofer en jornadas, sumada en       v_jornadas_detalle, y quitar el pantalla nueva, sin flujonuevo, sin borrar nada.                                                                     
---                                                                                         
3. La baja                                                                                  
Aquí también hay dos mitades, y sólo una necesita que decidas.                              
La mitad que arreglo digas lo que digas                                                     
dar_baja_trabajador() hoy hace esto y nada más:                                             
update trabajadores set activo = false, baja_at = now() where ...                            update pines_encargado set acti
update perfiles set activo = false where ...                                                
No liquida. Caso concreto:                                                                  
Pedro tiene 6 jornadas pendientes (420 €) y 100 € de adelantos. Le debes 320 €. El día 20 le das de baja.

1. trabajadores.activo = false.
2. v_saldo_trabajador filtra where t.activo → la fila de Pedro desaparece de la vista.   3. useEstajos carga trabajadoreedro desaparece de todas laspantallas.                                                                            4. Sus 6 jornadas siguen ahí, cen ningún total. No aparecen enninguna planilla. No hay pantalla desde la que pagárselas.                            
Le debes 320 € y no hay forma de pagárselos por la aplicación. Habría que reactivarlo a mpor SQL. Y si nadie se da cuentan de existir en todos losinformes.                                                                                
El arreglo es llamar a liquidar_trabajador(p_id, null, false) antes de desactivar. Eso   además cierra el agujero del wheda nada pendiente, da igual que la fila desaparezca de la vista. Igual para dar_baja_vehiculo.                           
La mitad que sí decides: ¿borrar la entidad?                                             
El documento dice «borra a la entidad del sistema en la misma operación». Con el esquema actual eso no se puede hacer si. Lo que hay en 0002_tablas.sql:

┌──────────────────────────────────────────────────────────┐
│           Referencia            │   Regla actual   │    Qué pasa al borrar a Pedro    │
├──────────────────────────────────────────────────────────┤
│ pagos.trabajador_id             │ on delete        │ El DELETE falla si alguna vez    │
│                                                          │
├─────────────────────────────────┼──────────────────┼──────────────────────────────────┤
│ jornadas.trabajador_id       LETE falla si tiene         │
│                                 │ restrict         │ jornadas                         │
├──────────────────────────────────────────────────────────┤
│ listas_pago_items.trabajador_id │ on delete        │ El DELETE falla si salió en una  │
│                                                          │
├─────────────────────────────────┼──────────────────┼──────────────────────────────────┤
│ adelantos.trabajador_id      rran, incluidos los ya      │
│                                 │ cascade          │ liquidados                       │
└──────────────────────────────────────────────────────────┘

O sea: para cumplir el documenttrict a cascade, y entonces:

- Se van los recibos. pagos es ue a Pedro se le pagó. Lasplanillas que firmó quedan sin contrapartida en la base.
- Las listas de pago dejan de ccalculó sumando los items. Siborras el item de Pedro, el total ya no coincide con sus filas y no hay explicación de po  qué.
- Los adelantos ya liquidados se borran en cascada (esa FK ya es cascade hoy). Queda un pag  con total_adelantos = 100,00 ten. El neto de ese recibo pasa a ser indefendible.                                                                      - El coste histórico de la nómitotal del mes pasado cambiadespués de haberlo cerrado, cada vez que das de baja a alguien.                          
Y con las furgonetas es peor, porque plazas_vehiculo.vehiculo_id ya es on delete cascade:  borrar una furgoneta destruiríao de producción, incluidos losdías ya liquidados.                                                                        
Frente a eso, la baja lógica: Pedro desaparece de todas las pantallas exactamente igual quesi lo borraras (ya lo hace hoy)l único coste es una fila entrabajadores con activo = false.                                                           
Nota: esta es la segunda vez que este diseño te pide lo mismo. En el informe anterior lo   puse bajo «lo que no construiría nómina sin recibos no responde a una inspección ni a una reclamación del propio trabajador. Si me dices que lo construya, lo construyo — pero quería que  misma decisión dos veces.
