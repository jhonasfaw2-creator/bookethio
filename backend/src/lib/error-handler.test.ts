import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { afterEach, describe, expect, test } from 'vitest';
import { z } from 'zod';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { conflict } from './errors.js';

let t: TestApp | undefined;

afterEach(async () => {
  await t?.close();
  t = undefined;
});

async function appWithTestRoutes(rateLimitMax?: number): Promise<FastifyInstance> {
  t = await buildTestApp(rateLimitMax ? { rateLimitMax } : {});
  const built = t.app;
  const typed = built.withTypeProvider<ZodTypeProvider>();
  typed.post('/t/body', { schema: { body: z.object({ phone: z.string() }) } }, () => ({
    ok: true,
  }));
  typed.get('/t/app-error', () => {
    throw conflict('SLOT_TAKEN', 'That time was just booked', { slot: 'x' });
  });
  typed.get('/t/crash', () => {
    throw new Error('db password is hunter2');
  });
  typed.delete('/t/item', () => ({ deleted: true }));
  typed.get('/t/syntax-bug', () => {
    JSON.parse('{not json');
    return {};
  });
  await built.ready();
  return built;
}

describe('error format', () => {
  test('schema validation failure returns VALIDATION_ERROR with field details', async () => {
    const res = await (
      await appWithTestRoutes()
    ).inject({
      method: 'POST',
      url: '/t/body',
      payload: {},
    });
    expect(res.statusCode).toBe(400);
    expect(res.json()).toEqual({
      error: 'Validation failed',
      code: 'VALIDATION_ERROR',
      details: { phone: expect.any(String) },
    });
  });

  test('malformed JSON returns VALIDATION_ERROR, not 500', async () => {
    const res = await (
      await appWithTestRoutes()
    ).inject({
      method: 'POST',
      url: '/t/body',
      headers: { 'content-type': 'application/json' },
      payload: '{"phone":',
    });
    expect(res.statusCode).toBe(400);
    expect(res.json()).toMatchObject({ error: 'Validation failed', code: 'VALIDATION_ERROR' });
  });

  test('AppError keeps its status, code, message and details', async () => {
    const res = await (await appWithTestRoutes()).inject({ method: 'GET', url: '/t/app-error' });
    expect(res.statusCode).toBe(409);
    expect(res.json()).toEqual({
      error: 'That time was just booked',
      code: 'SLOT_TAKEN',
      details: { slot: 'x' },
    });
  });

  test('unexpected errors return a generic 500 without leaking internals', async () => {
    const res = await (await appWithTestRoutes()).inject({ method: 'GET', url: '/t/crash' });
    expect(res.statusCode).toBe(500);
    expect(res.json()).toEqual({ error: 'Something went wrong', code: 'INTERNAL_ERROR' });
    expect(res.body).not.toContain('hunter2');
  });

  test('unknown route and unknown method return NOT_FOUND', async () => {
    const built = await appWithTestRoutes();
    for (const req of [
      { method: 'GET', url: '/nope' },
      { method: 'DELETE', url: '/t/app-error' },
    ] as const) {
      const res = await built.inject(req);
      expect(res.statusCode).toBe(404);
      expect(res.json()).toEqual({ error: 'Not found', code: 'NOT_FOUND' });
    }
  });

  test('oversized body returns PAYLOAD_TOO_LARGE', async () => {
    const res = await (
      await appWithTestRoutes()
    ).inject({
      method: 'POST',
      url: '/t/body',
      payload: { phone: 'x'.repeat(2 * 1024 * 1024) },
    });
    expect(res.statusCode).toBe(413);
    expect(res.json()).toMatchObject({ code: 'PAYLOAD_TOO_LARGE' });
  });

  test('every response carries an x-request-id header', async () => {
    const built = await appWithTestRoutes();
    for (const url of ['/t/app-error', '/nope']) {
      const res = await built.inject({ method: 'GET', url });
      expect(res.headers['x-request-id']).toEqual(expect.any(String));
    }
  });

  test('rate limit returns RATE_LIMITED in the error shape', async () => {
    const built = await appWithTestRoutes(3);
    for (let i = 0; i < 3; i++) {
      expect((await built.inject({ method: 'GET', url: '/t/app-error' })).statusCode).toBe(409);
    }
    const res = await built.inject({ method: 'GET', url: '/t/app-error' });
    expect(res.statusCode).toBe(429);
    expect(res.json()).toMatchObject({ code: 'RATE_LIMITED', error: expect.any(String) });
  });

  test("DELETE with the app's JSON content-type and no body succeeds", async () => {
    // The Flutter ApiClient sends Content-Type: application/json on every request.
    const res = await (
      await appWithTestRoutes()
    ).inject({
      method: 'DELETE',
      url: '/t/item',
      headers: { 'content-type': 'application/json' },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ deleted: true });
  });

  test("a SyntaxError inside server code is a 500, not the client's fault", async () => {
    const res = await (await appWithTestRoutes()).inject({ method: 'GET', url: '/t/syntax-bug' });
    expect(res.statusCode).toBe(500);
    expect(res.json()).toEqual({ error: 'Something went wrong', code: 'INTERNAL_ERROR' });
  });

  test('unsupported content type is a 415 client error in the error shape', async () => {
    const res = await (
      await appWithTestRoutes()
    ).inject({
      method: 'POST',
      url: '/t/body',
      headers: { 'content-type': 'text/xml' },
      payload: '<a/>',
    });
    expect(res.statusCode).toBe(415);
    expect(res.json()).toMatchObject({ code: 'UNSUPPORTED_MEDIA_TYPE', error: expect.any(String) });
  });
});
