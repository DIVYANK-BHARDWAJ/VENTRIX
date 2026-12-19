# VENTRIX Support

This document explains where to ask for help and how to provide enough context for useful troubleshooting.

## Before Asking for Help

Check:

- README.md
- docs/ARCHITECTURE.md
- docs/TESTING_STRATEGY.md
- docs/PRODUCTION_RUNBOOK.md
- docs/EVENT_DAY_CHECKLIST.md
- SECURITY.md for security-sensitive issues

Also confirm that your local environment matches the documented Node/npm/Supabase requirements and that required environment variables are present.

## Bug Reports

For reproducible product defects, open a GitHub issue and include:

- what you were trying to do;
- expected behavior;
- actual behavior;
- route or workflow involved;
- event phase;
- role involved;
- browser/runtime information when relevant;
- reproduction steps;
- sanitized logs;
- screenshots or recordings for UI issues;
- whether the issue reproduces after a clean install or database reset.

Never include secrets, JWTs, service-role keys, database passwords, participant private data, or unreleased competition material.

## Security Issues

Do not report exploitable vulnerabilities in a public issue. Follow SECURITY.md.

## Event-Day Problems

During a live event, operators should use docs/PRODUCTION_RUNBOOK.md and docs/EVENT_DAY_CHECKLIST.md first.

For integrity-impacting failures, prioritize preserving authoritative database state over forcing the UI forward.

## Feature Requests

Feature requests should explain:

- the user/problem being served;
- why existing behavior is insufficient;
- whether competition rules change;
- whether new privileged data is introduced;
- whether the proposal affects fairness, security, or event operations.

## Unsupported Requests

The project does not guarantee support for:

- modified forks;
- unreviewed production deployments;
- environments outside the documented stack;
- changes that weaken security or competition invariants;
- deployments that use VENTRIX contrary to the LICENSE.
