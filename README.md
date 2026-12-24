# BlackGuard Parent

Parent iOS app and shared Firebase backend for the BlackGuard two-app system.

- Bundle ID: `com.example.blackguard.parent`
- XcodeGen project: `project.yml`
- GitHub Actions: builds an unsigned IPA artifact
- Shared Firebase backend: `backend/`

Follow `backend/README.md` to deploy the backend, then register both app bundle IDs
in the same Firebase project and add each app's own `GoogleService-Info.plist` to
its Xcode target. Never commit those plist files to a public repository.
