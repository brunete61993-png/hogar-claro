/**
 * Lógica pura de balances (sin Firebase), espejo de
 * lib/features/balance/domain/balance.dart y split.dart en la app.
 * Todos los importes son enteros en unidades menores (centésimos).
 */

export type IntMap = Record<string, number>;

/** Aporte de un documento a los agregados de un mes. */
export interface Contribution {
  monthKey: string;
  totalMinor: number;
  expenseCount: number;
  byCategory: IntMap;
  paidBy: IntMap;
  consumedBy: IntMap;
  /** Positivo: le deben. Negativo: debe. */
  net: IntMap;
}

const MONTH_KEY = /^\d{4}-(0[1-9]|1[0-2])$/;
const isPositiveInt = (v: unknown): v is number =>
  typeof v === "number" && Number.isSafeInteger(v) && v > 0;
const isNonEmptyString = (v: unknown): v is string =>
  typeof v === "string" && v.length > 0;

export type ValidationResult =
  | { ok: true }
  | { ok: false; reason: string };

/**
 * Las reglas de Firestore no pueden sumar un mapa, así que la consistencia
 * de las partes se verifica acá. Un gasto inválido no suma a los balances.
 */
export function validateExpense(data: Record<string, unknown>): ValidationResult {
  const { amountMinor, shares, paidBy, monthKey, category } = data;
  if (!isPositiveInt(amountMinor)) return { ok: false, reason: "amountMinor" };
  if (!isNonEmptyString(paidBy)) return { ok: false, reason: "paidBy" };
  if (typeof monthKey !== "string" || !MONTH_KEY.test(monthKey)) {
    return { ok: false, reason: "monthKey" };
  }
  if (!isNonEmptyString(category)) return { ok: false, reason: "category" };
  if (typeof shares !== "object" || shares === null || Array.isArray(shares)) {
    return { ok: false, reason: "shares" };
  }
  const values = Object.values(shares as Record<string, unknown>);
  if (values.length === 0) return { ok: false, reason: "shares-empty" };
  let sum = 0;
  for (const v of values) {
    if (!isPositiveInt(v)) return { ok: false, reason: "share-value" };
    sum += v;
  }
  if (sum !== amountMinor) return { ok: false, reason: "share-sum" };
  return { ok: true };
}

export function expenseContribution(
  data: Record<string, unknown> | undefined,
): Contribution | null {
  if (!data || !validateExpense(data).ok) return null;
  const amount = data.amountMinor as number;
  const paidBy = data.paidBy as string;
  const shares = data.shares as IntMap;

  const net: IntMap = {};
  const consumedBy: IntMap = {};
  for (const [uid, share] of Object.entries(shares)) {
    consumedBy[uid] = share;
    net[uid] = (net[uid] ?? 0) - share;
  }
  net[paidBy] = (net[paidBy] ?? 0) + amount;

  return {
    monthKey: data.monthKey as string,
    totalMinor: amount,
    expenseCount: 1,
    byCategory: { [data.category as string]: amount },
    paidBy: { [paidBy]: amount },
    consumedBy,
    net,
  };
}

export function settlementContribution(
  data: Record<string, unknown> | undefined,
): Contribution | null {
  if (!data) return null;
  const { fromUid, toUid, amountMinor, monthKey } = data;
  if (
    !isNonEmptyString(fromUid) ||
    !isNonEmptyString(toUid) ||
    fromUid === toUid ||
    !isPositiveInt(amountMinor) ||
    typeof monthKey !== "string" ||
    !MONTH_KEY.test(monthKey)
  ) {
    return null;
  }
  // Quien paga reduce su deuda; quien cobra reduce su crédito.
  return {
    monthKey,
    totalMinor: 0,
    expenseCount: 0,
    byCategory: {},
    paidBy: {},
    consumedBy: {},
    net: { [fromUid]: amountMinor, [toUid]: -amountMinor },
  };
}

/** Invierte el signo de todos los valores (para restar un documento previo). */
export function negate(c: Contribution): Contribution {
  const neg = (m: IntMap): IntMap =>
    Object.fromEntries(Object.entries(m).map(([k, v]) => [k, -v]));
  return {
    monthKey: c.monthKey,
    totalMinor: -c.totalMinor,
    expenseCount: -c.expenseCount,
    byCategory: neg(c.byCategory),
    paidBy: neg(c.paidBy),
    consumedBy: neg(c.consumedBy),
    net: neg(c.net),
  };
}

/** Combina contribuciones del mismo mes, descartando ceros. */
export function mergeByMonth(contributions: Contribution[]): Map<string, Contribution> {
  const add = (a: IntMap, b: IntMap): IntMap => {
    const out: IntMap = { ...a };
    for (const [k, v] of Object.entries(b)) out[k] = (out[k] ?? 0) + v;
    for (const k of Object.keys(out)) if (out[k] === 0) delete out[k];
    return out;
  };
  const result = new Map<string, Contribution>();
  for (const c of contributions) {
    const prev = result.get(c.monthKey);
    result.set(
      c.monthKey,
      prev
        ? {
            monthKey: c.monthKey,
            totalMinor: prev.totalMinor + c.totalMinor,
            expenseCount: prev.expenseCount + c.expenseCount,
            byCategory: add(prev.byCategory, c.byCategory),
            paidBy: add(prev.paidBy, c.paidBy),
            consumedBy: add(prev.consumedBy, c.consumedBy),
            net: add(prev.net, c.net),
          }
        : { ...c, byCategory: add({}, c.byCategory), paidBy: add({}, c.paidBy),
            consumedBy: add({}, c.consumedBy), net: add({}, c.net) },
    );
  }
  return result;
}

export function isEmpty(c: Contribution): boolean {
  return (
    c.totalMinor === 0 &&
    c.expenseCount === 0 &&
    [c.byCategory, c.paidBy, c.consumedBy, c.net].every(
      (m) => Object.keys(m).length === 0,
    )
  );
}

export interface Debt {
  from: string;
  to: string;
  amountMinor: number;
}

/** Mismo algoritmo voraz y desempate que BalanceEngine.simplify en Dart. */
export function simplify(net: IntMap): Debt[] {
  const byAmount = (a: [string, number], b: [string, number]) =>
    b[1] - a[1] || (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
  const creditors = Object.entries(net).filter(([, v]) => v > 0).sort(byAmount);
  const debtors = Object.entries(net)
    .filter(([, v]) => v < 0)
    .map(([k, v]): [string, number] => [k, -v])
    .sort(byAmount);

  const result: Debt[] = [];
  let c = 0;
  let d = 0;
  while (c < creditors.length && d < debtors.length) {
    const pay = Math.min(creditors[c][1], debtors[d][1]);
    result.push({ from: debtors[d][0], to: creditors[c][0], amountMinor: pay });
    creditors[c][1] -= pay;
    debtors[d][1] -= pay;
    if (creditors[c][1] === 0) c++;
    if (debtors[d][1] === 0) d++;
  }
  return result;
}
