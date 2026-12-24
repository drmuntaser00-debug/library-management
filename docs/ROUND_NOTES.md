# Round notes (mirror)

The APK is built by GitHub Actions from the authoritative sources on GitLab:
`el-ehsan-group/library_management`, branch `feat/offline-sqlite`.
The workflow checks out this repository, then syncs `lib/`, `test/`, `ios/`, `docs/`, `tool/`, `assets/`
and `pubspec.yaml` from that branch before running `flutter pub get` and `flutter build apk --release`.

So: **edit code on GitLab, build on GitHub.**

## What each build contains since this round
- audited money math (tax on discounted net, capped discounts, completed-sales-only stats, real COGS profit)
- live data bus so dashboards, debts, sales, orders and the notification badge refresh without pull-to-refresh
- kitchen display: timers, green/amber/red urgency, sound + local notifications, branch filter, no prices for the kitchen role
- per-vertical job roles (cashier, kitchen, waiter, pharmacist, stock keeper, receptionist, coach, accountant) with role-based home screens
- gym business template
- kiosk mode, waiter mode, customer display, attendance (biometric + manual), LAN discovery, price-tag/cash-drawer ESC/POS, TTS order announcements
- integrations prepared but off by default: WhatsApp Business, Egyptian e-invoice, InstaPay/Meeza, delivery platforms
- accounting models: expenses, monthly salaries with finance approval, capital, P&L per month/branch, cash flow
- pure unit tests for roles, sale math, forecast, notifications, integrations and accounting
