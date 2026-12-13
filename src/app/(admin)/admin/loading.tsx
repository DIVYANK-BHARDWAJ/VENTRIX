import { VentrixLoadingState } from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";

export default function AdminLoading() {
  return (
    <VentrixShell phaseLabel="SYNCING..." identityLabel="ADMIN CONTROL TOWER">
      <VentrixLoadingState rows={5} />
    </VentrixShell>
  );
}
