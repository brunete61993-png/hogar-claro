# Arquitectura — Hogar Claro

Versión para un solo hogar de dos personas, sin backend propio.

## Decisiones

| Tema | Decisión | Por qué |
|---|---|---|
| Usuarios | Cuentas creadas en la consola de Firebase; registro público desactivado | Dos personas fijas: no hacen falta invitaciones ni roles. Nadie más puede entrar. |
| Hogar | Único, colecciones en la raíz de Firestore | Más simple; las reglas solo exigen sesión iniciada. |
| Backend | Sin Cloud Functions | Plan Spark gratuito, sin tarjeta ni claves de servicio. |
| Totales | La app los actualiza en el mismo lote atómico que cada gasto o ingreso, con `FieldValue.increment` | El panel lee un documento por mes; los incrementos no pierden sumas si los dos cargan a la vez, incluso sin conexión. |
| Dinero | Enteros en centésimos | Sin errores de redondeo en los saldos. |
| Sin conexión | Caché persistente de Firestore; las escrituras no esperan al servidor | Se puede cargar un gasto en el súper sin señal. |
| Consultas | Solo igualdad por `monthKey`, orden en el dispositivo | No requiere índices compuestos (nada que configurar). |
| Plataformas | Flutter | Android ahora; iPhone/Web/Windows reutilizan el código. |

## Datos (Firestore)

```
members/{uid}          displayName, email
expenses/{id}          description, merchant, category, amountMinor, currency,
                       date, monthKey "YYYY-MM", paidBy, createdBy/At, updatedBy/At
incomes/{id}           description, type (salary|extra|other), amountMinor,
                       memberUid, date, monthKey, createdBy/At, updatedBy/At
monthlyStats/{YYYY-MM} totalMinor, expenseCount, byCategory{}, paidBy{},
                       incomeMinor, incomeBy{}
```

## Balance

Es el presupuesto de la casa, no un reparto entre personas:

`lo que queda = ingresos del mes − gastos del mes` · `ahorro % = lo que queda / ingresos`

Por persona se muestra cuánto ingresó y cuánto gastó, sin calcular deudas. Los sueldos se pueden repetir del mes anterior con un toque.

Al guardar, editar o borrar un gasto o ingreso, la app aplica `después − antes` a `monthlyStats` en el mismo lote. La lógica está en `lib/features/balance/domain/aggregation.dart` y cubierta por `test/aggregation_test.dart`.

## Próximas fases

1. Tickets: foto o galería → Firebase Storage, OCR con ML Kit en el teléfono (comercio, fecha, total, productos) y sugerencia de carga.
2. Listas de compras con sugerencias según lo que compran seguido; presupuestos.
3. Servicios (UTE, OSE, Antel, alquiler, Contribución, tarjetas) y calendario con recordatorios.
4. Preguntas sobre los gastos ("¿cuánto gastamos en súper este mes?") y exportación a Excel, PDF y CSV.
