import { JWT } from 'google-auth-library';

/** One push: what the phone shows, plus data the app reads when it is tapped. */
export interface PushMessage {
  title: string;
  body: string;
  data: Record<string, string>;
}

/** `invalid-token`: the push service no longer knows this phone; forget the token. */
export type PushResult = 'sent' | 'invalid-token';

/** Sends pushes to phones. Firebase Cloud Messaging in production; nothing until configured. */
export interface PushSender {
  /** False when push is not set up: the push job then does not run at all. */
  readonly enabled: boolean;
  send(token: string, message: PushMessage): Promise<PushResult>;
}

/** Used until a Firebase project is configured (FCM_SERVICE_ACCOUNT). */
export class NoPushSender implements PushSender {
  readonly enabled = false;
  send(): Promise<PushResult> {
    return Promise.resolve('sent');
  }
}

/** The fields of a Firebase service-account key file that this sender uses. */
export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

/**
 * Firebase Cloud Messaging HTTP v1 API
 * (https://firebase.google.com/docs/cloud-messaging/send-message), signed in with a service
 * account through Google's own auth library, which also caches and renews the access token.
 *
 * The app registers each phone by its Firebase Installation ID (FID), and messages are addressed
 * to `fid`: the registration-token `token` field is deprecated
 * (https://firebase.google.com/docs/reference/fcm/rest/v1/projects.messages).
 *
 * FCM answers UNREGISTERED (404) for a token whose app was uninstalled or whose token expired,
 * and INVALID_ARGUMENT (400) for a malformed one; both mean the token should be deleted
 * (https://firebase.google.com/docs/cloud-messaging/manage-tokens).
 */
export class FcmPushSender implements PushSender {
  readonly enabled = true;
  private readonly auth: JWT;
  private readonly url: string;

  constructor(account: ServiceAccount) {
    this.auth = new JWT({
      email: account.client_email,
      key: account.private_key,
      scopes: [FCM_SCOPE],
    });
    this.url = `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`;
  }

  async send(token: string, message: PushMessage): Promise<PushResult> {
    try {
      await this.auth.request({
        url: this.url,
        method: 'POST',
        data: {
          message: {
            ...pushTarget(token),
            notification: { title: message.title, body: message.body },
            data: message.data,
            android: { priority: 'high', notification: { channel_id: 'bookings' } },
            apns: { payload: { aps: { sound: 'default' } } },
          },
        },
      });
      return 'sent';
    } catch (err) {
      const status = (err as { status?: number; response?: { status?: number } }).response?.status;
      if (status === 404 || status === 400) return 'invalid-token';
      throw err;
    }
  }
}

/**
 * Where FCM should deliver: a Firebase Installation ID goes in `fid`, a registration token in
 * `token`. The app uses the FID when `register()` works and falls back to `getToken()` on phones
 * where it fails (seen on a Samsung A06: "FCM Registration failed!"). An FID is always 22
 * characters of [A-Za-z0-9_-] (firebase.google.com/docs/projects/manage-installations); a
 * registration token is far longer and contains a colon.
 */
export function pushTarget(token: string): { fid: string } | { token: string } {
  return /^[A-Za-z0-9_-]{22}$/.test(token) ? { fid: token } : { token };
}

/** Reads FCM_SERVICE_ACCOUNT: the key file's JSON, as is or base64-encoded. */
export function parseServiceAccount(raw: string): ServiceAccount {
  const text = raw.trim().startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  const json = JSON.parse(text) as Partial<ServiceAccount>;
  if (!json.project_id || !json.client_email || !json.private_key) {
    throw new Error('FCM_SERVICE_ACCOUNT is not a Firebase service-account key');
  }
  return {
    project_id: json.project_id,
    client_email: json.client_email,
    private_key: json.private_key,
  };
}
