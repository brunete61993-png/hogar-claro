# Arquitectura — Hogar Claro

Versión para un solo hogar de dos personas, sin backend propio.

## Decisiones

| Tema | Decisión | Por qué |
|---|---|---|
| Usuarios | Cuentas creadas en la consola de Firebase; registro público desactivado | Dos personas fijas: no hacen falta invitaciones ni roles. Nadie más puede entrar. |
| Hogar | Único, colecciones en la raíz de Firestore | Más simple; las reglas solo exigen sesión iniciada. |
| Backend | Sin Cloud Functions | Plan Spark gratuito, sin tarjeta ni claves de servicio. |
| Totales | La app los actualiza en el mismo lote atómico que cada gasto, con `FieldValue.increment` | El panel lee un documento por mes; los incrementos no pierden sumas si los dos cargan a la vez, incluso sin conexión. |
| Dinero | Enteros en centésimos | Sin errores de redondeo en los saldos. |
| Sin conexión | Caché persistente de Firestore; las escrituras no esperan al servidor | Se puede cargar un gasto en el súper sin señal. |
| Consultas | Solo igualdad por `monthKey`, orden en el dispositivo | No requiere índices compuestos (nada que configurar). |
| Plataformas | Flutter | Android ahora; iPhone/Web/Windows reutilizan el código. |

## Datos (Firestore)

```
members/{uid}          displayName, email
expenses/{id}          description, merchant, category, amountMinor, currency,
                       date, monthKey "YYYY-MM", kind, splitMode,
                       purchasedBy, paidBy, participants[], shares{uid: centésimos},
                       createdBy/At, updatedBy/At
settlements/{id}       fromUid, toUid, amountMinor, date, monthKey, note
monthlyStats/{YYYY-MM} totalMinor, expenseCount, byCategory{}, paidBy{}, consumedBy{}, net{}
ledger/state           net{uid}  (saldo acumulado de todos los meses)
```

## Balances

Por cada gasto, quien pagó suma el total y cada participante resta su parte:
`net = pagado − lo que le tocaba ± pagos entre integrantes`. Positivo: le deben; negativo: debe.

- **Compartido:** entre los elegidos, en partes iguales, porcentajes o importes.
- **Individual:** todo para una persona (aunque haya pagado la otra).
- **Familiar:** entre todos los integrantes.

Ejemplo: Bruno aporta $12.000 y María $8.000 en gastos 50/50 → Bruno +2.000, María −2.000 → "María le debe $2.000 a Bruno".

Al editar, la app aplica `después − antes` a los totales; al borrar, resta el aporte. La lógica está en `lib/features/balance/domain/aggregation.dart` y cubierta por `test/aggregation_test.dart`.

## Próximas fases

1. Tickets: foto o galería → Firebase Storage, OCR con ML Kit en el teléfono (comercio, fecha, total, productos) y sugerencia de carga.
2. Listas de compras con sugerencias según lo que compran seguido; presupuestos.
3. Servicios (UTE, OSE, Antel, alquiler, Contribución, tarjetas) y calendario con recordatorios.
4. Preguntas sobre los gastos ("¿cuánto gastamos en súper este mes?") y exportación a Excel, PDF y CSV.
