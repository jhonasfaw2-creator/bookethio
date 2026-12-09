import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    environment: 'node',
    include: ['src/**/*.test.ts', 'test/**/*.test.ts'],
    globalSetup: ['test/global-setup.ts'],
    testTimeout: 30_000,
    hookTimeout: 120_000,
    coverage: {
      provider: 'v8',
      include: ['src/**'],
      exclude: ['src/server.ts', 'src/db/migrate.ts', 'src/**/*.test.ts'],
      thresholds: {
        lines: 85,
        functions: 85,
        branches: 80,
        statements: 85,
        // Login and security code is held to a higher bar (spec §11).
        'src/modules/auth/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        'src/lib/auth/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        // So is everything customers and providers touch.
        'src/modules/providers/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        'src/modules/categories/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        'src/modules/bookings/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        'src/modules/notifications/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
        'src/modules/admin/**': { lines: 90, functions: 90, branches: 85, statements: 90 },
      },
    },
  },
});
