import { initializeApp } from "firebase-admin/app";
import { setGlobalOptions } from "firebase-functions/v2";

initializeApp();

// São Paulo: la región más cercana a Uruguay (menor latencia).
// maxInstances acota el costo ante picos o abuso.
setGlobalOptions({ region: "southamerica-east1", maxInstances: 20, memory: "256MiB" });

export { onExpenseWritten, onSettlementWritten } from "./aggregation";
export {
  acceptInvite,
  createHousehold,
  createInvite,
  deleteAccount,
  leaveHousehold,
  removeMember,
  updateMemberRole,
} from "./households";
