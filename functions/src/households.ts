import { randomInt } from "node:crypto";

import { getAuth } from "firebase-admin/auth";
import {
  DocumentReference,
  FieldValue,
  Timestamp,
  Transaction,
  getFirestore,
} from "firebase-admin/firestore";
import { CallableRequest, HttpsError, onCall } from "firebase-functions/v2/https";

/**
 * Toda operación que cambia quién pertenece a un hogar pasa por acá: las
 * reglas de Firestore no pueden validar con seguridad que alguien se
 * agregue a un hogar ajeno, y estas operaciones tocan varios documentos
 * que deben cambiar juntos (transacción).
 */

type Role = "admin" | "member" | "guest";
const ROLES: readonly Role[] = ["admin", "member", "guest"];
const CURRENCIES = ["UYU", "USD"];
const MAX_MEMBERS = 20;
const MAX_HOUSEHOLDS_PER_USER = 10;
const INVITE_TTL_MS = 7 * 24 * 60 * 60 * 1000;
// Sin caracteres ambiguos (0/O, 1/I/L) para dictarlo por teléfono.
const CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const CODE_LENGTH = 8;

const callOptions = { enforceAppCheck: false, cors: true };

interface HouseholdDoc {
  name: string;
  currency: string;
  ownerId: string;
  memberIds: string[];
  roles: Record<string, Role>;
}

// ---------------------------------------------------------------------------
// Utilidades
// ---------------------------------------------------------------------------

function requireUid(req: CallableRequest): string {
  if (!req.auth) throw new HttpsError("unauthenticated", "Iniciá sesión para continuar.");
  return req.auth.uid;
}

function requireString(value: unknown, field: string, min = 1, max = 100): string {
  if (typeof value !== "string" || value.trim().length < min || value.trim().length > max) {
    throw new HttpsError("invalid-argument", `Dato inválido: ${field}.`);
  }
  return value.trim();
}

function requireRole(value: unknown): Role {
  if (!ROLES.includes(value as Role)) throw new HttpsError("invalid-argument", "Rol inválido.");
  return value as Role;
}

async function loadHousehold(tx: Transaction, ref: DocumentReference): Promise<HouseholdDoc> {
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError("not-found", "El hogar no existe.");
  return snap.data() as HouseholdDoc;
}

function assertAdmin(h: HouseholdDoc, uid: string): void {
  if (h.roles?.[uid] !== "admin") {
    throw new HttpsError("permission-denied", "Solo un administrador puede hacer esto.");
  }
}

function adminCount(h: HouseholdDoc): number {
  return Object.values(h.roles ?? {}).filter((r) => r === "admin").length;
}

async function displayNameOf(uid: string): Promise<{ displayName: string; email: string }> {
  const profile = await getFirestore().doc(`users/${uid}`).get();
  const data = profile.data();
  if (data?.displayName) return { displayName: data.displayName, email: data.email ?? "" };
  const user = await getAuth().getUser(uid);
  return {
    displayName: user.displayName ?? user.email?.split("@")[0] ?? "Integrante",
    email: user.email ?? "",
  };
}

function newCode(): string {
  let code = "";
  for (let i = 0; i < CODE_LENGTH; i++) code += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  return code;
}

// ---------------------------------------------------------------------------
// Callables
// ---------------------------------------------------------------------------

export const createHousehold = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const name = requireString(req.data?.name, "nombre", 2, 60);
  const currency = CURRENCIES.includes(req.data?.currency) ? req.data.currency : "UYU";
  const db = getFirestore();

  const owned = await db
    .collection("households")
    .where("memberIds", "array-contains", uid)
    .count()
    .get();
  if (owned.data().count >= MAX_HOUSEHOLDS_PER_USER) {
    throw new HttpsError(
      "resource-exhausted",
      `Podés pertenecer a ${MAX_HOUSEHOLDS_PER_USER} hogares como máximo.`,
    );
  }

  const profile = await displayNameOf(uid);
  const ref = db.collection("households").doc();
  const batch = db.batch();
  batch.set(ref, {
    name,
    currency,
    ownerId: uid,
    memberIds: [uid],
    roles: { [uid]: "admin" },
    createdAt: FieldValue.serverTimestamp(),
  });
  batch.set(ref.collection("members").doc(uid), {
    ...profile,
    role: "admin",
    active: true,
    joinedAt: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  return { householdId: ref.id };
});

