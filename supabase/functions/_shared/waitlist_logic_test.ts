// Gene - Dec, 25, 2026: Deno unit tests for waitlist offer expiration sweep and FIFO cascade
import { assertEquals } from 'https://deno.land/std@0.177.0/testing/asserts.ts';
import {
  findExpiredWaitlistOffers,
  selectNextWaitlistCandidate,
  type WaitlistCandidate,
} from './waitlist_logic.ts';

Deno.test('findExpiredWaitlistOffers isolates only offered entries past offerExpiresAt', () => {
  const now = Date.parse('2027-02-01T12:00:00Z');
  const entries: WaitlistCandidate[] = [
    {
      id: 'wl-expired',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-02',
      status: 'offered',
      offerExpiresAt: '2027-02-01T11:45:00Z',
      createdAt: '2027-02-01T08:00:00Z',
    },
    {
      id: 'wl-active',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-02',
      status: 'offered',
      offerExpiresAt: '2027-02-01T12:25:00Z',
      createdAt: '2027-02-01T08:30:00Z',
    },
    {
      id: 'wl-waiting',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-02',
      status: 'waiting',
      createdAt: '2027-02-01T09:00:00Z',
    },
  ];

  const expired = findExpiredWaitlistOffers(entries, now);
  assertEquals(expired.map((e) => e.id), ['wl-expired']);
});

Deno.test('selectNextWaitlistCandidate picks earliest FIFO waiting client matching business, service, and date', () => {
  const entries: WaitlistCandidate[] = [
    {
      id: 'wl-second',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-02',
      status: 'waiting',
      createdAt: '2027-02-01T10:00:00Z',
    },
    {
      id: 'wl-first',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-02',
      status: 'waiting',
      createdAt: '2027-02-01T09:00:00Z',
    },
    {
      id: 'wl-other-day',
      businessId: 'biz-1',
      serviceId: 'svc-1',
      preferredDate: '2027-02-03',
      status: 'waiting',
      createdAt: '2027-02-01T07:00:00Z',
    },
  ];

  const winner = selectNextWaitlistCandidate(entries, {
    businessId: 'biz-1',
    serviceId: 'svc-1',
    preferredDate: '2027-02-02',
  });
  assertEquals(winner?.id, 'wl-first');

  const runnerUp = selectNextWaitlistCandidate(entries, {
    businessId: 'biz-1',
    serviceId: 'svc-1',
    preferredDate: '2027-02-02',
    excludeIds: new Set(['wl-first']),
  });
  assertEquals(runnerUp?.id, 'wl-second');
});
