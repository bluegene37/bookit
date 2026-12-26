// Gene - Dec, 25, 2026: pure waitlist offer expiration and FIFO cascade selector for dispatch-reminders

export interface WaitlistCandidate {
  id: string;
  businessId: string;
  serviceId: string;
  preferredDate: string;
  status: 'waiting' | 'offered' | 'claimed' | 'expired' | 'cancelled';
  offerExpiresAt?: string | null;
  createdAt: string;
}

export function findExpiredWaitlistOffers(
  entries: WaitlistCandidate[],
  nowMs: number = Date.now(),
): WaitlistCandidate[] {
  return entries.filter((entry) => {
    if (entry.status !== 'offered') return false;
    if (!entry.offerExpiresAt) return false;
    const expiresMs = Date.parse(entry.offerExpiresAt);
    return !Number.isNaN(expiresMs) && expiresMs <= nowMs;
  });
}

export function selectNextWaitlistCandidate(
  entries: WaitlistCandidate[],
  params: {
    businessId: string;
    serviceId: string;
    preferredDate: string;
    excludeIds?: Set<string>;
  },
): WaitlistCandidate | null {
  const excluded = params.excludeIds ?? new Set<string>();
  const matching = entries
    .filter(
      (entry) =>
        entry.status === 'waiting' &&
        !excluded.has(entry.id) &&
        entry.businessId === params.businessId &&
        entry.serviceId === params.serviceId &&
        entry.preferredDate === params.preferredDate,
    )
    .sort((a, b) => Date.parse(a.createdAt) - Date.parse(b.createdAt));

  return matching.length > 0 ? matching[0] : null;
}
