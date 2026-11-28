import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  expenseContribution,
  mergeByMonth,
  negate,
  settlementContribution,
  simplify,
  validateExpense,
} from "./balance";

const expense = (over: Record<string, unknown> = {}) => ({
  amountMinor: 100000,
  paidBy: "bruno",
  monthKey: "2026-11",
  category: "supermarket",
  shares: { bruno: 50000, maria: 50000 },
  ...over,
});

describe("validateExpense", () => {
  it("acepta un gasto consistente", () => {
    assert.deepEqual(validateExpense(expense()), { ok: true });
  });
  it("rechaza partes que no suman el total", () => {
    assert.equal(validateExpense(expense({ shares: { bruno: 1 } })).ok, false);
  });
  it("rechaza importes no enteros o negativos", () => {
    assert.equal(validateExpense(expense({ amountMinor: 10.5 })).ok, false);
    assert.equal(validateExpense(expense({ shares: { a: 100001, b: -1 } })).ok, false);
  });
  it("rechaza monthKey mal formado", () => {
    assert.equal(validateExpense(expense({ monthKey: "2026-13" })).ok, false);
  });
});

describe("expenseContribution", () => {
  it("ejemplo de la especificación: $1.000 entre Bruno y María", () => {
    const c = expenseContribution(expense())!;
    assert.deepEqual(c.net, { bruno: 50000, maria: -50000 });
    assert.deepEqual(c.consumedBy, { bruno: 50000, maria: 50000 });
    assert.deepEqual(c.paidBy, { bruno: 100000 });
  });
  it("gasto individual pagado por otra persona", () => {
    const c = expenseContribution(expense({ shares: { maria: 100000 } }))!;
    assert.deepEqual(c.net, { bruno: 100000, maria: -100000 });
  });
  it("gasto inválido no aporta", () => {
    assert.equal(expenseContribution(expense({ shares: {} })), null);
  });
});

describe("balance de la especificación", () => {
  it("Bruno aportó 12.000 y María 8.000 → María debe 2.000", () => {
    const docs = [
      expense({ amountMinor: 1200000, paidBy: "bruno", shares: { bruno: 600000, maria: 600000 } }),
      expense({ amountMinor: 800000, paidBy: "maria", shares: { bruno: 400000, maria: 400000 } }),
    ];
    const month = mergeByMonth(docs.map((d) => expenseContribution(d)!)).get("2026-11")!;
    assert.equal(month.totalMinor, 2000000);
    assert.deepEqual(month.paidBy, { bruno: 1200000, maria: 800000 });
    assert.deepEqual(simplify(month.net), [{ from: "maria", to: "bruno", amountMinor: 200000 }]);
  });
});

describe("deltas", () => {
  it("editar un gasto aplica después − antes", () => {
    const before = expenseContribution(expense())!;
    const after = expenseContribution(expense({ amountMinor: 120000, shares: { bruno: 60000, maria: 60000 } }))!;
    const delta = mergeByMonth([negate(before), after]).get("2026-11")!;
    assert.equal(delta.totalMinor, 20000);
    assert.equal(delta.expenseCount, 0);
    assert.deepEqual(delta.net, { bruno: 10000, maria: -10000 });
  });
  it("cambiar de mes resta en uno y suma en el otro", () => {
    const before = expenseContribution(expense())!;
    const after = expenseContribution(expense({ monthKey: "2026-12" }))!;
    const deltas = mergeByMonth([negate(before), after]);
    assert.equal(deltas.get("2026-11")!.totalMinor, -100000);
    assert.equal(deltas.get("2026-12")!.totalMinor, 100000);
  });
  it("un pago entre integrantes salda la deuda", () => {
    const debt = expenseContribution(expense())!.net; // maria −50000
    const pay = settlementContribution({
      fromUid: "maria", toUid: "bruno", amountMinor: 50000, monthKey: "2026-11",
    })!;
    const result = mergeByMonth([
      { ...pay, net: debt },
      pay,
    ]).get("2026-11")!;
    assert.deepEqual(result.net, {});
    assert.deepEqual(simplify(result.net), []);
  });
  it("rechaza pagos a uno mismo", () => {
    assert.equal(
      settlementContribution({ fromUid: "a", toUid: "a", amountMinor: 1, monthKey: "2026-11" }),
      null,
    );
  });
});

describe("simplify", () => {
  it("salda tres personas con a lo sumo dos transferencias", () => {
    const net = { a: 6000, b: -2000, c: -4000 };
    const debts = simplify(net);
    assert.ok(debts.length <= 2);
    const after: Record<string, number> = { ...net };
    for (const d of debts) {
      after[d.from] += d.amountMinor;
      after[d.to] -= d.amountMinor;
    }
    assert.ok(Object.values(after).every((v) => v === 0));
  });
});
