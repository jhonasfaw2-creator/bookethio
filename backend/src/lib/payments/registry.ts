import type { Config } from '../../config.js';
import type { PaymentGatewayName } from '../../db/schema.js';
import type { PaymentGateway, PaymentGateways } from './gateway.js';
import { ChapaGateway } from './chapa.js';
import { MockGateway } from './mock-gateway.js';

/** The payment companies the config turns on. None: bookings work as before, without deposits. */
export function gatewaysFromConfig(config: Config): PaymentGateways {
  const list: PaymentGateway[] = [];
  const base = config.payments.publicBaseUrl;
  if (config.payments.chapa) list.push(new ChapaGateway(config.payments.chapa));
  if (config.payments.mock && base) list.push(new MockGateway(base));
  return new Map<PaymentGatewayName, PaymentGateway>(list.map((g) => [g.name, g]));
}
