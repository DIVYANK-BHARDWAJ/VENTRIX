# VENTRIX Design System (`EWE-019`)

## 1. Visual Direction
VENTRIX operates the **Equity Wars** live competition as a dark-first, high-contrast financial and broadcast exchange terminal:
- **Canvas**: `#090B0E` (near-black graphite)
- **Surfaces**: `--surface-1` (`#0F1318`), `--surface-2` (`#151B23`), `--surface-3` (`#1C242F`)
- **Primary Accent**: Electric Cyan (`#22D3EE` / `--primary`)
- **Semantic Tokens**:
  - `--positive`: `#10B981` (emerald)
  - `--negative`: `#EF4444` (red)
  - `--warning`: `#F59E0B` (amber)
  - `--strategic`: `#8B5CF6` (violet, used for classified intel / judging)
- **Borders & Radii**: Hairline `1px` borders (`--border`, `--border-strong`), restrained `6px–12px` radius, zero heavy drop shadows or generic glassmorphism.

## 2. Typography
- **UI Font**: `Inter` via `next/font/google` (`--font-sans`)
- **Data / Monospace Font**: `JetBrains Mono` via `next/font/google` (`--font-mono`)
- **Financial & Timer Discipline**: `.tabular-financial` (`font-variant-numeric: tabular-nums`) on all EC balances, equity percentages, countdown timers, and leaderboard scores.

## 3. Core Primitives (`src/components/ventrix/`)
- `src/components/ventrix/index.tsx`:
  - `VentrixWordmark`
  - `VentrixPanel`
  - `VentrixSection`
  - `VentrixStatus`
  - `VentrixLiveBadge`
  - `VentrixMetric`
  - `VentrixFinancialMetric`
  - `VentrixTimer`
  - `VentrixProgress`
  - `VentrixEmptyState`, `VentrixErrorState`, `VentrixSuccessState`, `VentrixWarningBanner`, `VentrixLoadingState`
- `src/components/ventrix/shell.tsx`:
  - `VentrixShell` (sticky broadcast top bar, navigation pills, phase status, identity pill, right action slot)

## 4. Zero-Cost Dependency Guarantee
All UI primitives, icons, typography, and styling use 100% free/open-source libraries (`next/font/google`, `lucide-react`, `recharts`, `tailwindcss`, `tw-animate-css`, `@base-ui/react`, `shadcn`). No paid UI kits, fonts, or external stock assets are used.
