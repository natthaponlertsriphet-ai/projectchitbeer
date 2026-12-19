# ADR-002: Mobile Architecture with Flutter 3 & Riverpod 2.0

## Status
Accepted

## Context
The WORKTIME mobile application needs to deliver a smooth, reliable experience on both Android and iOS with real-time clock synchronization, offline resilience, and immediate state updates upon Wi-Fi connection changes.

## Decision
Use **Flutter 3+** with **Riverpod 2.0 (StateNotifier / Notifier)** and **Clean Architecture**:
1. `core/theme/`: Nordic Minimalist Material 3 Theme with Light & Dark support.
2. `providers/`:
   - `auth_provider`: Current user identity, active role, and session tokens.
   - `network_provider`: Real-time Wi-Fi connectivity and corporate subnet verification.
   - `attendance_provider`: Today status, check-in/out mutation flows, and history stream.
3. `routes/app_router.dart`: Declarative navigation using `go_router`.

## Consequences
### Positive
- Predictable unidirectional data flow with zero mutable shared state.
- Highly performant UI with `const` widgets and selective rebuilds using `ref.watch(provider.select(...))`.
### Negative
- Requires team discipline to avoid monolithic widget files and adhere to provider scoping.