export const createInvite = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const householdId = requireString(req.data?.householdId, "hogar");
  const role = requireRole(req.data?.role ?? "member");
  const db = getFirestore();
  const householdRef = db.doc(`households/${householdId}`);

  return db.runTransaction(async (tx) => {
    const household = await loadHousehold(tx, householdRef);
    assertAdmin(household, uid);
    if (household.memberIds.length >= MAX_MEMBERS) {
      throw new HttpsError("failed-precondition", `El hogar ya tiene ${MAX_MEMBERS} integrantes.`);
    }
    // Reintenta ante la (improbable) colisión: 31^8 ≈ 8,5 × 10^11 códigos.
    for (let attempt = 0; attempt < 5; attempt++) {
      const code = newCode();
      const inviteRef = db.doc(`invites/${code}`);
      if ((await tx.get(inviteRef)).exists) continue;
      const expiresAt = Date.now() + INVITE_TTL_MS;
      tx.set(inviteRef, {
        householdId,
        householdName: household.name,
        role,
        createdBy: uid,
        createdAt: FieldValue.serverTimestamp(),
        expiresAt: Timestamp.fromMillis(expiresAt),
        maxUses: 1,
        uses: 0,
      });
      return { code, role, expiresAt };
    }
    throw new HttpsError("aborted", "No se pudo generar el código. Probá de nuevo.");
  });
});

export const acceptInvite = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const code = requireString(req.data?.code, "código", CODE_LENGTH, CODE_LENGTH).toUpperCase();
  const db = getFirestore();
  const inviteRef = db.doc(`invites/${code}`);
  const profile = await displayNameOf(uid);

  return db.runTransaction(async (tx) => {
    const inviteSnap = await tx.get(inviteRef);
    const invite = inviteSnap.data();
    if (!invite) throw new HttpsError("not-found", "El código no existe.");
    if ((invite.expiresAt as Timestamp).toMillis() < Date.now()) {
      throw new HttpsError("deadline-exceeded", "El código venció. Pedí uno nuevo.");
    }
    if (invite.uses >= invite.maxUses) {
      throw new HttpsError("failed-precondition", "El código ya fue usado. Pedí uno nuevo.");
    }

    const householdRef = db.doc(`households/${invite.householdId}`);
    const household = await loadHousehold(tx, householdRef);
    if (household.memberIds.includes(uid)) return { householdId: householdRef.id };
    if (household.memberIds.length >= MAX_MEMBERS) {
      throw new HttpsError("failed-precondition", "El hogar está completo.");
    }

    tx.update(householdRef, {
      memberIds: FieldValue.arrayUnion(uid),
      [`roles.${uid}`]: invite.role,
    });
    tx.set(
      householdRef.collection("members").doc(uid),
      { ...profile, role: invite.role, active: true, joinedAt: FieldValue.serverTimestamp() },
      { merge: true },
    );
    tx.update(inviteRef, {
      uses: FieldValue.increment(1),
      usedBy: FieldValue.arrayUnion(uid),
    });
    return { householdId: householdRef.id };
  });
});

export const updateMemberRole = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const householdId = requireString(req.data?.householdId, "hogar");
  const target = requireString(req.data?.uid, "integrante");
  const role = requireRole(req.data?.role);
  const db = getFirestore();
  const householdRef = db.doc(`households/${householdId}`);

  await db.runTransaction(async (tx) => {
    const household = await loadHousehold(tx, householdRef);
    assertAdmin(household, uid);
    if (!household.memberIds.includes(target)) {
      throw new HttpsError("not-found", "Esa persona no es integrante del hogar.");
    }
    if (household.roles[target] === "admin" && role !== "admin" && adminCount(household) <= 1) {
      throw new HttpsError("failed-precondition", "El hogar necesita al menos un administrador.");
    }
    tx.update(householdRef, { [`roles.${target}`]: role });
    tx.update(householdRef.collection("members").doc(target), { role });
  });
  return { ok: true };
});

