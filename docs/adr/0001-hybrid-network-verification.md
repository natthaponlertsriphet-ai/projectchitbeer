# ADR-001: Hybrid Wi-Fi Verification Architecture

## Status
Accepted

## Context
WORKTIME requires that employees can only record attendance when physically present inside company premises. 
Web browsers (Chrome, Safari, Edge) do not expose client Wi-Fi SSID or BSSID (MAC Address) directly to JavaScript due to privacy sandboxing. Native mobile applications (Android/iOS) can read SSIDs only when location permissions are granted.

## Decision
Adopt a **Hybrid Verification Strategy**:
1. **Server-Side CIDR Subnet Bitmask Verification (Universal Web + Mobile):**
   The backend API compares the connecting `$_SERVER['REMOTE_ADDR']` against an allowlist of corporate subnet ranges (e.g., `192.168.1.0/24`, `10.20.0.0/24`) using bitwise operations (`($ip & $mask) == ($subnet & $mask)`).
2. **Native Mobile OS Layer (Flutter NetworkInfo):**
   When running natively on Android or iOS, the Flutter client queries `network_info_plus` to verify SSID (`chitholebrewing`) and BSSID against the corporate registry, providing two-factor physical verification.
3. **Strict Fail-Closed Live Enforcement (Production Only):**
   No client-side network simulation is permitted in production; attendance actions are strictly verified against live OS network interfaces and server-side checks.

## Consequences
### Positive
- Strict perimeter verification without requiring proprietary hardware or VPN client installs on employee personal laptops.
- Works consistently across desktop web, mobile web, and native Flutter apps.
### Negative
- Remote/VPN setups must have specific split-tunneling policies or separate remote attendance approval workflows.
