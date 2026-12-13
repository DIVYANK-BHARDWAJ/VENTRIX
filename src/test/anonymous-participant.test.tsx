import { cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";
import { AdminTeamsWorkspace } from "@/modules/teams/components/admin-teams-workspace";
import { OnboardingForm } from "@/modules/teams/components/onboarding-form";
import type { AdminTeamManagementSnapshot } from "@/modules/teams/types";

const mockPush = vi.fn();
const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: mockPush, refresh: mockRefresh }),
}));

const mockCheckAction = vi.fn();
const mockJoinAction = vi.fn();
vi.mock("@/modules/teams/server/actions", () => ({
  checkTeamAvailabilityAction: (...args: unknown[]) => mockCheckAction(...args),
  joinTeamAction: (...args: unknown[]) => mockJoinAction(...args),
}));

const mockCreateTeamAction = vi.fn();
const mockGetTeamsAction = vi.fn();
const mockReleaseRoleAction = vi.fn();
const mockReassignRoleAction = vi.fn();
vi.mock("@/modules/teams/server/admin-actions", () => ({
  adminCreateTeamAction: (...args: unknown[]) => mockCreateTeamAction(...args),
  adminGetTeamsAndRostersAction: (...args: unknown[]) =>
    mockGetTeamsAction(...args),
  adminReleaseParticipantRoleAction: (...args: unknown[]) =>
    mockReleaseRoleAction(...args),
  adminReassignParticipantRoleAction: (...args: unknown[]) =>
    mockReassignRoleAction(...args),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("Participant Identity Amendment — /join & /admin/teams UI", () => {
  it("renders /join OnboardingForm without email or password fields and submits with display name", async () => {
    const user = userEvent.setup();
    mockCheckAction.mockResolvedValue({
      ok: true,
      data: {
        teamName: "Apex Dynamics",
        domain: "FinTech",
        roles: {
          CEO: "AVAILABLE",
          CTO: "TAKEN",
          CFO: "AVAILABLE",
          CMO: "AVAILABLE",
        },
        claimedNames: { CTO: "Existing CTO" },
      },
    });
    mockJoinAction.mockResolvedValue({
      ok: true,
      data: {
        teamId: "t-1",
        teamName: "Apex Dynamics",
        domain: "FinTech",
        teamRole: "CEO",
        displayName: "Divyank Bhardwaj",
      },
    });

    render(<OnboardingForm />);

    // Zero email or password fields
    expect(screen.queryByLabelText(/Email/i)).not.toBeInTheDocument();
    expect(screen.queryByLabelText(/Password/i)).not.toBeInTheDocument();

    await user.type(screen.getByLabelText(/Team Code/i), "eqt-7k9p");
    await user.click(screen.getByRole("button", { name: /Check Team/i }));

    await waitFor(() => {
      expect(screen.getByText("Apex Dynamics")).toBeInTheDocument();
    });
    expect(screen.getByText("Existing CTO")).toBeInTheDocument();

    await user.type(screen.getByLabelText(/Your Name/i), "Divyank Bhardwaj");
    await user.click(screen.getByRole("button", { name: /^CEO/i }));
    await user.click(screen.getByRole("button", { name: /Join Team/i }));

    await waitFor(() => {
      expect(mockJoinAction).toHaveBeenCalledWith({
        teamCode: "EQT-7K9P",
        displayName: "Divyank Bhardwaj",
        teamRole: "CEO",
      });
    });
    expect(mockPush).toHaveBeenCalledWith("/team");
  });

  it("renders AdminTeamsWorkspace with participant names (no emails) and controlled role recovery", async () => {
    const user = userEvent.setup();
    const snapshot: AdminTeamManagementSnapshot = {
      teams: [
        {
          teamId: "11111111-1111-4111-8111-111111111111",
          name: "Apex Dynamics",
          teamCode: "EQT-7K9P",
          domain: "FinTech",
          status: "ACTIVE_R1",
          createdAt: "2026-12-13T00:00:00Z",
          claimedCount: 2,
          roles: {
            CEO: { userId: "u-1", fullName: "Divyank Bhardwaj" },
            CTO: { userId: "u-2", fullName: "Aarav Mehta" },
            CFO: null,
            CMO: null,
          },
        },
      ],
      auditLogs: [],
    };

    mockReleaseRoleAction.mockResolvedValue({
      ok: true,
      data: {
        teamId: "11111111-1111-4111-8111-111111111111",
        releasedRole: "CTO",
      },
    });
    mockGetTeamsAction.mockResolvedValue({ ok: true, data: snapshot });

    render(
      <AdminTeamsWorkspace initialSnapshot={snapshot} currentPhase="LOBBY" />
    );

    expect(screen.getByText("EQT-7K9P")).toBeInTheDocument();
    expect(screen.getByText("Divyank Bhardwaj")).toBeInTheDocument();
    expect(screen.getByText("2/4")).toBeInTheDocument();

    await user.click(screen.getByTitle("Release CTO"));
    expect(
      screen.getByRole("dialog", { name: /Confirm Participant Role Recovery/i })
    ).toBeInTheDocument();

    await user.click(screen.getByRole("button", { name: /Confirm Recovery/i }));
    await waitFor(() => {
      expect(mockReleaseRoleAction).toHaveBeenCalledWith({
        teamId: "11111111-1111-4111-8111-111111111111",
        teamRole: "CTO",
        confirmActiveEvent: true,
      });
    });
  });
});
