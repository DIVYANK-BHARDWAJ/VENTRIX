import { createHash, randomInt, timingSafeEqual } from "node:crypto";

export class StaffServiceError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.name = "StaffServiceError";
    this.code = code;
  }
}

export function timingSafeSecretMatch(
  provided: string,
  expected: string
): boolean {
  const providedDigest = createHash("sha256").update(provided, "utf8").digest();
  const expectedDigest = createHash("sha256").update(expected, "utf8").digest();
  return timingSafeEqual(providedDigest, expectedDigest);
}

const UPPER = "ABCDEFGHJKLMNPQRSTUVWXYZ";
const LOWER = "abcdefghijkmnopqrstuvwxyz";
const DIGITS = "23456789";
const SYMBOLS = "!@#$%^&*_-+=";
const ALL = UPPER + LOWER + DIGITS + SYMBOLS;

export function generateSecureTemporaryPassword(length = 16): string {
  const chars: string[] = [
    UPPER.charAt(randomInt(UPPER.length)),
    LOWER.charAt(randomInt(LOWER.length)),
    DIGITS.charAt(randomInt(DIGITS.length)),
    SYMBOLS.charAt(randomInt(SYMBOLS.length)),
  ];

  for (let i = 4; i < length; i++) {
    chars.push(ALL.charAt(randomInt(ALL.length)));
  }

  for (let i = chars.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    const tmp = chars[i] ?? "";
    chars[i] = chars[j] ?? "";
    chars[j] = tmp;
  }

  return chars.join("");
}

export function mapStaffError(raw: string): { code: string; message: string } {
  const upper = raw.toUpperCase();

  if (upper.includes("BOOTSTRAP_ALREADY_COMPLETED")) {
    return {
      code: "BOOTSTRAP_ALREADY_COMPLETED",
      message:
        "Bootstrap is permanently closed because an ADMIN account already exists.",
    };
  }
  if (upper.includes("INVALID_BOOTSTRAP_SECRET")) {
    return {
      code: "INVALID_BOOTSTRAP_SECRET",
      message: "Invalid bootstrap secret.",
    };
  }
  if (upper.includes("BOOTSTRAP_SECRET_NOT_CONFIGURED")) {
    return {
      code: "BOOTSTRAP_SECRET_NOT_CONFIGURED",
      message:
        "Server bootstrap secret (VENTRIX_BOOTSTRAP_ADMIN_SECRET) is not configured.",
    };
  }
  if (
    upper.includes("ACCOUNT_ALREADY_EXISTS") ||
    upper.includes("ALREADY REGISTERED") ||
    upper.includes("ALREADY EXISTS") ||
    upper.includes("EMAIL_EXISTS")
  ) {
    return {
      code: "ACCOUNT_ALREADY_EXISTS",
      message: "An account with this email address already exists.",
    };
  }
  if (upper.includes("LAST_ADMIN_PROTECTION")) {
    return {
      code: "LAST_ADMIN_PROTECTION",
      message: "Cannot demote or deactivate the final active ADMIN account.",
    };
  }
  if (upper.includes("SELF_ROLE_CHANGE_FORBIDDEN")) {
    return {
      code: "SELF_ROLE_CHANGE_FORBIDDEN",
      message:
        "You cannot demote your own ADMIN account. Another ADMIN must perform this change.",
    };
  }
  if (upper.includes("SELF_DEACTIVATION_FORBIDDEN")) {
    return {
      code: "SELF_DEACTIVATION_FORBIDDEN",
      message: "You cannot deactivate your own active ADMIN account.",
    };
  }
  if (upper.includes("PARTICIPANT_HAS_TEAM")) {
    return {
      code: "PARTICIPANT_HAS_TEAM",
      message:
        "This user is already assigned to a competition team and cannot be converted to staff.",
    };
  }
  if (upper.includes("NOT_ADMIN")) {
    return {
      code: "NOT_ADMIN",
      message: "Administrator privileges are required.",
    };
  }
  if (upper.includes("UNAUTHENTICATED")) {
    return {
      code: "UNAUTHENTICATED",
      message: "Authentication required.",
    };
  }
  if (upper.includes("TARGET_USER_NOT_FOUND") || upper.includes("NOT_FOUND")) {
    return {
      code: "TARGET_USER_NOT_FOUND",
      message: "Target staff account was not found.",
    };
  }

  return {
    code: "STAFF_OPERATION_FAILED",
    message: raw || "Unable to complete staff management operation.",
  };
}
