import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import HomePage from "@/app/(public)/page";
import { appConfig } from "@/config/app";

afterEach(() => {
  cleanup();
});

describe("VENTRIX Application Foundation", () => {
  it("exposes VENTRIX as the application config name", () => {
    expect(appConfig.name).toBe("VENTRIX");
    expect(appConfig.eventName).toBe("Equity Wars");
  });

  it("renders VENTRIX on the landing page", () => {
    render(<HomePage />);
    expect(screen.getAllByText(/VENTRIX/i).length).toBeGreaterThan(0);
  });

  it("renders Equity Wars on the landing page", () => {
    render(<HomePage />);
    expect(screen.getAllByText(/Equity Wars/i).length).toBeGreaterThan(0);
  });
});
