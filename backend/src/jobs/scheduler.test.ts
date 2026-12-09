import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import { startJobs, type Job } from './scheduler.js';

beforeEach(() => {
  vi.useFakeTimers();
});
afterEach(() => {
  vi.useRealTimers();
});

const quietLog = () => ({ error: vi.fn() });
const at = new Date('2026-12-09T09:00:00Z');

describe('startJobs', () => {
  test('runs every job right away, then once per interval', async () => {
    const run = vi.fn(() => Promise.resolve());
    const stop = startJobs([{ name: 'expire', run }], {
      everyMs: 60_000,
      now: () => at,
      log: quietLog(),
    });
    await vi.advanceTimersByTimeAsync(0);
    expect(run).toHaveBeenCalledTimes(1);
    expect(run).toHaveBeenCalledWith(at);

    await vi.advanceTimersByTimeAsync(120_000);
    expect(run).toHaveBeenCalledTimes(3);
    await stop();
  });

  test('a failing job is logged and does not stop the others', async () => {
    const log = quietLog();
    const broken: Job = { name: 'broken', run: () => Promise.reject(new Error('db down')) };
    const ok = vi.fn(() => Promise.resolve());
    const stop = startJobs([broken, { name: 'ok', run: ok }], {
      everyMs: 60_000,
      now: () => at,
      log,
    });
    await vi.advanceTimersByTimeAsync(60_000);
    expect(ok).toHaveBeenCalledTimes(2);
    expect(log.error).toHaveBeenCalledWith(
      expect.objectContaining({ job: 'broken' }),
      'job failed',
    );
    await stop();
  });

  test('a slow run is never started twice at once', async () => {
    let running = 0;
    let most = 0;
    const slow: Job = {
      name: 'slow',
      run: async () => {
        running += 1;
        most = Math.max(most, running);
        await new Promise((r) => setTimeout(r, 150_000));
        running -= 1;
      },
    };
    const stop = startJobs([slow], { everyMs: 60_000, now: () => at, log: quietLog() });
    await vi.advanceTimersByTimeAsync(400_000);
    expect(most).toBe(1);
    const stopped = stop();
    await vi.advanceTimersByTimeAsync(150_000);
    await stopped;
  });

  test('stop waits for the run in progress and runs nothing after', async () => {
    let finished = false;
    const run = vi.fn(async () => {
      await new Promise((r) => setTimeout(r, 10_000));
      finished = true;
    });
    const stop = startJobs([{ name: 'job', run }], {
      everyMs: 60_000,
      now: () => at,
      log: quietLog(),
    });
    await vi.advanceTimersByTimeAsync(0);
    const stopped = stop();
    await vi.advanceTimersByTimeAsync(10_000);
    await stopped;
    expect(finished).toBe(true);
    await vi.advanceTimersByTimeAsync(300_000);
    expect(run).toHaveBeenCalledTimes(1);
  });
});
