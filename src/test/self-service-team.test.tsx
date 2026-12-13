import { cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, describe, expect, it, vi } from "vitest";
import { OnboardingForm } from "@/modules/teams/components/onboarding-form";
import { createSelfServiceTeamSchema } from "@/modules/teams/schemas/onboarding";
import { mapOnboardingRpcError } from "@/modules/teams/utils/errors";

const mockPush = vi.fn();
const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: mockPush, refresh: mockRefresh }),
}));

const mockCheckAction = vi.fn();
const mockJoinAction = vi.fn();
const mockCreateTeamAction = vi.fn();
vi.mock("@/modules/teams/server/actions", () => ({
  checkTeamAvailabilityAction: (...args: unknown[]) => mockCheckAction(...args),
  joinTeamAction: (...args: unknown[]) => mockJoinAction(...args),
  createTeamAction: (...args: unknown[]) => mockCreateTeamAction(...args),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("EWE-020R3 Participant Self-Service Team Creation", () => {
  it("validates createSelfServiceTeamSchema and maps new RPC errors", () => {
    expect(
      createSelfServiceTeamSchema.safeParse({
        teamName: "Apex Dynamics",
        displayName: "Divyank Bhardwaj",
        domain: "FinTech",
      }).success
    ).toBe(true);

    expect(
      createSelfServiceTeamSchema.safeParse({
        teamName: "Apex Dynamics",
        displayName: "Divyank Bhardwaj",
        domain: "Crypto",
      }).success
    ).toBe(false);

    expect(
      createSelfServiceTeamSchema.safeParse({
        teamName: "A",
        displayName: "Divyank",
        domain: "SaaS",
      }).success
    ).toBe(false);

    expect(
      createSelfServiceTeamSchema.safeParse({
        teamName: "Apex\nEvil",
        displayName: "Divyank",
        domain: "SaaS",
      }).success
    ).toBe(false);

    expect(
      createSelfServiceTeamSchema.safeParse({
        teamName: "Apex",
        displayName: "Divyank",
        domain: "SaaS",
        teamRole: "ADMIN",
      }).success
    ).toBe(false);

    expect(mapOnboardingRpcError("TEAM_CREATION_CLOSED").code).toBe(
      "TEAM_CREATION_CLOSED"
    );
    expect(mapOnboardingRpcError("TEAM_NAME_ALREADY_EXISTS").code).toBe(
      "TEAM_NAME_ALREADY_EXISTS"
    );
  });

  it("renders Create Team flow, creates team as CEO, displays shareable code, and continues to /team", async () => {
    const user = userEvent.setup();
    mockCreateTeamAction.mockResolvedValue({
      ok: true,
      data: {
        teamId: "t-new",
        teamName: "NovaGrid",
        teamCode: "EQT-9X4M2B",
        domain: "General Venture",
        teamRole: "CEO",
        displayName: "Divyank Bhardwaj",
      },
    });

    render(<OnboardingForm defaultMode="CREATE" />);

    expect(screen.queryByLabelText(/Email/i)).not.toBeInTheDocument();
    expect(screen.queryByLabelText(/Password/i)).not.toBeInTheDocument();
    expect(screen.queryByLabelText(/Team Code/i)).not.toBeInTheDocument();

    await user.type(screen.getByLabelText(/Team Name/i), "NovaGrid");
    await user.type(screen.getByLabelText(/Your Name/i), "Divyank Bhardwaj");
    await user.click(screen.getByRole("radio", { name: /FinTech/i }));
    await user.click(screen.getByRole("button", { name: /^Create Team$/i }));

    await waitFor(() => {
      expect(screen.getByTestId("generated-team-code")).toHaveTextContent(
        "EQT-9X4M2B"
      );
    });
    expect(
      screen.getAllByText(/Share this code with your CTO, CFO and CMO\./i)
        .length
    ).toBeGreaterThan(0);

    await user.click(
      screen.getByRole("button", { name: /Continue to Team Dashboard/i })
    );
    expect(mockPush).toHaveBeenCalledWith("/team");
  });
});
