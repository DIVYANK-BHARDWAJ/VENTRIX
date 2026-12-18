# Security Policy

VENTRIX coordinates authentication, role-isolated information, competition state, judging, virtual wallets, escrow, equity allocation, and final scoring. Vulnerabilities in these areas can affect event fairness and integrity even when no real money is involved.

Please report security issues responsibly.

## Supported Versions

Security fixes are applied to the active production line and the current `main` branch.

| Version / Branch | Supported |
| --- | --- |
| `main` | Yes |
| Current production deployment | Yes |
| Old commits, forks, or abandoned branches | No guarantee |

## Reporting a Vulnerability

**Do not open a public GitHub issue for a vulnerability that could be exploited.**

Report the issue privately to the repository owner through GitHub or another verified private channel associated with the project owner.

A useful report includes:

- a concise vulnerability title;
- affected route, RPC, table, policy, component, or workflow;
- prerequisites;
- exact reproduction steps;
- expected behavior;
- observed behavior;
- security impact;
- proof-of-concept requests or code when safe;
- affected role(s);
- whether production appears affected;
- suggested remediation, if known.

Please remove secrets, access tokens, JWTs, service-role keys, passwords, participant personal data, and unrelated private data from screenshots or logs.

## What Counts as Security-Sensitive

Especially important areas include:

### Authentication and Session Security

- authentication bypass;
- session fixation;
- session confusion;
- anonymous-account takeover;
- staff-account takeover;
- unsafe password reset;
- first-admin bootstrap bypass.

### Authorization

- participant → judge/admin privilege escalation;
- cross-team data access;
- role-slot hijacking;
- bypassing CEO-only actions;
- bypassing phase gates;
- accessing another role's Round 1 intelligence.

### Supabase / PostgreSQL

- Row-Level Security bypass;
- unsafe `SECURITY DEFINER` functions;
- search-path hijacking;
- excessive function grants;
- direct mutation of protected tables;
- service-role leakage;
- insecure RPC authorization.

### Competition Integrity

- viewing unreleased scenarios or hidden resolution rules;
- changing event state without authorization;
- bypassing finalization gates;
- manipulating rankings, awards, scorecards, tie-breaks, or qualification;
- modifying authoritative timers from the client.

### Virtual Financial Integrity

Equity Credits are not real money, but wallet and equity logic is still treated as a security boundary.

Report vulnerabilities involving:

- negative balances;
- double spending;
- escrow bypass;
- duplicate settlement;
- self-investment bypass;
- unauthorized offer acceptance;
- equity overselling;
- settlement after market freeze;
- ledger mutation;
- race conditions in wallet/equity functions.

### Sensitive Information Exposure

- `SUPABASE_SERVICE_ROLE_KEY`;
- `VENTRIX_BOOTSTRAP_ADMIN_SECRET`;
- database credentials;
- staff temporary passwords;
- auth tokens;
- private judge scores before publication;
- private Round 1 role payloads;
- unreleased event data.

## Good-Faith Security Research

The project welcomes responsible testing that is designed to improve VENTRIX without harming participants or infrastructure.

Good-faith testing means:

- use your own accounts and data where possible;
- prefer local or isolated test environments;
- stop after confirming the minimum evidence needed;
- do not access unrelated user data;
- do not alter competition outcomes;
- do not intentionally degrade service;
- do not perform denial-of-service testing against production;
- do not retain credentials or private data;
- do not socially engineer participants, judges, admins, vendors, or maintainers;
- do not publicly disclose an unpatched issue before coordination.

## Out of Scope

The following are generally not treated as security vulnerabilities unless they create a concrete security impact:

- missing rate limiting without a demonstrated abuse path;
- self-XSS requiring a user to paste code into their own console;
- clickjacking on a page with no sensitive action;
- version/banner disclosure;
- hypothetical dependency findings with no reachable vulnerable path;
- UI-only score display inconsistencies when the database remains correct;
- recommendations that are purely hardening suggestions;
- attacks requiring full control of an already-authorized administrator account, unless they cross an intended isolation boundary.

## Credential Exposure

If you discover a real secret in the repository, deployment output, logs, screenshots, commit history, or client bundle:

1. do not use it beyond what is necessary to verify exposure;
2. report it privately immediately;
3. identify the exact location of the secret;
4. assume rotation is required;
5. do not include the raw secret in a public issue, PR, or discussion.

The maintainer should rotate the credential even if the file is later deleted because Git history, caches, logs, or mirrors may retain it.

## Coordinated Disclosure

Please allow a reasonable remediation window before public disclosure.

The maintainer may ask for:

- reproduction confirmation;
- a sanitized proof of concept;
- verification of a proposed patch;
- additional time when a fix requires migration, deployment, or live-event coordination.

Once fixed, a security advisory or release note may credit the reporter if they want attribution.

## Response Priorities

VENTRIX generally prioritizes issues as follows:

| Severity | Examples |
| --- | --- |
| Critical | Admin takeover, service-role exposure, RLS bypass across all teams, arbitrary privileged RPC execution, scoring/ledger compromise affecting the event globally |
| High | Cross-team private data access, unauthorized financial settlement, equity oversell, staff privilege escalation, unreleased scenario leakage |
| Medium | Limited authorization flaw, scoped information exposure, meaningful CSRF/action abuse, security control bypass requiring unusual conditions |
| Low | Minor information exposure or hardening issue with limited practical impact |

Severity may change based on exploitability, affected roles, event phase, and production exposure.

## Security Architecture

The broader security model is documented in [docs/SECURITY_MODEL.md](docs/SECURITY_MODEL.md).

Important design properties include:

- browser state is non-authoritative;
- PostgreSQL is the source of truth;
- Row-Level Security is enabled on protected data;
- critical mutations use hardened `SECURITY DEFINER` RPCs;
- sensitive functions explicitly validate identity, role, team, phase, and state;
- virtual financial mutations use atomic transactions and row locks;
- service-role credentials remain server-only;
- realtime events trigger reconciliation rather than replacing authoritative snapshots.

## Safe Harbor Intent

When you act in good faith, remain within this policy, avoid privacy violations and service disruption, and promptly report what you find, the project intends to treat your work as authorized security research for the purpose of improving VENTRIX.

This statement does not authorize violations of third-party terms, laws, infrastructure policies, or access controls belonging to systems outside VENTRIX.
