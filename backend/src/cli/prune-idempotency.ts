import { pathToFileURL } from 'node:url';
import { closeDb, createDb, type Db } from '../db/client.js';
import { pruneIdempotencyKeys } from '../lib/idempotency.js';

/** Deletes request keys older than 24 hours and reports the count (never the keys). */
export async function runPrune(db: Db, now: Date, log: (line: string) => void): Promise<number> {
  const removed = await pruneIdempotencyKeys(db, now);
  log(`Expired request keys removed: ${String(removed)}`);
  return removed;
}

// pnpm db:prune-idempotency (run daily once hosted)
const invokedDirectly = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) {
  const url = process.env.DATABASE_URL;
  if (!url) {
    console.error('Usage: DATABASE_URL=… pnpm db:prune-idempotency');
    process.exit(1);
  }
  const db = createDb(url, { max: 1 });
  runPrune(db, new Date(), (line) => {
    console.log(line);
  })
    .catch((err: unknown) => {
      console.error(err instanceof Error ? err.message : err);
      process.exitCode = 1;
    })
    .finally(() => closeDb(db));
}
