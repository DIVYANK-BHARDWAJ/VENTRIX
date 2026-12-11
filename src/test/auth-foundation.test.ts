import fs from "node:fs";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { getPublicEnv } from "@/lib/env";
import {
  assertSystemRole,
  assertTeamMembership,
  assertTeamRole,
} from "@/modules/auth/server/policies";
import { ForbiddenError, type AuthContext } from "@/modules/auth/types";

vi.mock("server-only", () => ({}));

const sampleParticipant: AuthContext = {
  userId: "00000000-0000-0000-0000-000000000001",
  email: "ceo@ventrix.local",
  profile: {
    id: "00000000-0000-0000-0000-000000000001",
    fullName: "Test CEO",
    systemRole: "PARTICIPANT",
    teamId: "00000000-0000-0000-0000-000000000010",
    teamRole: "CEO",
  },
};

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("EWE-004 Environment & Client Boundary Security", () => {
  it("validates public environment variables and fails clearly when missing", () => {
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "");
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_ANON_KEY", "");
    expect(() => getPublicEnv()).toThrow(/NEXT_PUBLIC_SUPABASE_URL/);

    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "http://127.0.0.1:54321");
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_ANON_KEY", "test-anon-key");
    const env = getPublicEnv();
    expect(env.NEXT_PUBLIC_SUPABASE_URL).toBe("http://127.0.0.1:54321");
  });

  it("validates server-only environment variables", async () => {
    const { getServerEnv } = await import("@/lib/env.server");
    vi.stubEnv("SUPABASE_SERVICE_ROLE_KEY", "");
    expect(() => getServerEnv()).toThrow(/SUPABASE_SERVICE_ROLE_KEY/);

    vi.stubEnv("SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key");
    expect(getServerEnv().SUPABASE_SERVICE_ROLE_KEY).toBe(
      "test-service-role-key"
    );
  });

  it("never imports admin client or service role key in browser/client modules", () => {
    const filesToCheck = [
      "src/lib/supabase/client.ts",
      "src/lib/env.ts",
      "src/modules/auth/components/login-form.tsx",
      "src/app/(public)/page.tsx",
      "src/app/(public)/login/page.tsx",
    ];

    for (const relPath of filesToCheck) {
      const content = fs.readFileSync(
        path.resolve(process.cwd(), relPath),
        "utf8"
      );
      expect(content).not.toContain("SUPABASE_SERVICE_ROLE_KEY");
      expect(content).not.toContain("@/lib/supabase/admin");
      expect(content).not.toContain("@/lib/env.server");
    }

    const adminFile = fs.readFileSync(
      path.resolve(process.cwd(), "src/lib/supabase/admin.ts"),
      "utf8"
    );
    expect(adminFile).toContain('import "server-only"');
  });
});

describe("EWE-004 Role & Team Authorization Policies", () => {
  it("enforces system roles strictly", () => {
    expect(assertSystemRole(sampleParticipant, "PARTICIPANT")).toEqual(
      sampleParticipant
    );
    expect(() => assertSystemRole(sampleParticipant, "ADMIN")).toThrow(
      ForbiddenError
    );
    expect(() => assertSystemRole(sampleParticipant, "JUDGE")).toThrow(
      ForbiddenError
    );
  });

  it("enforces team membership and team roles", () => {
    expect(assertTeamMembership(sampleParticipant).profile.teamId).toBe(
      "00000000-0000-0000-0000-000000000010"
    );
    expect(assertTeamRole(sampleParticipant, "CEO").profile.teamRole).toBe(
      "CEO"
    );
    expect(() => assertTeamRole(sampleParticipant, "CFO")).toThrow(
      ForbiddenError
    );

    const unassigned: AuthContext = {
      ...sampleParticipant,
      profile: { ...sampleParticipant.profile, teamId: null, teamRole: null },
    };
    expect(() => assertTeamMembership(unassigned)).toThrow(ForbiddenError);
  });

  it("enforces RLS and SECURITY DEFINER hardening in the auth migration", () => {
    const rlsSql = fs.readFileSync(
      path.resolve(
        process.cwd(),
        "supabase/migrations/20261212002000_auth_and_rls.sql"
      ),
      "utf8"
    );
    expect(rlsSql).toContain("SET search_path = ''");
    expect(rlsSql).toContain(
      "REVOKE ALL ON public.r1_scenarios FROM anon, authenticated"
    );
    expect(rlsSql).toContain(
      "REVOKE INSERT, UPDATE, DELETE ON public.transactions_ledger FROM anon, authenticated"
    );
    expect(rlsSql).toContain(
      "GRANT UPDATE (full_name) ON public.profiles TO authenticated"
    );
  });
});
