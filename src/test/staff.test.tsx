import { cleanup, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { BootstrapAdminForm } from "@/modules/staff/components/bootstrap-admin-form";
import { StaffManagementWorkspace } from "@/modules/staff/components/staff-management-workspace";
import {
  bootstrapAdminInputSchema,
  changeStaffRoleInputSchema,
  createStaffInputSchema,
} from "@/modules/staff/schemas/staff";
import type { StaffWorkspaceSnapshot } from "@/modules/staff/types";
import {
  generateSecureTemporaryPassword,
  mapStaffError,
  timingSafeSecretMatch,
} from "@/modules/staff/utils/helpers";

const mockRefresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: mockRefresh, push: vi.fn() }),
}));

const mockBootstrapAction = vi.fn();
const mockGetWorkspaceAction = vi.fn();
const mockCreateStaffAction = vi.fn();
const mockChangeRoleAction = vi.fn();
const mockToggleStatusAction = vi.fn();
const mockResetPasswordAction = vi.fn();

vi.mock("@/modules/staff/server/actions", () => ({
  bootstrapFirstAdminAction: (...args: unknown[]) =>
    mockBootstrapAction(...args),
  getStaffWorkspaceAction: (...args: unknown[]) =>
    mockGetWorkspaceAction(...args),
  createStaffUserAction: (...args: unknown[]) => mockCreateStaffAction(...args),
  changeStaffRoleAction: (...args: unknown[]) => mockChangeRoleAction(...args),
  toggleStaffStatusAction: (...args: unknown[]) =>
    mockToggleStatusAction(...args),
  resetStaffPasswordAction: (...args: unknown[]) =>
    mockResetPasswordAction(...args),
}));

afterEach(() => {
  cleanup();
  vi.clearAllMocks();
});

describe("EWE-020 Staff Schemas & Helpers", () => {
  it("validates staff schemas and rejects invalid or unexpected fields", () => {
    expect(
      bootstrapAdminInputSchema.safeParse({
        fullName: "Lead Admin",
        email: "admin@ventrix.local",
        password: "Password123",
        bootstrapSecret: "super-secret-value",
      }).success
    ).toBe(true);

    expect(
      createStaffInputSchema.safeParse({
        fullName: "Judge One",
        email: "judge@ventrix.local",
        systemRole: "PARTICIPANT",
      }).success
    ).toBe(false);

    expect(
      createStaffInputSchema.safeParse({
        fullName: "Judge One",
        email: "not-an-email",
        systemRole: "JUDGE",
      }).success
    ).toBe(false);

    expect(
      createStaffInputSchema.safeParse({
        fullName: "Judge One",
        email: "judge@ventrix.local",
        systemRole: "JUDGE",
        temporaryPassword: "weak",
      }).success
    ).toBe(false);

    expect(
      changeStaffRoleInputSchema.safeParse({
        userId: "11111111-1111-4111-8111-111111111111",
        newRole: "ADMIN",
        extraField: true,
      }).success
    ).toBe(false);
  });

  it("matches secrets timing-safely, generates strong passwords, and maps errors", () => {
    expect(timingSafeSecretMatch("abc-123", "abc-123")).toBe(true);
    expect(timingSafeSecretMatch("abc-123", "abc-124")).toBe(false);
    expect(timingSafeSecretMatch("short", "much-longer-secret")).toBe(false);

    const pwd = generateSecureTemporaryPassword(16);
    expect(pwd.length).toBe(16);
    expect(/[A-Z]/.test(pwd)).toBe(true);
    expect(/[a-z]/.test(pwd)).toBe(true);
    expect(/[0-9]/.test(pwd)).toBe(true);

    expect(mapStaffError("BOOTSTRAP_ALREADY_COMPLETED").code).toBe(
      "BOOTSTRAP_ALREADY_COMPLETED"
    );
    expect(mapStaffError("User already registered").code).toBe(
      "ACCOUNT_ALREADY_EXISTS"
    );
    expect(mapStaffError("LAST_ADMIN_PROTECTION").code).toBe(
      "LAST_ADMIN_PROTECTION"
    );
  });
});

