# ADR-003: RESTful Standardization, Idempotency, and RFC 7807

## Status
Accepted

## Context
Under unstable wireless conditions at the office entrance, employees may double-tap the check-in button or experience network drops during HTTP transport. In addition, error responses must be machine-readable so clients (Web & Flutter) can display localized guidance.

## Decision
Standardize API contracts:
1. **RFC 7807 Problem Details:** All 4xx and 5xx errors return `application/problem+json` containing `type`, `title`, `status`, `detail`, and `code`.
2. **Idempotency-Key Support:** Check-in and check-out POST requests accept an optional `Idempotency-Key` header (UUIDv4) to guarantee exactly-once processing within a 24-hour window.
3. **JSON & Form Payload Parity:** The API accepts both `application/json` (`php://input`) and standard `application/x-www-form-urlencoded` payloads.

## Consequences
### Positive
- Eliminates duplicate attendance records caused by connection retries.
- Standardized error codes enable precise UI toast and dialog responses across Web and Mobile.
