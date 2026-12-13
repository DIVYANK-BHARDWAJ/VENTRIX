import { VentrixLoadingState } from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";

export default function JudgeLoading() {
  return (
    <VentrixShell phaseLabel="SYNCING..." identityLabel="JUDGE PORTAL">
      <VentrixLoadingState rows={4} />
    </VentrixShell>
  );
}
