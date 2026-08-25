# Cómo funciona el control de pagos y ciclos

## Idea general

El sistema no paga "por mes calendario". Funciona con **ciclos rodantes**: bloques de
duración fija (14 días para quincenal, 30 días para mensual) que se van encadenando uno
detrás de otro sin parar y sin reiniciarse cada mes. Cada bloque acumula trabajo durante
su duración, y el día de pago de un bloque es, automáticamente, el primer día del bloque
siguiente. No existe ningún día suelto que quede fuera de todos los bloques — cualquier
fecha, sin excepción, cae dentro de exactamente un bloque.

## Qué días se pagan en cada ciclo

Cada bloque tiene dos límites que cumplen funciones distintas:

- **El cierre completo del bloque**: el último día que ese bloque acumula trabajo. Esto es
  solo informativo, se usa para reportes o planillas que quieren mostrar todo el bloque
  activo tal cual está avanzando.
- **El cierre real para efectos de pago**: dos días antes del inicio del bloque siguiente.
  Este es el límite que de verdad se usa para decidir qué se puede cobrar ahora mismo.

La razón de tener dos límites distintos: el día en que se paga un ciclo es, por decisión de
negocio, el primer día del ciclo *siguiente*. Cualquier jornada trabajada o adelanto dado
justo ese día de pago no debe entrar en el ciclo que se está cerrando — entra en el ciclo
nuevo que recién empieza. Sin esta distinción, ese día se colaría por error dentro del ciclo
que ya se dio por cerrado.

Esta misma regla se aplica de manera uniforme a todos los conceptos que dependen del ciclo:
horas trabajadas, destajo, adelantos, saldo neto. La única excepción intencional es el
proceso de "dar de baja" a alguien, que por diseño liquida absolutamente todo lo pendiente
sin importar la fecha, porque es una liquidación forzada y no un pago de rutina.

## Qué ciclo se puede pagar en un momento dado

No se paga simplemente "el ciclo de hoy". La regla es: **un solo ciclo abierto a la vez para
toda la nómina de ese tipo de pago.**

El sistema busca, entre todas las personas de ese tipo de pago, cuál es el ciclo más antiguo
que todavía tiene algo sin liquidar. Ese es el único ciclo que se puede pagar en ese momento
— aunque otras personas ya tengan trabajo registrado en ciclos más recientes, ese trabajo
queda bloqueado y no se puede cobrar todavía. Solo cuando ese ciclo viejo queda completamente
saldado para todos, el sistema permite avanzar al siguiente.

Además, llegar a saldo cero no es suficiente por sí solo para que el sistema avance de ciclo:
hace falta que alguien con permisos confirme explícitamente que ese ciclo quedó pagado y
cerrado. Hasta esa confirmación, el sistema sigue mostrando ese ciclo como el vigente, incluso
si ya está en cero, en vez de saltar automáticamente al que sigue.

## Qué pasa si hay varios ciclos pasados acumulados, no solo uno

No es raro que se acumule más de un ciclo sin pagar: pasan dos o tres quincenas y nadie
cerró ninguna. En ese caso el sistema no los trata como cosas separadas que haya que ir
resolviendo una por una en pantalla — los junta todos bajo el mismo criterio del punto
anterior. Mientras exista una sola persona con algo pendiente del ciclo más viejo de todos,
ese es "el ciclo a pagar" para toda la nómina de ese tipo, sin importar cuántos ciclos más
recientes ya estén resueltos para otras personas.

Hay además una capa extra de control pensada específicamente para esta situación: un ciclo
puede llegar a saldo cero (todos cobraron) y aun así seguir "abierto" en el sistema si nadie
confirmó administrativamente que ya cerró. Si se acumulan varios ciclos que ya están en cero
pero ninguno fue confirmado, el sistema no salta directo al más reciente — se queda mostrando
el más viejo sin confirmar, y obliga a pasar por cada uno, uno a la vez, en orden cronológico,
antes de dejar avanzar al siguiente. Esto evita que un cierre administrativo se salte pasos o
se pierda de vista un ciclo viejo que en los hechos ya se pagó pero nadie marcó como cerrado.

## Qué pasa con ciclos nuevos que quedan fuera del ciclo que se está pagando

El trabajo no se detiene mientras haya un ciclo viejo sin resolver. Un trabajador puede seguir
registrando jornadas o recibiendo adelantos con total normalidad aunque el ciclo anterior
siga sin cerrarse — nada en el sistema se lo impide. Ese trabajo más nuevo se guarda
igual que cualquier otro.

Lo que cambia es que ese trabajo queda **invisible para efectos de pago** mientras el ciclo
viejo siga pendiente: no se puede cobrar todavía, no aparece en el monto a pagar y el botón
de pago no lo incluye, porque el corte de fecha real que se usa para calcular qué se puede
liquidar sigue anclado al ciclo viejo sin resolver, no al trabajo más reciente que ya existe
en el sistema.

