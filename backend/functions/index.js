const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const crypto = require("crypto");

initializeApp();
const db = getFirestore();

function uidOf(req) {
  if (!req.auth) throw new HttpsError("unauthenticated", "Authentication required.");
  return req.auth.uid;
}
function digest(value) {
  return crypto.createHash("sha256").update(value).digest("hex");
}
function newCode() {
  return crypto.randomBytes(5).toString("hex").toUpperCase();
}

exports.createPair = onCall(async (req) => {
  const uid = uidOf(req);
  const code = newCode();
  const inviteRef = db.collection("invites").doc(digest(code));
  await inviteRef.create({
    creatorUid: uid,
    createdAt: FieldValue.serverTimestamp(),
    expiresAtMs: Date.now() + 15 * 60 * 1000,
    used: false
  });
  return { code, expiresInSeconds: 900 };
});

exports.joinPair = onCall(async (req) => {
  const uid = uidOf(req);
  const code = String(req.data?.code || "").trim().toUpperCase();
  if (!/^[A-F0-9]{10}$/.test(code)) {
    throw new HttpsError("invalid-argument", "Invalid invitation code.");
  }
  const inviteRef = db.collection("invites").doc(digest(code));
  const familyRef = db.collection("families").doc();
  await db.runTransaction(async tx => {
    const invite = await tx.get(inviteRef);
    if (!invite.exists) throw new HttpsError("not-found", "Invitation not found.");
    const data = invite.data();
    if (data.used || data.expiresAtMs < Date.now()) {
      throw new HttpsError("failed-precondition", "Invitation expired or already used.");
    }
    if (data.creatorUid === uid) {
      throw new HttpsError("failed-precondition", "Use a second account to join.");
    }
    tx.create(familyRef, {
      memberIds: [data.creatorUid, uid],
      createdAt: FieldValue.serverTimestamp(),
      sharing: { [data.creatorUid]: true, [uid]: true },
      locations: {}
    });
    tx.update(inviteRef, { used: true, familyId: familyRef.id });
  });
  return { connected: true };
});

async function familyFor(uid) {
  const q = await db.collection("families").where("memberIds", "array-contains", uid).limit(1).get();
  if (q.empty) throw new HttpsError("failed-precondition", "No family pair found.");
  return q.docs[0];
}

exports.updateLocation = onCall(async req => {
  const uid = uidOf(req);
  const lat = Number(req.data?.latitude);
  const lon = Number(req.data?.longitude);
  const accuracy = Number(req.data?.accuracy);
  if (!Number.isFinite(lat) || !Number.isFinite(lon) || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
    throw new HttpsError("invalid-argument", "Invalid coordinates.");
  }
  const family = await familyFor(uid);
  const data = family.data();
  if (!data.sharing?.[uid]) throw new HttpsError("permission-denied", "Location sharing is disabled.");
  await family.ref.update({
    [`locations.${uid}`]: {
      latitude: lat,
      longitude: lon,
      accuracy: Number.isFinite(accuracy) ? accuracy : null,
      updatedAt: FieldValue.serverTimestamp()
    }
  });
  return { saved: true };
});

exports.setSharing = onCall(async req => {
  const uid = uidOf(req);
  const enabled = Boolean(req.data?.enabled);
  const family = await familyFor(uid);
  await family.ref.update({ [`sharing.${uid}`]: enabled });
  return { enabled };
});

exports.getPairState = onCall(async req => {
  const uid = uidOf(req);
  const family = await familyFor(uid);
  const data = family.data();
  const otherUid = data.memberIds.find(id => id !== uid);
  const loc = otherUid ? data.locations?.[otherUid] : null;
  return {
    connected: Boolean(otherUid),
    sharingEnabled: Boolean(data.sharing?.[otherUid]),
    latitude: loc?.latitude ?? null,
    longitude: loc?.longitude ?? null,
    accuracy: loc?.accuracy ?? null,
    updatedAt: loc?.updatedAt?.toMillis ? loc.updatedAt.toMillis() / 1000 : null
  };
});
