export type StaffRole = "ADMIN" | "JUDGE";

export type StaffAuditAction =
  | "BOOTSTRAP_ADMIN_CREATED"
  | "STAFF_CREATED"
  | "STAFF_ROLE_CHANGED"
  | "STAFF_DEACTIVATED"
  | "STAFF_REACTIVATED"
  | "STAFF_PASSWORD_RESET";

export interface StaffMember {
  readonly userId: string;
  readonly email: string;
  readonly fullName: string | null;
  readonly systemRole: StaffRole;
  readonly isActive: boolean;
  readonly createdAt: string;
}

export interface StaffAuditEntry {
  readonly id: string;
  readonly actorUserId: string | null;
  readonly actorLabel: string;
  readonly targetUserId: string;
  readonly targetLabel: string;
  readonly action: StaffAuditAction;
  readonly oldRole: string | null;
  readonly newRole: string | null;
  readonly createdAt: string;
}

export interface StaffWorkspaceSnapshot {
  readonly adminCount: number;
  readonly judgeCount: number;
  readonly activeAdminCount: number;
  readonly activeJudgeCount: number;
  readonly currentUserId: string;
  readonly members: readonly StaffMember[];
  readonly auditLogs: readonly StaffAuditEntry[];
}

export interface BootstrapStatus {
  readonly completed: boolean;
  readonly secretConfigured: boolean;
}

export interface ProvisionedStaffResult {
  readonly userId: string;
  readonly email: string;
  readonly fullName: string;
  readonly systemRole: StaffRole;
  readonly temporaryPassword: string;
}

export interface ResetPasswordResult {
  readonly userId: string;
  readonly email: string;
  readonly temporaryPassword: string;
}
