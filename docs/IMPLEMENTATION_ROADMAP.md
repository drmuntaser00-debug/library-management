# Hybrid SaaS Modernization Roadmap

**Approved product decisions**
- Hosting: Hybrid — local/offline operation remains first-class; cloud services add multi-tenant access, secure synchronization, backup and integrations.
- Product scope: All supported business verticals in one configurable product.
- Delivery: Parallel workstreams, each isolated in a branch/PR and gated by explicit dependencies and regression checks.

## Operating principles
1. Preserve current offline SQLite workflows while adding cloud capabilities incrementally.
2. Treat financial, stock, identity and synchronization data as high-integrity domains.
3. Enforce authorization and tenant isolation on the server and database, never only in the UI.
4. Prefer additive, transactional migrations and compatibility adapters over broad rewrites.
5. Never rotate Android signing identity until installed-app compatibility and a supported migration path are verified.
6. No change is complete without tests, CI evidence, rollback notes and updated documentation.

## Phase 0 — Baseline and delivery safety
- [x] Record repository head, default branch and current workflow status.
- [x] Record critical security findings and signing-key migration constraint.
- [x] Create a parent GitHub issue and isolated implementation branch.
- [ ] Make Flutter analyzer and test failures block the GitHub build.
- [ ] Make GitLab analyzer failures visible as blocking once baseline is clean.
- [ ] Split platform build results so an optional/cancelled iOS job cannot obscure Android verification.
- [ ] Add CI regression checks for tracked signing keys and secret-like files.
- [ ] Review and enable main-branch protection after required checks are stable.

## Phase 1 — Security containment
- Android signing: treat the committed PKCS12 key and fallback credentials as compromised; inventory releases and installed signing lineage, prepare a migration/recovery plan, then remove the key from the repository and history only after the update path is proven.
- Local study server: bind to loopback by default; require explicit opt-in for LAN exposure; authenticate protected routes; restrict camera/AI routes; add request limits and security tests. Preserve an explicit legacy-compatible LAN mode during transition.
- Passwords: introduce Argon2id (or another vetted password KDF) with versioned hashes and transparent rehash-on-login; retain legacy verification only for migration.
- Secrets/storage: move credentials to secure storage/environment configuration, protect backups and redact logs.

## Phase 2 — Data integrity and offline sync
- Replace schema-version drift with ordered, transactional migrations and upgrade tests.
- Move money arithmetic/storage to integer minor units or exact decimal representation with explicit currency metadata.
- Use idempotent operation IDs and append-only financial/inventory events.
- Define domain-specific conflict resolution; never silently discard pending financial operations.
- Test outbox replay, retry, duplicate delivery, partial connectivity and restore.

## Phase 3 — Hybrid multi-tenant cloud foundation
- Add organizations/tenants, memberships, device identities and server-enforced role/permission checks.
- Introduce Rust cloud API, PostgreSQL with tenant isolation/RLS, migrations, backups and audit events.
- Add secure sync APIs while keeping SQLite as the local operational store.
- Add observability, rate limits, key rotation and disaster-recovery procedures.

## Phase 4 — Product experience
- Guided onboarding with business vertical selection and organization setup.
- Role- and vertical-aware navigation, accessible UX, account recovery and customer-facing portals.
- Feature flags and tenant configuration without forking the application.

## Phase 5 — Global readiness
- Locale, currency, timezone, tax and invoice adapters by jurisdiction.
- Subscription billing, payment-provider adapters, webhooks and public API.
- Integrations, compliance workflows, load testing and independent security review.

## Current verified baseline — 2026-12-25
- Repository: `drmuntaser00-debug/library-management`
- Default branch: `main`; head: `ed916087457f5c2baf86020f317e79565c0e4396`.
- `main` is not protected; no required status checks were configured.
- Public tree contains `android/app/release.p12`; signing documentation exposes fallback values. Do not repeat or use those values.
- Latest Android release APK job succeeded and produced a 96.4 MB APK. The overall GitHub Build workflow concluded failure because the iOS job was cancelled.
- In that run, `flutter analyze` exited 1 due to an unused import warning; the step was non-blocking. Flutter tests were also configured non-blocking.
- GitLab `flutter_analyze` used `allow_failure: true`.
- Rust study server binds to `0.0.0.0` over plain HTTP.
- Password hashing uses repeated SHA-256 rather than a password-specific KDF.

## Change log
- Phase 0 baseline recorded; branch: `hardening/phase-0-baseline`.
- Parent tracker: GitHub issue #1.
