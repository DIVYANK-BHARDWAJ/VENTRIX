# VENTRIX Governance

VENTRIX uses a maintainer-led governance model designed for a security-sensitive competition platform.

## Decision Authority

The repository owner and designated maintainers retain final authority over:

- architecture and system boundaries;
- security policy and disclosure handling;
- authentication and authorization;
- database schema and migration policy;
- scoring, qualification, tie-breaking, and awards;
- virtual wallet, escrow, equity, and settlement behavior;
- event-state transitions and operational controls;
- releases and production deployment;
- licensing, branding, and commercial-use permissions.

Community input is welcome, but contribution does not automatically confer decision rights, ownership, or merge authority.

## Change Classes

### Product Changes
Changes to participant, judge, admin, or spectator behavior require clear acceptance criteria and appropriate tests.

### Architecture Changes
Changes to trust boundaries, domain boundaries, persistence strategy, realtime behavior, or deployment architecture should update the relevant architecture documentation.

### Security Changes
Changes to authentication, RLS, SECURITY DEFINER RPCs, staff provisioning, secrets, or sensitive data exposure require explicit security review.

### Competition-Rule Changes
Changes to scoring, timing, qualification, role information, investment mechanics, or final awards must be documented as rule changes, not hidden inside implementation details.

### Financial-Integrity Changes
Changes to wallets, escrow, offers, equity, ledger records, settlement, market freeze, or valuation logic are treated as critical changes even though Equity Credits are not real money.

## Review Expectations

High-risk changes should explain:

1. the existing invariant;
2. the proposed behavior;
3. failure modes;
4. concurrency implications;
5. authorization implications;
6. migration implications;
7. rollback strategy;
8. test evidence.

A UI demonstration alone is never sufficient evidence for an authorization or integrity change.

## Releases

The maintainer decides when a commit is suitable for production. A release may be blocked even when tests pass if event-day risk, migration risk, unresolved security concerns, or operational uncertainty remains.

## Security Incidents

During an active security incident or live event, maintainers may temporarily freeze merges, disable functionality, rotate secrets, suspend accounts, or apply emergency mitigations before the normal review process completes.

## Conflicts of Interest

Anyone with privileged access to unreleased scenarios, judge information, admin controls, or production data must not use that access to advantage a participating team.

## Licensing and Contributions

The project is source-available under the repository LICENSE. Contributions are accepted under the contribution terms in that license and do not change the licensing status of VENTRIX.

## Governance Changes

Material changes to this governance model should be proposed explicitly and documented in the repository rather than introduced implicitly through individual pull requests.
