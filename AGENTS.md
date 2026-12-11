# AGENTS.md — VENTRIX Engineering Instructions

This file defines persistent repository-level rules for all coding agents working on **VENTRIX** (the software platform operating the **Equity Wars** competition, specified in `Equity_Wars_Exchange_PRD.pdf`).

## 1. Platform & Domain Naming

- **Platform / Software Brand**: `VENTRIX`
- **Competition**: `Equity Wars`
- **Authoritative Spec**: `Equity_Wars_Exchange_PRD.pdf` (`v1.0`, 9 pages)
- **Preserved Domain Terminology**:
  - `The Genesis` / `The Founder's Gauntlet` (Round 1)
  - `The Build & Value` (Round 2)
  - `The Equity Arena` (Round 3)
  - `Equity Credits (EC)` (virtual currency, zero real-world monetary value)
  - Database table, column, enum, and RPC names defined in PRD Section 6 (`event_state`, `teams`, `profiles`, `r1_scenarios`, `r1_submissions`, `startups`, `offers`, `transactions_ledger`, `judge_scores`, `market_events`, `get_my_turn_view`, `place_investment_offer`, `accept_investment_offer`, `withdraw_or_reject_offer`, `freeze_and_reconcile_market`).

## 2. Architectural & Authority Rules

1. **Modular Monolith**: Keep all business domains inside one Next.js 16 + Supabase codebase with strict internal module boundaries (`src/modules/<domain>`). Do not introduce microservices.
2. **PostgreSQL Is Source of Truth**: Competition phase (`event_state`), team status, role claims, timers, Round 1 vitals, submissions, wallet balances (`available_ec`, `reserved_ec`), equity pools (`remaining_equity_pct`), offers, `transactions_ledger`, `judge_scores`, and final scores must be authoritative in PostgreSQL.
3. **Atomic Financial & State Mutations**: All wallet, escrow, equity, and Round 1 resolution mutations must execute inside PostgreSQL RPCs using `SELECT ... FOR UPDATE` in deterministic UUID order. Never compute or trust balances or scores from client state.
4. **Realtime Broadcast Only**: Use Supabase Realtime **Broadcast** channels for live updates. Never subscribe 250+ clients to `postgres_changes` on high-write tables. Clients must re-fetch authoritative snapshots after any reconnect.
5. **Supavisor Pooling**: Route all Next.js server database queries through Supabase Supavisor transaction pooling (port `6543`).

## 3. Security & Fair-Play Mandates

- **Round 1 Fog of War**: Direct `SELECT` on `r1_scenarios` MUST be revoked for `PARTICIPANT` users. Only `get_my_turn_view(p_turn)` (`SECURITY DEFINER`) may return the caller's role-specific payload.
- **Judge Independence**: Judge views (`/judge/round-2`, `/judge/round-3`) must NEVER expose live investor bid counts or total EC raised during Round 3.
- **SECURITY DEFINER Hardening**: Every `SECURITY DEFINER` function must set `SET search_path = public, pg_temp`, verify `auth.uid()` and role/phase permissions explicitly, and revoke `EXECUTE` from `PUBLIC` (granting only to `authenticated` as needed).
- **Secrets**: Never commit `.env` files or service-role keys. Keep `SUPABASE_SERVICE_ROLE_KEY` strictly server-side.

## 4. Coding & Verification Standards

- **Strict TypeScript**: `strict: true`, no `any` escapes, Zod validation at every API/Server Action boundary.
- **Single Source of Truth for Formulas**: Implement every scoring, normalization, and cap-table formula once in a tested domain module/DB function.
- **Open Questions**: Do NOT silently invent behavior for `BLOCKER` or `HIGH` items in [docs/OPEN_QUESTIONS.md](file:///C:/Users/DIVYANK%20BHARDWAJ/Desktop/Projects/VENTRIX/VENTRIX/docs/OPEN_QUESTIONS.md). Check approval status before implementing contested edge cases.
- **Honest Reporting**: Only report tests as passing if actually executed after the final edit. Mark unexecuted checks as `NOT_RUN`. Never fabricate output.
- **Protected Operations**: Never run destructive DB resets, paid infrastructure provisioning, or production deployments without explicit user approval.

<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:nextjs-agent-upgrade -->

## Next.js upgrade reminders

Upgrade reminders emitted by this project's installed Next.js CLI during `next dev` or `next build` are part of the `experimental.agentUpgrade` workflow. Follow these reminders' instructions while respecting user instructions declining upgrades.

<!-- END:nextjs-agent-upgrade -->
