import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import HomePage from "@/app/(public)/page";
import { ParticipantShell } from "@/modules/teams/components/participant-shell";
import type { ParticipantShellData } from "@/modules/teams/types";

vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }),
}));

vi.mock("@/modules/teams/server/actions", () => ({
  logoutAction: vi.fn(),
}));

afterEach(() => {
  cleanup();
});

describe("Navigation Completeness Amendment", () => {
  it("landing page provides visible navigation to /join, /login, and /leaderboard", () => {
    render(<HomePage />);
    const links = screen.getAllByRole("link");
    const hrefs = links.map((l) => l.getAttribute("href"));

    expect(hrefs).toContain("/join");
    expect(hrefs).toContain("/login");
    expect(hrefs).toContain("/leaderboard");
  });

  it("ParticipantShell locks unavailable rounds in LOBBY with clear reasons and unlocks in R3_ARENA_LIVE", () => {
    const baseData: ParticipantShellData = {
      userEmail: null,
      fullName: "Divyank Bhardwaj",
      systemRole: "PARTICIPANT",
      teamId: "t-1",
      teamName: "Apex Dynamics",
      domain: "FinTech",
      teamStatus: "ACTIVE_R1",
      teamRole: "CEO",
      currentPhase: "LOBBY",
    };

    const { rerender } = render(
      <ParticipantShell data={baseData} activeHref="/team">
        <div>Hub</div>
      </ParticipantShell>
    );

    // Team Dashboard & Leaderboard are enabled links; R1/R2/R3 are locked in LOBBY
    expect(
      screen.getAllByRole("link", { name: /Team Dashboard/i }).length
    ).toBeGreaterThan(0);
    expect(
      screen.getAllByRole("link", { name: /Leaderboard/i }).length
    ).toBeGreaterThan(0);
    expect(screen.getByText(/Founder’s Gauntlet/i)).toHaveAttribute(
      "aria-disabled",
      "true"
    );
    expect(screen.getByText(/Build & Value/i)).toHaveAttribute(
      "aria-disabled",
      "true"
    );
    expect(screen.getByText(/Equity Arena/i)).toHaveAttribute(
      "aria-disabled",
      "true"
    );

    rerender(
      <ParticipantShell
        data={{ ...baseData, currentPhase: "R3_ARENA_LIVE" }}
        activeHref="/team"
      >
        <div>Hub</div>
      </ParticipantShell>
    );

    expect(
      screen.getAllByRole("link", { name: /Founder’s Gauntlet/i }).length
    ).toBeGreaterThan(0);
    expect(
      screen.getAllByRole("link", { name: /Build & Value/i }).length
    ).toBeGreaterThan(0);
    expect(
      screen.getAllByRole("link", { name: /Equity Arena/i }).length
    ).toBeGreaterThan(0);
  });
});
