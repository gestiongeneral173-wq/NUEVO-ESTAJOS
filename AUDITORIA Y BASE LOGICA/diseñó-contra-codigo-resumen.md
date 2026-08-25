El resumen: 18 se cumplen · 9 están mejor así · 11 faltan · 4 no las construiría nunca.

Lo primero que hay que saber

Ese documento describe otro sistema. No es una desviación de detalle, son tres divergencias de fondo:

1. El PIN es de la furgoneta, rota cada 24 h y abre un turno. En lo construido el PIN es de la persona, dura 30 días y abre la aplicación. No existe autorregistro, ni login por teléfono, ni QR.
2. El día se registra abriendo y cerrando un turno, con filas a medias y fecha_trabajo en NULL. En lo construido el parte se envía entero de una vez.
3. Dar de baja es DELETE físico en cascada — y se lleva por delante los recibos de pago. En lo construido es baja lógica.

La segunda divergencia hace que media docena de reglas del documento no se puedan ni cumplir ni incumplir: hablan de estados que no existen. Todo el andamiaje de «no borres una furgoneta con jornada activa» resuelve un fallo que el parte atómico no tiene — y que, para su mérito, el propio documento detecta y parchea.

Lo que sí se cumple

Lo importante: todo el núcleo del dinero está como se diseñó. El pago es una resta y nunca una suma; la furgoneta se cobra multiplicando plazas por día y no con una tarifa fija; liquidar sella en vez de borrar; la tarifa se copia en vez de referenciarse. Y la inmutabilidad de lo liquidado, que el documento exige, la implementamos la semana pasada sin conocerlo — la migración 0009 cumple una regla que llevaba escrita todo este tiempo.

Lo que falta y sí construiría

El de más valor: liquidar debería filtrar por el rango del ciclo. Eso responde la pregunta que te dejé abierta en el otro documento — el diseño dice explícitamente «dentro del rango fecha_inicio_ciclo–fecha_cierre_ciclo». Hoy se barre todo lo pendiente, así que una quincena impagada entra en la siguiente con la etiqueta equivocada. Es el único hueco que afecta a un papel que se le entrega a una persona.

Después: el CHECK de que una jornada no sea cero horas y cero destajo; la purga a 60 días (que el documento repite en nueve tablas y no existe); el borrado de temporales a la 1:00 AM; y poder editar la tarifa de un temporal suelto — la columna existe y se rellena, pero el front la descarta al cargarla. Sospecho que es parte de lo que te hizo decir que la tarifa de temporales no se actualizaba: yo arreglé la general, la individual sigue sin existir.

Lo que no construiría

El borrado en cascada de los recibos de pago. La regla del documento —«al no existir ya en el sistema, no tiene sentido conservar historial»— es al revés de como funciona una nómina: sin recibos no respondes a una inspección ni a una reclamación del propio trabajador.

Necesito que decidas una cosa

El documento dice que la lista de pago aplica únicamente a empleados quincenales — la tabla se llama Lista_Pago_quincenal. La semana pasada la habilité también para el mensual porque me dijiste que no había forma de pagar a los mensuales en lista. No conocía este documento.

Si la restricción es deliberada (tiene sentido: repartir efectivo en mano por un tercero puede ser una práctica sólo quincenal), lo revierto en cinco minutos. Si era una limitación heredada de cuando sólo había quincenales, lo dejo. Dime cuál.