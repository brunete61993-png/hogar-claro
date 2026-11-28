# Arquitectura — Hogar Claro

## Decisiones principales

| Tema | Decisión | Por qué |
|---|---|---|
| Plataformas | Flutter, una sola base de código | Android ahora; iPhone, Web y Windows después sin reescribir. El shell ya cambia a `NavigationRail` en pantallas anchas. |
| Estado | Riverpod 2 (sin generación de código) | Inyección de dependencias testeable, streams reactivos de Firestore, sin `build_runner`. |
| Navegación | go_router con `StatefulShellRoute` | Rutas declarativas, redirecciones por sesión/hogar, deep links para web. |
| Dinero | Enteros en centésimos (`amountMinor`) | `double` acumula errores de redondeo; en balances eso termina en "debés $0,01". |
| Escritura de gastos | Directa a Firestore desde el cliente | Funciona **sin conexión** (supermercado sin señal): el SDK encola y sincroniza. Las reglas validan forma y permisos. |
| Membresía y roles | Solo vía Cloud Functions (callable) | Las reglas no pueden validar con seguridad que alguien se agregue a un hogar ajeno; además toca varios documentos en transacción. |
| Balances | Agregados incrementales en el servidor | Leer 1 documento por mes en lugar de cientos de gastos: más rápido y mucho más barato. |
| OCR (fase 2) | Google ML Kit en el dispositivo | Gratis, privado, funciona offline. Elección confirmada por el usuario. |

## Modelo de datos (Firestore)

```
users/{uid}                         displayName, email, createdAt
invites/{CODE}                      householdId, role, expiresAt, maxUses, uses   (solo servidor)

households/{hid}                    name, currency, ownerId,
                                    memberIds[]  ← consultas "mis hogares"
                                    roles{uid: admin|member|guest}  ← fuente de verdad de permisos
  members/{uid}                     displayName, email, role, active, joinedAt
  expenses/{eid}                    description, merchant, category, amountMinor, currency,
                                    date, monthKey "YYYY-MM", kind, splitMode,
                                    purchasedBy, paidBy, participants[], shares{uid: minor},
                                    createdBy/At, updatedBy/At, integrity?
  settlements/{sid}                 fromUid, toUid, amountMinor, date, monthKey, note
  monthlyStats/{YYYY-MM}            totalMinor, expenseCount, byCategory{}, paidBy{},
                                    consumedBy{}, net{}               (solo servidor)
  ledger/state                      net{uid: minor}  saldo acumulado  (solo servidor)
  _processedEvents/{eventId}        expireAt (TTL)  idempotencia      (solo servidor)
```

**Por qué subcolecciones por hogar:** aísla datos (las reglas resuelven permisos con un solo `get` del hogar, que Firestore cachea por solicitud), escala a millones de hogares sin puntos calientes y permite borrar un hogar completo con `recursiveDelete`.

**Por qué `monthKey`:** las consultas del mes usan igualdad + orden por fecha (un índice compuesto simple) y los agregados se indexan por mes.

## Semántica de balances

Para cada gasto: quien pagó suma el total; cada participante resta su parte.

```
net[uid] = Σ pagado − Σ parte que le tocaba ± pagos entre integrantes
```

- `net > 0`: le deben. `net < 0`: debe.
- La suma de todos los `net` de un hogar es siempre 0 (invariante, cubierta por tests).
- "Quién debe a quién" = `BalanceEngine.simplify(ledger.net)`: algoritmo voraz que salda todo con a lo sumo n − 1 transferencias.
- Ejemplo de la especificación: Bruno aporta $12.000, María $8.000, todo compartido 50/50 → Bruno +2.000, María −2.000 → "María le debe $2.000 a Bruno".

Tipos de gasto:

| Tipo | Participantes | Ejemplo |
|---|---|---|
| Compartido | los elegidos, en partes iguales, % o importes | Cena entre 2 de 4 |
| Individual | una persona (puede haberlo pagado otra) | María pagó la ropa de Bruno → Bruno le debe todo |
| Familiar | todos los integrantes con rol admin/miembro | Supermercado del mes |

El reparto garantiza que la suma de partes sea exactamente el total: los centésimos sobrantes se asignan de forma determinista (orden por uid, método del mayor resto para porcentajes).

## Flujo de un gasto

1. La app valida y calcula partes (`SplitCalculator`), escribe en la caché local y vuelve a la lista al instante.
2. Firestore sincroniza. Las reglas verifican rol, campos permitidos, tipos, que `monthKey` coincida con la fecha y que los participantes sean integrantes.
3. `onExpenseWritten` recalcula `después − antes`, aplica el delta a `monthlyStats` y `ledger` en una transacción y registra el id del evento (los triggers pueden repetirse: sin esto se contaría dos veces).
4. Si las partes no suman el total, marca `integrity: "invalid"` y el gasto no afecta balances; la app lo muestra tachado con "Revisar división".

## Seguridad

- Roles: **Administrador** (gestiona hogar, invita, cambia roles, elimina), **Miembro** (crea/edita sus gastos y pagos), **Invitado** (solo lectura). Aplicados en reglas y en funciones; la UI solo refleja.
- Un gasto lo edita/borra quien lo creó o un administrador.
- Invitaciones: código de 8 caracteres sin ambiguos, un solo uso, vence en 7 días.
- Siempre queda al menos un administrador; no se puede salir con saldo pendiente.
- Baja de cuenta dentro de la app (requisito de Google Play).
- Ex integrantes: se marcan `active: false` para conservar su nombre en el historial.

## Costos y rendimiento

- Panel del mes: 1 lectura (`monthlyStats`) + 1 (`ledger`) + 1 consulta de 6 meses.
- Lista de gastos: paginada de a 50 sobre un índice compuesto.
- Mapas (`shares`, `byCategory`, …) excluidos de indexación → escrituras más baratas.
- Marcadores de idempotencia con TTL de 7 días.
- Funciones en `southamerica-east1`, 256 MiB, `maxInstances` acotado.
- Caché offline ilimitada en el dispositivo.

## Hoja de ruta

| Fase | Contenido |
|---|---|
| **1 (este entregable)** | Cuentas, hogares, roles, invitaciones, gastos con división automática, balances, pagos entre integrantes, panel con gráficos, baja de cuenta. |
| 2 | Tickets: cámara/galería → Firebase Storage (reglas por hogar, compresión), OCR con ML Kit (comercio, fecha, total, productos) y sugerencia de carga. |
| 3 | Listas de compras inteligentes: historial de productos por hogar y sugerencias por frecuencia/recencia. Categorías personalizadas y presupuestos. |
| 4 | Calendario y servicios (UTE, OSE, Antel, alquiler, Contribución, tarjetas): vencimientos, estado, historial; notificaciones con FCM + funciones programadas. |
| 5 | Asistente del hogar sin IA externa: intenciones fijas ("¿cuánto gastamos en supermercado este mes?") resueltas sobre `monthlyStats`. Exportación a Excel, PDF y CSV. |
| 6 | iPhone, Web y Windows (ajustes de plataforma; la lógica ya es común). |
