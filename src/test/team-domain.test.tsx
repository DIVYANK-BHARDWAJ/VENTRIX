import { cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  getStartupDomainLabel,
  isValidStartupDomain,
  resolveStartupDomain,
  STARTUP_DOMAINS,
} from "@/modules/teams/constants/domains";
import { AdminTeamsWorkspace } from "@/modules/teams/components/admin-teams-workspace";
import { TeamOverview } from "@/modules/teams/components/team-overview";
import { updateTeamDomainSchema } from "@/modules/teams/schemas/onboarding";
import { mapOnboardingRpcError } from "@/modules/teams/utils/errors";

const mockPush = vi.fn();
const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: mockPush, refresh: mockRefresh }),
}));

const mockUpdateDomainAction = vi.fn();
vi.mock("@/modules/teams/server/actions", () => ({
  updateTeamDomainAction: (...args: unknown[]) =>
    mockUpdateDomainAction(...args),
}));

vi.mock("@/modules/teams/server/admin-actions", () => ({
  adminCreateTeamAction: vi.fn(),
  adminGetTeamsAndRostersAction: vi.fn(),
  adminReassignParticipantRoleAction: vi.fn(),
  adminReleaseParticipantRoleAction: vi.fn(),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("Team Domain Selection & Admin Visibility", () => {
  it("supports all 8 startup domains and rejects unknown domains", () => {
    expect(STARTUP_DOMAINS.length).toBe(8);
    expect(resolveStartupDomain("SAAS")?.label).toBe("SaaS");
    expect(resolveStartupDomain("FINTECH")?.label).toBe("FinTech");
    expect(resolveStartupDomain("HEALTHTECH")?.label).toBe("HealthTech");
    expect(resolveStartupDomain("MARKETPLACE")?.label).toBe("Marketplace");
    expect(resolveStartupDomain("CONSUMER")?.label).toBe("Consumer App");
    expect(resolveStartupDomain("EDTECH")?.label).toBe("EdTech");
    expect(resolveStartupDomain("CLIMATETECH")?.label).toBe("ClimateTech");
    expect(resolveStartupDomain("DEVELOPER_TOOLS")?.label).toBe(
      "Developer Tools"
    );

    expect(isValidStartupDomain("Crypto")).toBe(false);
    expect(getStartupDomainLabel("DEVELOPER_TOOLS")).toBe("Developer Tools");

    expect(updateTeamDomainSchema.safeParse({ domain: "EDTECH" }).success).toBe(
      true
    );
    expect(
      updateTeamDomainSchema.safeParse({ domain: "UnknownDomain" }).success
    ).toBe(false);

    expect(mapOnboardingRpcError("DOMAIN_LOCKED").code).toBe("DOMAIN_LOCKED");
    expect(mapOnboardingRpcError("INVALID_TEAM_DOMAIN").code).toBe(
      "INVALID_TEAM_DOMAIN"
    );
    expect(mapOnboardingRpcError("TEAM_DOMAIN_REQUIRED").code).toBe(
      "TEAM_DOMAIN_REQUIRED"
    );
  });

  it("allows CEO to update domain in LOBBY and locks control after R1 starts", async () => {
    const user = userEvent.setup();
    mockUpdateDomainAction.mockResolvedValue({
      ok: true,
      data: {
        teamId: "t-1",
        domain: "FinTech",
        scenariosRegenerated: false,
      },
    });

    const { rerender } = render(
      <TeamOverview
        data={{
          userEmail: null,
          fullName: "Alice CEO",
          systemRole: "PARTICIPANT",
          teamId: "t-1",
          teamName: "Alpha Ventures",
          domain: "SaaS",
          teamStatus: "ACTIVE_R1",
          teamRole: "CEO",
          currentPhase: "LOBBY",
        }}
      />
    );

    const select = screen.getByLabelText(/Startup Domain/i);
    await user.selectOptions(select, "FinTech");
    await user.click(screen.getByRole("button", { name: /Update Domain/i }));

    await waitFor(() => {
      expect(mockUpdateDomainAction).toHaveBeenCalledWith({
        domain: "FinTech",
      });
    });

    rerender(
      <TeamOverview
        data={{
          userEmail: null,
          fullName: "Alice CEO",
          systemRole: "PARTICIPANT",
          teamId: "t-1",
          teamName: "Alpha Ventures",
          domain: "FinTech",
          teamStatus: "ACTIVE_R1",
          teamRole: "CEO",
          currentPhase: "R1_ACTIVE",
        }}
      />
    );

    expect(screen.queryByLabelText(/Startup Domain/i)).not.toBeInTheDocument();
    expect(screen.getByText(/Locked for competition/i)).toBeInTheDocument();
  });

  it("displays team domains and domain filter on Admin Teams & Rosters", async () => {
    const user = userEvent.setup();
    render(
      <AdminTeamsWorkspace
        currentPhase="LOBBY"
        initialSnapshot={{
          teams: [
            {
              teamId: "t-1",
              name: "Alpha Ventures",
              teamCode: "EQT-A7K3Q9",
              domain: "FinTech",
              status: "ACTIVE_R1",
              createdAt: new Date().toISOString(),
              claimedCount: 4,
              roles: {
                CEO: { userId: "u1", fullName: "Alice" },
                CTO: { userId: "u2", fullName: "Bob" },
                CFO: { userId: "u3", fullName: "Carol" },
                CMO: { userId: "u4", fullName: "Dave" },
              },
            },
            {
              teamId: "t-2",
              name: "CloudPulse",
              teamCode: "EQT-B8M2R4",
              domain: "SaaS",
              status: "ACTIVE_R1",
              createdAt: new Date().toISOString(),
              claimedCount: 2,
              roles: {
                CEO: { userId: "u5", fullName: "Eve" },
                CTO: { userId: "u6", fullName: "Frank" },
                CFO: null,
                CMO: null,
              },
            },
          ],
          auditLogs: [],
        }}
      />
    );

    expect(screen.getByText("Alpha Ventures")).toBeInTheDocument();
    expect(screen.getByText("CloudPulse")).toBeInTheDocument();
    expect(screen.getByText("4/4 READY")).toBeInTheDocument();

    const filter = screen.getByLabelText(/Filter teams by domain/i);
    await user.selectOptions(filter, "FinTech");

    expect(screen.getByText("Alpha Ventures")).toBeInTheDocument();
    expect(screen.queryByText("CloudPulse")).not.toBeInTheDocument();
  });
});
