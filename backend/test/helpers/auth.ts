import { verifyAccessToken, type AccessClaims } from '../../src/lib/auth/jwt.js';
import { authResponseContract, type AuthResponseContract } from '../contract/auth.contract.js';
import type { TestApp } from './app.js';
import { testConfig } from './config.js';

export async function sendCode(t: TestApp, phone: string): Promise<string> {
  const res = await t.app.inject({ method: 'POST', url: '/auth/otp/send', payload: { phone } });
  if (res.statusCode !== 200) throw new Error(`send failed: ${res.body}`);
  const code = t.sms.lastCodeFor(phone);
  if (!code) throw new Error('no code sent');
  return code;
}

export function verify(t: TestApp, phone: string, code: string) {
  return t.app.inject({ method: 'POST', url: '/auth/otp/verify', payload: { phone, code } });
}

/** Full login: send + verify. Returns the parsed, contract-checked response. */
export async function login(t: TestApp, phone: string): Promise<AuthResponseContract> {
  const code = await sendCode(t, phone);
  const res = await verify(t, phone, code);
  if (res.statusCode !== 200) throw new Error(`verify failed: ${res.body}`);
  return authResponseContract.parse(res.json());
}

export function claimsOf(t: TestApp, accessToken: string): Promise<AccessClaims> {
  return verifyAccessToken(testConfig.jwtSecret, accessToken, t.clock.now());
}
