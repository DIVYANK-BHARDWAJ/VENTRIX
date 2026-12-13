import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { AuthProfile } from "@/modules/auth/types";
import { OnboardingForm } from "@/modules/teams/components/onboarding-form";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import { TeamOverview } from "@/modules/teams/components/team-overview";
import {
  joinTeamSchema,
  teamCodeSchema,
} from "@/modules/teams/schemas/onboarding";
import type { ParticipantShellData } from "@/modules/teams/types";
import {
  evaluateOnboardingState,
  getOnboardingRedirectTarget,
  mapOnboardingRpcError,
} from "@/modules/teams/utils/errors";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/modules/teams/server/actions", () => ({
  checkTeamAvailabilityAction: vi.fn(),
  joinTeamAction: vi.fn(),
  logoutAction: vi.fn(),
}));

afterEach(() => {
  cleanup();
});

const baseProfile: AuthProfile = {
  id: "00000000-0000-0000-0000-000000000001",
  fullName: "Test User",
  systemRole: "PARTICIPANT",
  teamId: null,
  teamRole: null,
};

const sampleShellData: ParticipantShellData = {
  userEmail: "ceo@example.test",
  fullName: "Test CEO",
  systemRole: "PARTICIPANT",
  teamId: "00000000-0000-0000-0000-000000000010",
  teamName: "Alpha FinTech",
  domain: "FinTech",
  teamStatus: "ACTIVE_R1",
  teamRole: "CEO",
  currentPhase: "LOBBY",
};

describe("EWE-005 Onboarding Validation, State & Error Mapping", () => {
  it("validates team codes and canonical executive roles", () => {
    expect(teamCodeSchema.safeParse("A").success).toBe(false);
    expect(teamCodeSchema.safeParse("ALPHA7").success).toBe(true);
    expect(
      joinTeamSchema.safeParse({ teamCode: "ALPHA7", teamRole: "CEO" }).success
    ).toBe(true);
    expect(
      joinTeamSchema.safeParse({ teamCode: "ALPHA7", teamRole: "INTERN" })
        .success
    ).toBe(false);
  });

  it("maps RPC errors without exposing raw PostgreSQL details", () => {
    expect(mapOnboardingRpcError("ROLE_ALREADY_CLAIMED").code).toBe(
      "ROLE_ALREADY_CLAIMED"
    );
    expect(mapOnboardingRpcError("TEAM_NOT_FOUND").code).toBe("TEAM_NOT_FOUND");
    expect(mapOnboardingRpcError("ALREADY_ONBOARDED").code).toBe(
      "ALREADY_ONBOARDED"
    );
    expect(mapOnboardingRpcError("NOT_PARTICIPANT").code).toBe(
      "NOT_PARTICIPANT"
    );
    const unknown = mapOnboardingRpcError(
      'duplicate key value violates unique constraint "profiles_team_id_team_role_key"'
    );
    expect(unknown.code).toBe("ONBOARDING_FAILED");
    expect(unknown.message).not.toContain("profiles_team_id_team_role_key");
  });

  it("evaluates onboarding states and redirect rules including inconsistent cases", () => {
    const notJoined = evaluateOnboardingState(baseProfile);
    expect(notJoined.status).toBe("NOT_JOINED");
    expect(notJoined.onboarded).toBe(false);
    expect(getOnboardingRedirectTarget("/team", notJoined)).toBe(
      "/team/onboarding"
    );
    expect(
      getOnboardingRedirectTarget("/team/onboarding", notJoined)
    ).toBeNull();

    const joined = evaluateOnboardingState({
      ...baseProfile,
      teamId: "00000000-0000-0000-0000-000000000010",
      teamRole: "CTO",
    });
    expect(joined.status).toBe("JOINED");
    expect(joined.onboarded).toBe(true);
    expect(getOnboardingRedirectTarget("/team/onboarding", joined)).toBe(
      "/team"
    );
    expect(getOnboardingRedirectTarget("/team", joined)).toBeNull();

    const inconsistentTeamOnly = evaluateOnboardingState({
      ...baseProfile,
      teamId: "00000000-0000-0000-0000-000000000010",
      teamRole: null,
    });
    expect(inconsistentTeamOnly.inconsistent).toBe(true);
    expect(inconsistentTeamOnly.onboarded).toBe(false);
  });
});

describe("EWE-005 Onboarding Form & Participant Shell UI", () => {
  it("renders onboarding form with all 4 executive roles and allows selection", () => {
    render(<OnboardingForm />);
    expect(screen.getByText(/Status: NOT_JOINED/i)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /^CEO/i })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /^CTO/i })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /^CFO/i })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /^CMO/i })).toBeInTheDocument();

    const ctoBtn = screen.getByRole("button", { name: /^CTO/i });
    fireEvent.click(ctoBtn);
    expect(ctoBtn).toHaveAttribute("aria-pressed", "true");
  });

  it("renders ParticipantShell and TeamOverview with team, role, phase, and logout", () => {
    render(
      <ParticipantShell data={sampleShellData}>
        <TeamOverview data={sampleShellData} />
      </ParticipantShell>
    );
    expect(screen.getAllByText("Alpha FinTech").length).toBeGreaterThan(0);
    expect(screen.getAllByText("FinTech").length).toBeGreaterThan(0);
    expect(screen.getAllByText("CEO").length).toBeGreaterThan(0);
    expect(screen.getByText(/Phase: Lobby/i)).toBeInTheDocument();
    expect(screen.getByText(/Onboarding: JOINED/i)).toBeInTheDocument();
    expect(
      screen.getByRole("button", { name: /Log out/i })
    ).toBeInTheDocument();
  });
});
