import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const migrationPath = path.resolve(
  process.cwd(),
  "supabase/migrations/20261211025600_initial_schema.sql"
);

describe("EWE-003 Initial Schema Migration Structural Checks", () => {
  const sql = fs.readFileSync(migrationPath, "utf8");

  it("defines all 10 required PRD tables", () => {
    const requiredTables = [
      "public.teams",
      "public.event_state",
      "public.profiles",
      "public.r1_scenarios",
      "public.r1_submissions",
      "public.startups",
      "public.offers",
      "public.transactions_ledger",
      "public.judge_scores",
      "public.market_events",
    ];

    for (const table of requiredTables) {
      expect(sql).toContain(`CREATE TABLE ${table}`);
    }
  });

  it("uses deterministic NUMERIC precision and never FLOAT or REAL", () => {
    expect(sql).not.toMatch(/\b(FLOAT|FLOAT4|FLOAT8|REAL|DOUBLE PRECISION)\b/i);
    expect(sql).toContain("NUMERIC(12, 2)");
    expect(sql).toContain("NUMERIC(14, 2)");
    expect(sql).toContain("NUMERIC(5, 2)");
    expect(sql).toContain("NUMERIC(3, 2)");
  });

  it("enforces core financial, self-investment, and V1 offer invariants", () => {
    expect(sql).toContain("CHECK (available_ec >= 0)");
    expect(sql).toContain("CHECK (reserved_ec >= 0)");
    expect(sql).toContain("CHECK (investor_team_id <> target_team_id)");
    expect(sql).toContain("max_equity_pct > 0 AND max_equity_pct <= 49");
    expect(sql).toContain("CHECK (min_investment_ec >= 50)");
    expect(sql).toContain("chk_transactions_ledger_type_integrity");
    expect(sql).not.toContain("'COUNTERED'");
  });

  it("excludes premature RLS policies and SECURITY DEFINER business RPCs", () => {
    const sqlWithoutComments = sql.replace(/--.*$/gm, "");
    expect(sqlWithoutComments).not.toMatch(/\bCREATE POLICY\b/i);
    expect(sqlWithoutComments).not.toMatch(/\bSECURITY DEFINER\b/i);
  });
});
