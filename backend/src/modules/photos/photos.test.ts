import sharp from 'sharp';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { cameraJpeg, photoForm } from '../../../test/helpers/images.js';
import { createBusiness } from '../../../test/helpers/providers.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

let t: TestApp;
let jpeg: Buffer;

beforeAll(async () => {
  t = await buildTestApp();
  await t.app.ready();
  jpeg = await cameraJpeg();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

const upload = (method: 'PUT' | 'POST', url: string, token: string, form: FormData) =>
  t.app.inject({ method, url, headers: bearer(token), payload: form });

const fetchPhoto = (path: string) => t.app.inject({ method: 'GET', url: path });

const PHOTO_PATH = /^\/uploads\/[a-f0-9]{32}\.webp$/;

async function customerToken() {
  return tokenFor(t, await createUser(t, { role: 'CUSTOMER', name: 'Selam' }));
}

describe('PUT /me/photo', () => {
  test('stores a smaller WebP copy with the camera data removed', async () => {
    const res = await upload('PUT', '/me/photo', await customerToken(), photoForm(jpeg));
    expect(res.statusCode).toBe(200);
    const photoUrl = res.json<{ user: { photoUrl: string } }>().user.photoUrl;
    expect(photoUrl).toMatch(PHOTO_PATH);

    const served = await fetchPhoto(photoUrl);
    expect(served.statusCode).toBe(200);
    expect(served.headers['content-type']).toBe('image/webp');
    expect(served.headers['cache-control']).toContain('immutable');
    const meta = await sharp(served.rawPayload).metadata();
    expect(meta.format).toBe('webp');
    expect(Math.max(meta.width, meta.height)).toBeLessThanOrEqual(512);
    expect(meta.exif).toBeUndefined();
  });

  test('a file that is not really a photo is refused', async () => {
    const fake = Buffer.from('<?php echo "hi"; ?>');
    const res = await upload('PUT', '/me/photo', await customerToken(), photoForm(fake));
    expect(res.statusCode).toBe(400);
    expect(res.json()).toMatchObject({ code: 'INVALID_IMAGE' });
  });

  test('a request without a file is refused', async () => {
    const res = await t.app.inject({
      method: 'PUT',
      url: '/me/photo',
      headers: bearer(await customerToken()),
      payload: new FormData(),
    });
    expect(res.statusCode).toBe(400);
  });

  test('over 10 MB is refused', async () => {
    const huge = Buffer.alloc(10 * 1_048_576 + 1, 1);
    const res = await upload('PUT', '/me/photo', await customerToken(), photoForm(huge));
    expect(res.statusCode).toBe(413);
  });

  test('needs a signed-in user', async () => {
    const res = await t.app.inject({ method: 'PUT', url: '/me/photo', payload: photoForm(jpeg) });
    expect(res.statusCode).toBe(401);
  });

  test('a new photo replaces the old one, and removing it clears it', async () => {
    const token = await customerToken();
    const first = (await upload('PUT', '/me/photo', token, photoForm(jpeg))).json<{
      user: { photoUrl: string };
    }>().user.photoUrl;
    await upload('PUT', '/me/photo', token, photoForm(jpeg));
    expect((await fetchPhoto(first)).statusCode).toBe(404);

    const removed = await t.app.inject({
      method: 'DELETE',
      url: '/me/photo',
      headers: bearer(token),
    });
    expect(removed.statusCode).toBe(200);
    expect(removed.json()).toMatchObject({ user: { photoUrl: null } });
  });
});

describe('business photos', () => {
  test('a cover photo shows on the public business page', async () => {
    const p = await createBusiness(t);
    const res = await upload('PUT', '/providers/me/cover', p.token, photoForm(jpeg));
    expect(res.statusCode).toBe(200);
    const coverUrl = res.json<{ coverUrl: string }>().coverUrl;
    expect(coverUrl).toMatch(PHOTO_PATH);

    const served = await sharp((await fetchPhoto(coverUrl)).rawPayload).metadata();
    expect(Math.max(served.width, served.height)).toBeLessThanOrEqual(1600);
    const detail = await t.app.inject({ method: 'GET', url: `/providers/${p.business.id}` });
    expect(detail.json()).toMatchObject({ coverUrl });
  });

  test('up to 8 gallery photos; one can be removed', async () => {
    const p = await createBusiness(t);
    const small = await cameraJpeg(400, 300);
    let gallery: string[] = [];
    for (let i = 0; i < 8; i++) {
      const res = await upload('POST', '/providers/me/gallery', p.token, photoForm(small));
      expect(res.statusCode).toBe(200);
      gallery = res.json<{ gallery: string[] }>().gallery;
    }
    expect(gallery).toHaveLength(8);

    const ninth = await upload('POST', '/providers/me/gallery', p.token, photoForm(small));
    expect(ninth.statusCode).toBe(409);
    expect(ninth.json()).toMatchObject({ code: 'GALLERY_FULL' });

    const [firstPhoto] = gallery;
    const key = firstPhoto?.split('/').pop() ?? '';
    const removed = await t.app.inject({
      method: 'DELETE',
      url: `/providers/me/gallery/${key}`,
      headers: bearer(p.token),
    });
    expect(removed.statusCode).toBe(200);
    expect(removed.json<{ gallery: string[] }>().gallery).toHaveLength(7);
    expect((await fetchPhoto(firstPhoto ?? '')).statusCode).toBe(404);
  });

  test('a customer has no business photos to change', async () => {
    const res = await upload('PUT', '/providers/me/cover', await customerToken(), photoForm(jpeg));
    expect(res.statusCode).toBe(403);
  });
});

test('only stored photo names are served', async () => {
  for (const path of ['/uploads/..%2Fpackage.json', '/uploads/abc.webp', '/uploads/x']) {
    expect((await fetchPhoto(path)).statusCode).toBe(404);
  }
});

test('deleting an account deletes its photo', async () => {
  const token = await customerToken();
  const photoUrl = (await upload('PUT', '/me/photo', token, photoForm(jpeg))).json<{
    user: { photoUrl: string };
  }>().user.photoUrl;
  await t.app.inject({ method: 'DELETE', url: '/auth/account', headers: bearer(token) });
  expect((await fetchPhoto(photoUrl)).statusCode).toBe(404);
});

describe("nobody can point at, or delete, someone else's photo", () => {
  test('profile and business edits ignore hand-written photo addresses', async () => {
    const victim = await customerToken();
    const victimPhoto = (await upload('PUT', '/me/photo', victim, photoForm(jpeg))).json<{
      user: { photoUrl: string };
    }>().user.photoUrl;

    // An attacker claims the victim's file as their own photo, cover and gallery...
    const attacker = await createBusiness(t);
    await t.app.inject({
      method: 'POST',
      url: '/auth/complete-profile',
      headers: bearer(attacker.token),
      payload: { accountType: 'PROVIDER', name: 'Mallory', photoUrl: victimPhoto },
    });
    const patched = await t.app.inject({
      method: 'PATCH',
      url: '/providers/me',
      headers: bearer(attacker.token),
      payload: { coverUrl: victimPhoto, gallery: [victimPhoto] },
    });
    expect(patched.json()).toMatchObject({ coverUrl: null, gallery: [] });

    // ...then replaces them, which deletes the old files. The victim's must survive.
    await upload('PUT', '/me/photo', attacker.token, photoForm(jpeg));
    await upload('PUT', '/providers/me/cover', attacker.token, photoForm(jpeg));
    expect((await fetchPhoto(victimPhoto)).statusCode).toBe(200);
  });
});
