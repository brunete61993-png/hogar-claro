import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/v2";
import { onDocumentWritten } from "firebase-functions/v2/firestore";

import {
  Contribution,
  expenseContribution,
  isEmpty,
  mergeByMonth,
  negate,
  settlementContribution,
  validateExpense,
} from "./shared/balance";

/**
 * Agregados incrementales: cada alta/edición/baja de un gasto o pago aplica
 * un delta (después − antes) a:
 *   households/{hid}/monthlyStats/{YYYY-MM}  → panel y gráficos (1 lectura/mes)
 *   households/{hid}/ledger/state            → saldo acumulado (1 lectura)
 *
 * Los triggers de Firestore pueden ejecutarse más de una vez para el mismo
 * evento; por eso cada delta se aplica en una transacción que registra el
 * id del evento y lo saltea si ya fue procesado (idempotencia).
 */

const PROCESSED_TTL_DAYS = 7;

type Extract = (data: Record<string, unknown> | undefined) => Contribution | null;

async function applyDelta(
  householdId: string,
  eventId: string,
  before: Contribution | null,
  after: Contribution | null,
): Promise<void> {
  const parts = [before ? negate(before) : null, after].filter(
    (c): c is Contribution => c !== null,
  );
  const deltas = [...mergeByMonth(parts).values()].filter((c) => !isEmpty(c));
  if (deltas.length === 0) return;

  const db = getFirestore();
  const household = db.doc(`households/${householdId}`);
  const marker = household.collection("_processedEvents").doc(eventId);

  await db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return;

    const inc = (m: Record<string, number>) =>
      Object.fromEntries(
        Object.entries(m).map(([k, v]) => [k, FieldValue.increment(v)]),
      );
    // Un mismo evento puede tocar dos meses (cambio de fecha): el ledger
    // recibe la suma de ambos deltas.
    const ledgerNet: Record<string, number> = {};
    for (const delta of deltas) {
      tx.set(
        household.collection("monthlyStats").doc(delta.monthKey),
        {
          totalMinor: FieldValue.increment(delta.totalMinor),
          expenseCount: FieldValue.increment(delta.expenseCount),
          byCategory: inc(delta.byCategory),
          paidBy: inc(delta.paidBy),
          consumedBy: inc(delta.consumedBy),
          net: inc(delta.net),
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      for (const [uid, v] of Object.entries(delta.net)) {
        ledgerNet[uid] = (ledgerNet[uid] ?? 0) + v;
      }
    }
    tx.set(
      household.collection("ledger").doc("state"),
      { net: inc(ledgerNet), updatedAt: FieldValue.serverTimestamp() },
      { merge: true },
    );
    tx.set(marker, {
      // Política TTL sobre `expireAt` (ver README) para limpiar marcadores.
      expireAt: Timestamp.fromMillis(Date.now() + PROCESSED_TTL_DAYS * 86_400_000),
    });
  });
}

function makeTrigger(collection: string, extract: Extract) {
  return onDocumentWritten(
    { document: `households/{hid}/${collection}/{docId}`, retry: true },
    async (event) => {
      const hid = event.params.hid;
      const beforeData = event.data?.before.data();
      const afterData = event.data?.after.data();
      await applyDelta(hid, event.id, extract(beforeData), extract(afterData));

      // Marca de integridad visible en la app (solo gastos).
      if (collection === "expenses" && afterData && event.data?.after.exists) {
        const result = validateExpense(afterData);
        const desired = result.ok ? null : "invalid";
        const current = (afterData.integrity as string | undefined) ?? null;
        if (desired !== current) {
          if (!result.ok) {
            logger.warn("Gasto inconsistente", { hid, id: event.params.docId, reason: result.reason });
          }
          // Esta escritura vuelve a disparar el trigger, pero el delta es 0
          // (la validez no cambia) y `desired === current` corta el ciclo.
          await event.data.after.ref.update({
            integrity: desired ?? FieldValue.delete(),
          });
        }
      }
    },
  );
}

export const onExpenseWritten = makeTrigger("expenses", expenseContribution);
export const onSettlementWritten = makeTrigger("settlements", settlementContribution);
