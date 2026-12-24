# Shared Firebase backend

This backend serves both BlackGuard iOS apps.

1. Install Node.js 20 and Firebase CLI: `npm install -g firebase-tools`.
2. From this folder run `firebase login`.
3. Run `firebase use --add` and select the Firebase project used by both apps.
4. Enable Anonymous Authentication and create Firestore.
5. Run `cd functions && npm install`.
6. From the backend folder run `firebase deploy --only functions,firestore:rules`.

Before real use, add App Check, abuse/rate limiting, account recovery, family unlinking,
data deletion/retention, audit logs, and production monitoring. Do not expose service
account keys in either repository.
