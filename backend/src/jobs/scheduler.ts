/** A piece of background work, run on a timer. It must be safe to run on two servers at once. */
export interface Job {
  name: string;
  run: (now: Date) => Promise<unknown>;
}

export interface JobOptions {
  everyMs: number;
  now: () => Date;
  log: { error: (obj: object, msg: string) => void };
}

/**
 * Runs every job now and then once per interval, inside this process. A run that is still going
 * when the next tick comes is not doubled up; that tick is skipped. A failing job is logged and
 * the others still run. Returns `stop`, which waits for the run in progress.
 */
export function startJobs(jobs: Job[], opts: JobOptions): () => Promise<void> {
  let current: Promise<void> | null = null;
  let stopped = false;

  const runAll = async (): Promise<void> => {
    for (const job of jobs) {
      if (stopped) return;
      try {
        await job.run(opts.now());
      } catch (err) {
        opts.log.error({ err, job: job.name }, 'job failed');
      }
    }
  };
  const tick = (): void => {
    if (stopped || current) return;
    current = runAll().finally(() => {
      current = null;
    });
  };

  const first = setTimeout(tick, 0);
  const timer = setInterval(tick, opts.everyMs);
  first.unref();
  timer.unref();

  return async () => {
    stopped = true;
    clearTimeout(first);
    clearInterval(timer);
    await current;
  };
}
