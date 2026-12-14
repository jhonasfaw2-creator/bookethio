import { sendComeBackReminders } from './modules/growth/service.js';
import { buildApp } from './app.js';
import { ConfigError, loadConfig, type Config } from './config.js';
import { closeDb, createDb } from './db/client.js';
import { startJobs } from './jobs/scheduler.js';
import { MockSmsSender } from './lib/sms.js';
import { smsSenderFromConfig } from './lib/sms-providers.js';
import { OTP_TTL_MS } from './modules/auth/service.js';
import { expireRequests } from './modules/bookings/expire.js';
import { sendReminders } from './modules/bookings/reminders.js';
import { sendPushes } from './modules/notifications/push.js';
import { FcmPushSender, NoPushSender } from './lib/push.js';
import { gatewaysFromConfig } from './lib/payments/registry.js';
import {
  checkPayments,
  checkSentRefunds,
  releaseUnpaid,
  sendRefunds,
} from './modules/payments/service.js';

function readConfig(): Config {
  try {
    return loadConfig(process.env);
  } catch (err) {
    if (err instanceof ConfigError) {
      // One readable list of every bad setting, no stack trace.
      console.error(err.message);
      process.exit(1);
    }
    throw err;
  }
}

const SHUTDOWN_GRACE_MS = 10_000;
/** How often background jobs run. */
const JOBS_EVERY_MS = 60_000;
/** How often waiting push notifications are sent. */
const PUSH_EVERY_MS = 5_000;

async function main(): Promise<void> {
  const config = readConfig();
  const db = createDb(config.databaseUrl);
  // A real SMS company when configured; otherwise codes go to the log (config refuses that in
  // production).
  const sms =
    smsSenderFromConfig(config, OTP_TTL_MS / 60_000) ??
    new MockSmsSender((msg) => {
      app.log.info(msg);
    });
  // One set of payment companies for the API and the jobs (the mock one remembers in memory).
  const payments = gatewaysFromConfig(config);
  const app = await buildApp({ config, db, sms, payments });
  const push = config.fcmServiceAccount
    ? new FcmPushSender(config.fcmServiceAccount)
    : new NoPushSender();
  // Pushes go out within seconds; the other jobs can wait a minute.
  const stopPushes = push.enabled
    ? startJobs(
        [{ name: 'send-pushes', run: (now) => sendPushes({ db, push, log: app.log }, now) }],
        {
          everyMs: PUSH_EVERY_MS,
          now: () => new Date(),
          log: app.log,
        },
      )
    : () => Promise.resolve();
  const stopJobs = startJobs(
    [
      { name: 'expire-requests', run: (now) => expireRequests({ db }, now) },
      { name: 'send-reminders', run: (now) => sendReminders({ db, sms, log: app.log }, now) },
      // Payments (decision 25): ask about open checkouts, release unpaid times, send refunds.
      {
        name: 'check-payments',
        run: (now) => checkPayments({ config, db, sms, payments, log: app.log }, now),
      },
      { name: 'release-unpaid', run: (now) => releaseUnpaid({ db }, now) },
      { name: 'come-back', run: (now) => sendComeBackReminders({ db }, now) },
      { name: 'send-refunds', run: (now) => sendRefunds({ db, payments, log: app.log }, now) },
      {
        name: 'check-refunds',
        run: (now) => checkSentRefunds({ db, payments, log: app.log }, now),
      },
    ],
    {
      everyMs: JOBS_EVERY_MS,
      now: () => new Date(),
      log: app.log,
    },
  );

  let shuttingDown = false;
  const shutdown = (signal: NodeJS.Signals): void => {
    if (shuttingDown) return;
    shuttingDown = true;
    app.log.info({ signal }, 'shutting down');
    setTimeout(() => {
      app.log.error('shutdown took too long, forcing exit');
      process.exit(1);
    }, SHUTDOWN_GRACE_MS).unref();
    Promise.all([stopJobs(), stopPushes()])
      .then(() => app.close())
      .then(() => closeDb(db))
      .then(() => process.exit(0))
      .catch((err: unknown) => {
        app.log.error({ err }, 'error during shutdown');
        process.exit(1);
      });
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);

  await app.listen({ port: config.port, host: config.host });
}

main().catch((err: unknown) => {
  console.error('Failed to start:', err);
  process.exit(1);
});