/** Quita a `target` del hogar conservando su nombre para el historial. */
function removeFromHousehold(tx: Transaction, householdRef: DocumentReference, target: string) {
  tx.update(householdRef, {
    memberIds: FieldValue.arrayRemove(target),
    [`roles.${target}`]: FieldValue.delete(),
  });
  tx.update(householdRef.collection("members").doc(target), {
    active: false,
    leftAt: FieldValue.serverTimestamp(),
  });
}

export const removeMember = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const householdId = requireString(req.data?.householdId, "hogar");
  const target = requireString(req.data?.uid, "integrante");
  if (target === uid) {
    throw new HttpsError("invalid-argument", "Para irte, usá «Salir de este hogar».");
  }
  const db = getFirestore();
  const householdRef = db.doc(`households/${householdId}`);

  await db.runTransaction(async (tx) => {
    const household = await loadHousehold(tx, householdRef);
    assertAdmin(household, uid);
    if (!household.memberIds.includes(target)) return;
    removeFromHousehold(tx, householdRef, target);
  });
  return { ok: true };
});

export const leaveHousehold = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const householdId = requireString(req.data?.householdId, "hogar");
  const db = getFirestore();
  const householdRef = db.doc(`households/${householdId}`);
  const ledgerRef = householdRef.collection("ledger").doc("state");

  const deleteAll = await db.runTransaction(async (tx) => {
    const household = await loadHousehold(tx, householdRef);
    const ledger = (await tx.get(ledgerRef)).data();
    if (!household.memberIds.includes(uid)) return false;

    if (household.memberIds.length === 1) return true; // último integrante

    const net = (ledger?.net?.[uid] as number | undefined) ?? 0;
    if (net !== 0) {
      throw new HttpsError(
        "failed-precondition",
        "Tenés saldo pendiente con el hogar. Registrá los pagos antes de salir.",
      );
    }
    if (household.roles[uid] === "admin" && adminCount(household) <= 1) {
      throw new HttpsError(
        "failed-precondition",
        "Sos el único administrador. Nombrá a otra persona administradora antes de salir.",
      );
    }
    removeFromHousehold(tx, householdRef, uid);
    return false;
  });

  // El último integrante se va: se borra el hogar con todo su contenido.
  if (deleteAll) await db.recursiveDelete(householdRef);
  return { ok: true };
});

/**
 * Baja de cuenta (requisito de Google Play para apps con registro).
 * Sale de todos los hogares — borrando los que quedan vacíos —, elimina el
 * perfil y la cuenta de Authentication. Los gastos históricos se conservan
 * para el resto del hogar con el nombre del ex integrante.
 */
export const deleteAccount = onCall(callOptions, async (req) => {
  const uid = requireUid(req);
  const db = getFirestore();
  const households = await db
    .collection("households")
    .where("memberIds", "array-contains", uid)
    .get();

  for (const doc of households.docs) {
    const deleteAll = await db.runTransaction(async (tx) => {
      const household = await loadHousehold(tx, doc.ref);
      if (!household.memberIds.includes(uid)) return false;
      if (household.memberIds.length === 1) return true;
      // Si era el único admin, se promueve al integrante más antiguo.
      if (household.roles[uid] === "admin" && adminCount(household) <= 1) {
        const successor = household.memberIds.find((m) => m !== uid)!;
        tx.update(doc.ref, { [`roles.${successor}`]: "admin" });
        tx.update(doc.ref.collection("members").doc(successor), { role: "admin" });
      }
      removeFromHousehold(tx, doc.ref, uid);
      return false;
    });
    if (deleteAll) await db.recursiveDelete(doc.ref);
  }

  await db.doc(`users/${uid}`).delete();
  await getAuth().deleteUser(uid);
  return { ok: true };
});