describe("EWE-020 BootstrapAdminForm & StaffManagementWorkspace UI", () => {
  const baseSnapshot: StaffWorkspaceSnapshot = {
    adminCount: 1,
    judgeCount: 1,
    activeAdminCount: 1,
    activeJudgeCount: 1,
    currentUserId: "11111111-1111-4111-8111-111111111111",
    members: [
      {
        userId: "11111111-1111-4111-8111-111111111111",
        email: "admin@ventrix.local",
        fullName: "Lead Admin",
        systemRole: "ADMIN",
        isActive: true,
        createdAt: "2026-12-13T00:00:00Z",
      },
      {
        userId: "22222222-2222-4222-8222-222222222222",
        email: "judge@ventrix.local",
        fullName: "Judge Alpha",
        systemRole: "JUDGE",
        isActive: true,
        createdAt: "2026-12-13T00:05:00Z",
      },
    ],
    auditLogs: [],
  };

  beforeEach(() => {
    mockGetWorkspaceAction.mockResolvedValue({
      ok: true,
      data: baseSnapshot,
    });
  });

  it("renders BootstrapAdminForm warning when secret is missing and submits when configured", async () => {
    const user = userEvent.setup();
    render(<BootstrapAdminForm secretConfigured={false} />);
    expect(
      screen.getByText(/Bootstrap Secret Not Configured/i)
    ).toBeInTheDocument();

    cleanup();
    mockBootstrapAction.mockResolvedValue({
      ok: true,
      data: {
        userId: "11111111-1111-4111-8111-111111111111",
        email: "admin@ventrix.local",
        fullName: "Lead Admin",
      },
    });

    render(<BootstrapAdminForm secretConfigured={true} />);
    await user.type(screen.getByLabelText(/Full Name/i), "Lead Admin");
    await user.type(
      screen.getByLabelText(/Admin Email/i),
      "admin@ventrix.local"
    );
    await user.type(screen.getByLabelText(/Password/i), "AdminPass123");
    await user.type(screen.getByLabelText(/Bootstrap Secret/i), "secret-123");
    await user.click(
      screen.getByRole("button", { name: /Create First Admin/i })
    );

    await waitFor(() => {
      expect(
        screen.getByText(/First Administrator Provisioned/i)
      ).toBeInTheDocument();
    });
  });

  it("creates a Judge, displays one-time temp password, and confirms role promotion", async () => {
    const user = userEvent.setup();
    mockCreateStaffAction.mockResolvedValue({
      ok: true,
      data: {
        userId: "33333333-3333-4333-8333-333333333333",
        email: "judge2@ventrix.local",
        fullName: "Judge Two",
        systemRole: "JUDGE",
        temporaryPassword: "TempPass#9988",
      },
    });
    mockChangeRoleAction.mockResolvedValue({
      ok: true,
      data: {
        userId: "22222222-2222-4222-8222-222222222222",
        newRole: "ADMIN",
      },
    });

    render(<StaffManagementWorkspace initialSnapshot={baseSnapshot} />);

    await user.type(screen.getByLabelText(/Full Name/i), "Judge Two");
    await user.type(
      screen.getByLabelText(/Email Address/i),
      "judge2@ventrix.local"
    );
    await user.click(screen.getByRole("button", { name: /Create JUDGE/i }));

    await waitFor(() => {
      expect(screen.getByText("TempPass#9988")).toBeInTheDocument();
    });

    await user.click(screen.getByRole("button", { name: /Promote to Admin/i }));
    expect(
      screen.getByRole("dialog", { name: /Confirm Staff Access Change/i })
    ).toBeInTheDocument();

    await user.click(screen.getByRole("button", { name: /Confirm Change/i }));
    await waitFor(() => {
      expect(mockChangeRoleAction).toHaveBeenCalledWith({
        userId: "22222222-2222-4222-8222-222222222222",
        newRole: "ADMIN",
      });
    });
  });
});