Cuando el ciclo viejo finalmente se liquida y se confirma como cerrado, el sistema avanza al
siguiente ciclo pendiente. En ese momento, ese trabajo que había quedado "esperando" se
evalúa de nuevo con las reglas normales: si para entonces ya es lo bastante viejo como para
pertenecer a un ciclo ya cerrado, se vuelve pagable de inmediato (como cualquier otro
atrasado); si todavía cae dentro del bloque en curso, sigue esperando su turno con
normalidad, sin necesitar ningún tratamiento especial por haber estado "bloqueado" antes.

Un punto importante: este bloqueo es **global por tipo de pago, no por persona individual**.
Si un trabajador tiene todo al día pero otro trabajador del mismo tipo de pago (por ejemplo,
ambos quincenales) todavía debe un ciclo viejo, ninguno de los dos puede cobrar el ciclo
nuevo. El sistema trata a toda la nómina de ese tipo de pago como una sola unidad que avanza
junta, ciclo por ciclo — no permite que unas personas "se adelanten" mientras otras se quedan
atrás en el mismo tipo de pago.

## Qué pasa con los días atrasados o "de más"

Este es el punto más delicado: cuando una persona se queda sin cobrar un ciclo completo (por
ejemplo, faltó a que la liquidaran, o no había efectivo disponible ese día), sus días
pendientes de ese ciclo no se pierden ni quedan huérfanos. Simplemente se suman a lo que se
recoge la próxima vez que se liquide, sin importar cuántos ciclos atrás vengan acumulados.

Esto se resuelve con dos mecanismos combinados:

1. **El monto siempre es correcto.** Al momento de pagar, se recoge absolutamente todo lo
   pendiente hasta el cierre real del ciclo que se está liquidando — sin importar si ese
   trabajo pendiente viene de un solo ciclo atrasado o de varios acumulados uno tras otro.
   Nada queda fuera del cálculo del total a pagar.

2. **La etiqueta del período nunca miente.** Es tentador simplemente decir "esto se pagó en
   el ciclo actual" y anotar como fecha de inicio el inicio oficial del ciclo que se está
   cerrando. Pero eso sería falso si en realidad se arrastraban días de un ciclo más viejo.
   Por eso, la fecha de inicio que se registra junto con el pago no es la fecha oficial del
   ciclo — es la fecha real más antigua entre todo lo que efectivamente se incluyó en ese
   pago. Si a alguien se le liquidan tres ciclos atrasados de una sola vez, el registro del
   pago queda marcado desde el inicio del más viejo de los tres, no desde el inicio del
   ciclo actual.

Con estos dos mecanismos juntos: el total pagado siempre es exacto, y además cualquiera que
revise después el historial de pagos puede confiar en que el rango de fechas anotado
corresponde a la realidad de lo que se cobró, no a una etiqueta genérica del ciclo en curso.

## Lo que este enfoque todavía no resuelve

No existe, dentro de este esquema, una vista separada que muestre "cuánto se debe y de qué
período específico" desglosado ciclo por ciclo cuando hay arrastre acumulado. El arrastre
queda implícito dentro de los mismos totales generales de nómina pendiente, sin desglosar de
qué ciclo viene cada día atrasado. Si se necesita que alguien pueda ver, período por período,
qué quedó sin pagar y quién se lo debe, eso requiere una vista o reporte adicional que hoy no
existe — el saldo no desaparece de la deuda real, pero tampoco se puede consultar
desglosado por período sin construir algo nuevo para eso.

## Resumen del criterio de diseño

- Los ciclos se calculan como bloques que ruedan de forma continua, no como cortes de mes.
- Hay que distinguir siempre entre "el bloque completo" (informativo) y "lo que realmente se
  puede cobrar ya" (el límite real de pago, dos días antes de que empiece el bloque
  siguiente).
- Solo se puede tener un ciclo abierto para pago a la vez, para toda la nómina de ese tipo,
  y avanzar al siguiente requiere confirmación explícita, no solo saldo en cero.
- Los días atrasados nunca se pierden: se suman al siguiente pago, con el monto correcto y
  con la fecha de inicio del registro ajustada a la realidad de lo que se pagó, no a una
  etiqueta genérica del período actual.
- Si hay varios ciclos pasados acumulados, se tratan como un solo bloque pendiente hasta
  resolverlos todos, y confirmar cada uno como cerrado es un paso administrativo obligatorio,
  no automático por llegar a cero.
- El trabajo de ciclos nuevos sigue registrándose con normalidad aunque haya un ciclo viejo
  sin resolver, pero queda bloqueado para pago (no visible, no cobrable) hasta que ese ciclo
  viejo se cierre — y el bloqueo aplica a todo el tipo de pago en conjunto, no solo a la
  persona con el atraso.