# VENTRIX

> **A real-time startup competition operating system for high-pressure simulation, judging, live equity negotiation, and virtual investment.**

VENTRIX powers **Equity Wars Exchange (EWE)** — a multi-round startup competition designed around a simple loop:

**Build → Survive → Prove Value → Raise Capital → Invest → Compete**

The platform combines asymmetric team decision-making, role-based information, deterministic simulations, live judging, virtual equity markets, escrow-backed investment, real-time event control, and auditable final scoring in a single production-oriented system.

---

## Table of Contents

- [What VENTRIX Is](#what-ventrix-is)
- [Competition Model](#competition-model)
- [Core Capabilities](#core-capabilities)
- [System Architecture](#system-architecture)
- [Round-by-Round Flow](#round-by-round-flow)
- [Roles and Access Model](#roles-and-access-model)
- [Financial and Concurrency Integrity](#financial-and-concurrency-integrity)
- [Security Model](#security-model)
- [Technology Stack](#technology-stack)
- [Application Routes](#application-routes)
- [Repository Structure](#repository-structure)
- [Local Development](#local-development)
- [Environment Variables](#environment-variables)
- [Database Workflow](#database-workflow)
- [Testing and Verification](#testing-and-verification)
- [Production Operations](#production-operations)
- [Documentation](#documentation)
- [Engineering Principles](#engineering-principles)
- [Contributing](#contributing)
- [Security](#security)
- [License](#license)

---

## Why VENTRIX Exists

Most hackathon and innovation-event platforms stop at registration, submissions, judging, and a leaderboard. VENTRIX is designed for a harder problem: **running a multi-round competition whose rules are stateful, adversarial, time-bound, role-sensitive, and financially simulated**.

VENTRIX therefore treats event operations as a distributed-systems and integrity problem:

- participants may reconnect, refresh, race requests, or inspect client state;
- judges must remain isolated from market hype and hidden data;
- admins need deterministic controls rather than ad-hoc manual overrides;
- scoring must be reproducible and auditable;
- simulated money and equity must obey ledger-grade invariants;
- Round 1 information must remain role-asymmetric and non-trivial to solve by a single participant or single LLM prompt;
- live-event recovery must converge back to authoritative state after transient network failures.

The result is closer to a **competition operating system** than a conventional hackathon dashboard.

### Design Goals

| Goal | How VENTRIX addresses it |
| --- | --- |
| Fairness | Server-authoritative phases, role isolation, deterministic scenarios, explicit qualification |
| Integrity | PostgreSQL constraints, RLS, hardened RPCs, atomic settlement, append-oriented audit data |
| Resilience | Reconciliation after realtime events, idempotent finalization, server-clock anchoring |
| Operability | Admin Control Tower, readiness checks, health endpoint, event-day runbook |
| Auditability | Persisted scenario instances, transition history, score finalization, ledger records |
| Extensibility | Modular monolith with explicit domain modules and versioned database migrations |

---

## What VENTRIX Is

VENTRIX is not a static hackathon portal or a form-based judging dashboard.

It is an **event operating system** built to coordinate a live startup competition involving participants, judges, administrators, and spectators under synchronized rules and strict state transitions.

At its core, VENTRIX manages:

- team onboarding and role assignment;
- asymmetric role-specific information;
- deterministic startup survival simulations;
- elimination and qualification;
- startup submissions and valuation;
- judge scoring;
- live pitch sequencing;
- virtual investment offers;
- escrowed virtual currency;
- equity allocation;
- market freezes and settlement;
- portfolio valuation;
- final scoring;
- public standings and awards;
- administrative control and audit history.

The system is designed for **50+ teams**, hundreds of participants, multiple judges and administrators, and high-concurrency event moments such as turn expiry, judging deadlines, pitch transitions, and investment settlement.

> **Equity Credits (EC) are purely virtual competition units. They have no real-world monetary value and do not represent securities, legal ownership, or financial products.**

---

## Competition Model

VENTRIX implements a three-round progressive competition.

### Round 1 — The Founder's Gauntlet

Teams enter an eight-turn startup survival simulation.

Each team member receives role-specific information based on their assigned position:

- CEO
- CTO
- CFO
- CMO

The team must combine incomplete information, make strategic decisions, and survive operational shocks.

Key properties:

- asymmetric "Fog of War" information;
- deterministic but team-specific scenarios;
- CEO decision lock;
- teammate co-sign requirement;
- server-authoritative timers;
- automatic penalties for indecision;
- live startup vitals;
- bankruptcy / survival logic;
- deterministic tie-breaking;
- qualification into Round 2.

Round 1 contributes **20 points** to the final competition score.

### Round 2 — Build & Value

Qualified teams develop and submit their startup proposition.

VENTRIX captures:

- startup profile;
- prototype/demo URL;
- pitch deck URL;
- pre-money valuation;
- offered equity;
- minimum investment;
- target investment;
- judge-ready submission state.

Judges evaluate submissions through a dedicated portal. The system validates score completeness and finalizes Round 2 rankings before teams are allowed to advance.

Round 2 contributes **30 points**.

### Round 3 — The Equity Arena

Finalists enter a live pitch and investment arena.

The platform coordinates:

- deterministic pitch order;
- pitch / Q&A / negotiation stages;
- virtual wallets;
- investor offers;
- escrow reservation;
- founder accept / reject authority;
- equity availability;
- automated expiry;
- market freeze;
- valuation multipliers;
- portfolio valuation;
- investor strategy scoring;
- final standings and awards.

Round 3 contributes the remaining **50 points**.

---

## Core Capabilities

### Dynamic Round 1 Scenario Engine

Round 1 scenarios are generated deterministically per team and per turn.

The engine uses a versioned seed strategy so that:

- teams do not all receive identical parameter values;
- generated scenarios remain reproducible;
- reruns are deterministic;
- scenario instances are persisted;
- existing scenarios are not silently rerolled;
- no paid external AI API is required.

The database remains the source of truth for generated scenarios.

### Role-Asymmetric Information

Participants do not receive a complete scenario payload.

Role-specific RPCs expose only the information appropriate to the authenticated user. Sensitive resolution logic and teammates' private data are not returned to the browser.

This makes Round 1 resistant to simple single-user copy-paste solving and forces teams to combine information across roles.

### Event State Machine

VENTRIX uses a strict server-authoritative competition state machine:

```text
LOBBY
  ↓
R1_ACTIVE
  ↓
R1_ELIMINATION_LOCKED
  ↓
R2_BUILD
  ↓
R2_JUDGING
  ↓
R3_ARENA_LIVE
  ↓
R3_MARKET_FROZEN
  ↓
RESULTS_PUBLISHED
```

Invalid transitions are rejected at the database layer.

### Admin Control Tower

The admin interface acts as the operational command center for the event.

It consolidates:

- phase controls;
- Round 1 progress;
- Round 2 readiness;
- judging completion;
- Round 3 initialization;
- live pitch controls;
- market status;
- warnings;
- irreversible action confirmation;
- audit history;
- event readiness.

### Virtual Investment Engine

Finalist teams receive virtual Equity Credits.

Offers are handled through atomic PostgreSQL functions with explicit locking and invariant checks.

The system prevents:

- negative wallet balances;
- double spending;
- self-investment;
- over-selling equity;
- unauthorized settlement;
- accepting expired offers;
- trading outside the active negotiation window;
- trading after market freeze.

### Final Scoring and Awards

VENTRIX computes a 100-point final competition score:

| Component | Maximum |
| --- | ---: |
| Round 1 | 20 |
| Round 2 | 30 |
| Round 3 Pitch | 20 |
| Investment Strategy | 20 |
| Performance | 10 |
| **Total** | **100** |

The platform can also derive automated competition awards such as:

- Champion;
- Best Startup;
- Master Investor;
- Most Innovative;
- Best Pitch.

---

## System Architecture

VENTRIX uses a **modular monolith**.

This keeps the deployment model simple while preserving clear domain boundaries.

```mermaid
flowchart TD
    U[Participants / Judges / Admins / Spectators]
    V[Next.js 16 App Router on Vercel]
    A[Server Actions / Route Handlers]
    S[Supabase Auth]
    R[Supabase Realtime]
    P[(PostgreSQL)]
    F[SECURITY DEFINER RPCs]
    L[Append-Only Audit / Ledger Data]

    U --> V
    V --> A
    U --> S
    V <--> R
    A --> F
    F --> P
    P --> L
```

### Architectural Rules

1. The browser is never trusted with authoritative financial or event state.
2. PostgreSQL is the final source of truth.
3. Critical mutations happen through database functions.
4. Role checks are repeated at multiple layers.
5. Realtime messages trigger reconciliation; they are not the authoritative database.
6. Financial operations use exact numeric types rather than floating-point arithmetic.
7. Competition transitions are explicit, forward-only, and auditable.

For the full architecture, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

---

## Round-by-Round Flow

### Round 1

```text
Team joins
  ↓
Role is claimed
  ↓
Admin initializes deterministic scenarios
  ↓
Admin starts turn
  ↓
Role-specific intelligence becomes visible
  ↓
CEO submits decision
  ↓
Teammate co-signs
  ↓
Server resolves turn
  ↓
Vitals change
  ↓
Next turn
  ↓
Round 1 finalization
  ↓
Qualified teams advance
```

### Round 2

```text
Qualified team submits startup
  ↓
Submission becomes READY
  ↓
Build window closes
  ↓
Judges score all eligible startups
  ↓
Coverage is verified
  ↓
Round 2 is finalized
  ↓
Finalists advance
```

### Round 3

```text
Wallets initialized
  ↓
Pitch order locked
  ↓
PITCH
  ↓
Q&A
  ↓
NEGOTIATE
  ↓
Offers placed / escrow reserved
  ↓
Founder accepts or rejects
  ↓
Equity and wallets settle atomically
  ↓
Next startup
  ↓
Market freeze
  ↓
Multipliers + judge scores
  ↓
Portfolio valuation
  ↓
Final results published
```

---

## Roles and Access Model

### System Roles

- `PARTICIPANT`
- `JUDGE`
- `ADMIN`

### Team Roles

- `CEO`
- `CTO`
- `CFO`
- `CMO`

### Participant Access

Participants enter through a passwordless team flow using Supabase Anonymous Auth.

The platform supports:

- creating a team;
- joining with a team code;
- atomic role claiming;
- role recovery by admins;
- team roster inspection;
- preservation of historical event data.

### Staff Access

Staff accounts are separate from participant accounts.

Admins can:

- bootstrap the first administrator;
- create judges and admins;
- deactivate or reactivate staff;
- reset temporary credentials;
- change staff roles;
- inspect staff access audit logs.

The last active admin cannot be removed through normal operations.

---

## Financial and Concurrency Integrity

VENTRIX treats the virtual investment subsystem as if it were a real financial ledger, even though Equity Credits have no monetary value.

### Core Invariants

- `available_ec >= 0`
- `reserved_ec >= 0`
- teams cannot invest in themselves;
- startup equity cannot become negative;
- accepted equity cannot exceed remaining supply;
- funds must be reserved before settlement;
- rejected, withdrawn, or expired offers refund escrow;
- market freeze prevents further trading;
- settlement is atomic;
- ledger history is append-oriented;
- finalization functions are idempotent.

### Concurrency

Critical operations use PostgreSQL row locking and transaction semantics.

Examples include:

- simultaneous investment offers;
- multiple accept attempts against limited equity;
- concurrent admin transitions;
- duplicate finalization requests;
- simultaneous team-role claiming.

The database, not the UI, decides which request wins.

---

## Security Model

VENTRIX applies defense in depth.

### Trust Boundaries

| Layer | Trust |
| --- | --- |
| Browser | Untrusted |
| Next.js server | Trusted application boundary |
| Supabase Auth | Trusted identity provider |
| PostgreSQL RLS | Authoritative authorization |
| SECURITY DEFINER RPCs | Authoritative mutation layer |
| Service-role key | Highly privileged server-only secret |

### Security Controls

- strict server/client environment separation;
- Zod validation;
- Supabase Auth;
- Row-Level Security;
- deny-by-default table access;
- role-gated routes;
- server-side authorization;
- hardened `SECURITY DEFINER` functions;
- explicit `search_path`;
- revoked unsafe function execution;
- append-oriented financial audit history;
- rate/concurrency-safe database operations;
- server-authoritative timers;
- sensitive log sanitization;
- no service-role key in browser bundles.

See [SECURITY.md](SECURITY.md) and [docs/SECURITY_MODEL.md](docs/SECURITY_MODEL.md).

---

## Technology Stack

### Frontend

- Next.js 16
- React 19
- TypeScript
- Tailwind CSS 4
- shadcn
- Base UI
- Zustand
- Recharts
- Lucide

### Backend

- Next.js Server Actions / Route Handlers
- Supabase Auth
- Supabase Realtime
- PostgreSQL
- PostgreSQL RPC functions
- Row-Level Security

### Validation and Quality

- Zod
- ESLint
- Prettier
- Vitest
- Testing Library
- Playwright

### Infrastructure

- Vercel
- Supabase
- Supabase local development stack
- Supavisor-compatible database architecture

---

## Application Routes

Representative routes include:

| Route | Purpose |
| --- | --- |
| `/join` | Participant team creation / join |
| `/login` | Staff login |
| `/setup/bootstrap-admin` | First-admin bootstrap |
| `/team` | Participant workspace |
| `/team/gauntlet` | Round 1 simulation |
| `/team/build` | Round 2 startup submission |
| `/team/arena` | Round 3 investment arena |
| `/judge/round-2` | Round 2 judging |
| `/judge/round-3` | Round 3 judging |
| `/admin` | Admin Control Tower |
| `/admin/staff` | Staff management |
| `/admin/teams` | Team management |
| `/leaderboard` | Final standings and awards |
| `/api/health` | Operational health probe |

Some routes are phase-gated and may intentionally reject access outside their valid competition stage.

---

## Repository Structure

```text
VENTRIX/
├── docs/                  # Product, architecture, security, testing, ops docs
├── public/                # Static assets
├── src/
│   ├── app/               # Next.js App Router routes
│   ├── components/        # Shared and VENTRIX UI primitives
│   ├── config/            # Application configuration
│   ├── hooks/             # Shared hooks
│   ├── lib/               # Core utilities and platform adapters
│   ├── modules/           # Domain modules
│   ├── stores/            # Client state
│   ├── test/              # Frontend/unit tests
│   ├── types/             # Shared/generated TypeScript types
│   └── proxy.ts           # Session/auth request boundary
├── supabase/
│   ├── migrations/        # Version-controlled schema + RPC evolution
│   ├── tests/             # SQL verification suites
│   └── config.toml        # Local Supabase configuration
├── .env.example
├── AGENTS.md
├── package.json
├── playwright.config.ts
├── vitest.config.ts
└── tsconfig.json
```

---

## Repository Health Contract

A change should not be considered ready merely because the UI renders. For repository-level quality, contributors should preserve the following contract:

```bash
npm run format:check
npm run lint
npm run typecheck
npm run test:run
npm run build
```

Changes that touch event-state transitions, authorization, scoring, qualification, scenario generation, wallets, offers, settlement, or finalization should additionally exercise the relevant SQL/database verification and end-to-end flows described in [docs/TESTING_STRATEGY.md](docs/TESTING_STRATEGY.md).

Pull requests are expected to explain **which invariants changed, which did not, and how that was verified**.

---

## Local Development

### Prerequisites

Recommended environment:

- Node.js 24.x
- npm 11.x
- Docker Desktop or compatible Docker runtime for local Supabase
- Supabase CLI

### Installation

```bash
git clone https://github.com/DIVYANK-BHARDWAJ/VENTRIX.git
cd VENTRIX
npm install
```

Copy the environment contract:

```bash
cp .env.example .env.local
```

On Windows PowerShell:

```powershell
Copy-Item .env.example .env.local
```

Start the application:

```bash
npm run dev
```

The local app is normally available at:

```text
http://localhost:3000
```

---

## Environment Variables

VENTRIX intentionally separates public values from server-only secrets.

| Variable | Exposure | Purpose |
| --- | --- | --- |
| `NEXT_PUBLIC_APP_NAME` | Public | Application name |
| `NEXT_PUBLIC_APP_URL` | Public | Canonical app URL |
| `NEXT_PUBLIC_SUPABASE_URL` | Public | Supabase project URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Public | Supabase anonymous/publishable key |
| `SUPABASE_SERVICE_ROLE_KEY` | **Server only** | Privileged administrative Supabase access |
| `DATABASE_URL` | Server only / optional | Pooler/database connection |
| `VENTRIX_BOOTSTRAP_ADMIN_SECRET` | **Server only** | One-time initial admin bootstrap secret |

Never expose `SUPABASE_SERVICE_ROLE_KEY` or `VENTRIX_BOOTSTRAP_ADMIN_SECRET` to client-side code.

---

## Database Workflow

Start local Supabase:

```bash
npm run db:start
```

Reset and reapply migrations:

```bash
npm run db:reset
```

Generate TypeScript database types:

```bash
npm run db:types
```

Stop Supabase:

```bash
npm run db:stop
```

The migration history currently covers the full competition lifecycle, including:

- schema foundation;
- auth and RLS;
- team onboarding;
- event state machine;
- Round 1 simulation and finalization;
- Round 2 submissions and judging;
- Round 2 finalization;
- Round 3 trading;
- live arena controls;
- final scoring and awards;
- security hardening;
- production readiness;
- dynamic scenarios;
- staff provisioning;
- anonymous participant onboarding;
- self-service team creation;
- advanced Round 1 case simulation and balancing.

---

## Testing and Verification

### npm Commands

| Command | Purpose |
| --- | --- |
| `npm run dev` | Development server |
| `npm run build` | Production build |
| `npm run start` | Run production build |
| `npm run lint` | ESLint |
| `npm run typecheck` | Strict TypeScript validation |
| `npm run test` | Vitest watch mode |
| `npm run test:run` | One-shot Vitest run |
| `npm run test:coverage` | Coverage run |
| `npm run test:e2e` | Playwright E2E |
| `npm run format` | Apply Prettier |
| `npm run format:check` | Verify formatting |
| `npm run db:start` | Start local Supabase |
| `npm run db:stop` | Stop local Supabase |
| `npm run db:reset` | Rebuild local database |
| `npm run db:types` | Generate DB types |

### Verification Philosophy

VENTRIX tests more than UI rendering.

The verification suite includes:

- component tests;
- schema constraints;
- RLS enforcement;
- RPC authorization;
- concurrency races;
- role isolation;
- event transition guards;
- dynamic scenario determinism;
- scoring correctness;
- financial invariants;
- load simulations;
- full competition rehearsals;
- realtime convergence and recovery.

The project has dedicated SQL verification suites under `supabase/tests/` and higher-level simulation/rehearsal tooling documented in [docs/TESTING_STRATEGY.md](docs/TESTING_STRATEGY.md).

---

## Production Operations

VENTRIX includes operational tooling intended for live-event reliability.

### Health Check

```http
GET /api/health
```

The endpoint exposes safe operational information such as:

- application status;
- database reachability;
- server timestamp;
- deployed commit identifier.

### Pre-Event Readiness

Before competition start, operators should verify:

- required staff exists;
- teams are provisioned;
- participant rosters are complete;
- dynamic Round 1 scenarios are initialized;
- required environment variables are configured;
- database migrations are current;
- health endpoint is green;
- event state is correct.

See:

- [docs/PRODUCTION_RUNBOOK.md](docs/PRODUCTION_RUNBOOK.md)
- [docs/EVENT_DAY_CHECKLIST.md](docs/EVENT_DAY_CHECKLIST.md)

### Recovery Model

Production recovery favors:

- idempotent database operations;
- authoritative snapshot reconciliation;
- controlled market freeze;
- explicit rollback planning;
- pre-migration backups;
- avoiding unsafe reverse migrations during a live event.

---

## Documentation

VENTRIX maintains extensive engineering documentation.

| Document | Purpose |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Repository-level engineering instructions |
| [docs/PRODUCT_REQUIREMENTS.md](docs/PRODUCT_REQUIREMENTS.md) | Product requirements |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System architecture |
| [docs/ENGINEERING_STANDARDS.md](docs/ENGINEERING_STANDARDS.md) | Engineering standards |
| [docs/IMPLEMENTATION_ROADMAP.md](docs/IMPLEMENTATION_ROADMAP.md) | Implementation roadmap |
| [docs/SECURITY_MODEL.md](docs/SECURITY_MODEL.md) | Security and financial integrity |
| [docs/TESTING_STRATEGY.md](docs/TESTING_STRATEGY.md) | Testing strategy |
| [docs/PRODUCTION_RUNBOOK.md](docs/PRODUCTION_RUNBOOK.md) | Production operations |
| [docs/EVENT_DAY_CHECKLIST.md](docs/EVENT_DAY_CHECKLIST.md) | Event-day checklist |
| [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md) | VENTRIX design system |
| [docs/STAFF_ACCESS_MANAGEMENT.md](docs/STAFF_ACCESS_MANAGEMENT.md) | Staff and participant access |
| [docs/R1_CASE_SIMULATION_MODEL.md](docs/R1_CASE_SIMULATION_MODEL.md) | Round 1 simulation model |
| [docs/REQUIREMENTS_TRACEABILITY.md](docs/REQUIREMENTS_TRACEABILITY.md) | Requirements traceability |
| [docs/DECISION_LOG.md](docs/DECISION_LOG.md) | Architectural decision log |
| [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md) | Tracked unresolved questions |

---

## Non-Goals

VENTRIX is deliberately **not** intended to be:

- a real securities exchange, brokerage, trading venue, or financial-advice platform;
- a system for custody, transfer, or settlement of real money;
- a generic no-code hackathon builder;
- a client-authoritative realtime game;
- a substitute for institutional identity, payment, legal, or compliance systems;
- proof that AI-assisted cheating is impossible.

Equity Credits, valuations, cap-table effects, and investments inside VENTRIX are **competition mechanics only** and have no real-world monetary or ownership effect.

---

## Engineering Principles

VENTRIX is built around a few non-negotiable principles.

### 1. Database Authority

Critical competition and financial state must remain authoritative in PostgreSQL.

### 2. Determinism

A competition engine should be reproducible, testable, and explainable.

### 3. Defense in Depth

No single UI, middleware, API, RPC, or RLS layer should be the only line of defense.

### 4. Atomicity Over Optimism

Concurrency-sensitive actions must be correct even when requests arrive simultaneously.

### 5. Auditability

Administrators should be able to explain why a state changed and which operation caused it.

### 6. Event Resilience

A network interruption should not silently corrupt competition state.

### 7. Fairness by Construction

Rules, timers, qualification, tie-breaking, and settlement should be encoded consistently rather than decided manually during the event.

---

## Repository Governance

VENTRIX uses a maintainer-led governance model. Architectural authority, security-sensitive changes, release decisions, competition-rule changes, and licensing decisions remain with the repository maintainer.

Before opening a substantial change, read:

- [GOVERNANCE.md](GOVERNANCE.md) — decision rights, change classes, review expectations, and release authority;
- [CONTRIBUTING.md](CONTRIBUTING.md) — development and pull-request workflow;
- [SECURITY.md](SECURITY.md) — vulnerability reporting and safe-research boundaries;
- [SUPPORT.md](SUPPORT.md) — where to ask usage questions and what information to provide;
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) — collaboration and event-integrity expectations.

---

## Contributing

VENTRIX is currently maintained as a controlled project.

Before contributing:

1. read [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md);
2. review [AGENTS.md](AGENTS.md);
3. follow the existing architecture and module boundaries;
4. preserve database invariants;
5. add tests for behavior changes;
6. never commit credentials or production secrets;
7. do not weaken RLS or RPC authorization to make a feature "work";
8. do not modify scoring or financial behavior without corresponding documentation and verification updates.

For substantial architectural changes, update the relevant decision and architecture documentation in the same pull request.

---

## Security

Do **not** disclose security vulnerabilities in a public issue.

Read [SECURITY.md](SECURITY.md) for:

- supported versions;
- private disclosure process;
- vulnerability severity expectations;
- sensitive areas;
- safe testing boundaries;
- credential exposure procedure.

---

## License

VENTRIX is **not released under an open-source license**.

The repository is distributed under the terms in [LICENSE](LICENSE). Unless you have explicit written permission from the copyright holder, you may not copy, redistribute, sell, sublicense, repackage, deploy as a competing hosted service, or create a substantially equivalent commercial product from this codebase.

Third-party dependencies remain subject to their own licenses.

---

## Maintainer

**Divyank Bhardwaj**  
GitHub: [@DIVYANK-BHARDWAJ](https://github.com/DIVYANK-BHARDWAJ)

---

<p align="center">
  <strong>VENTRIX</strong><br/>
  Build. Survive. Invest. Dominate.
</p>
