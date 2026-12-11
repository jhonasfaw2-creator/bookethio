import type { FastifyError, FastifyInstance } from 'fastify';
import {
  hasZodFastifySchemaValidationErrors,
  isResponseSerializationError,
} from 'fastify-type-provider-zod';
import { AppError } from './errors.js';

interface ErrorBody {
  error: string;
  code: string;
  details?: Record<string, unknown>;
}

function body(error: string, code: string, details?: Record<string, unknown>): ErrorBody {
  return details ? { error, code, details } : { error, code };
}

/** '/address/city' → 'address.city'; the whole body → 'body'. */
function fieldPath(instancePath: string): string {
  return instancePath.replace(/^\//, '').replaceAll('/', '.') || 'body';
}

const invalidJson = () =>
  new AppError(400, 'VALIDATION_ERROR', 'Validation failed', { body: 'Invalid JSON' });

/**
 * JSON bodies, with two app-specific rules:
 * - An empty body is "no body". The Flutter ApiClient sends Content-Type: application/json on
 *   every request, including DELETE with nothing in it.
 * - Malformed JSON is a VALIDATION_ERROR. Fastify's own parser still does the parsing, so
 *   prototype-poisoning protection is kept.
 */
function registerJsonParser(app: FastifyInstance): void {
  const defaultParser = app.getDefaultJsonParser('error', 'error');
  app.removeContentTypeParser('application/json');
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (request, raw, done) => {
    const text = typeof raw === 'string' ? raw : raw.toString('utf8');
    if (text.trim() === '') {
      done(null, undefined);
      return;
    }
    void defaultParser(request, text, (err, parsed) => {
      if (err) done(invalidJson(), undefined);
      else done(null, parsed);
    });
  });
}

/** Every error leaves the server as `{ error, code, details? }` (spec §4). */
export function registerErrorHandling(app: FastifyInstance): void {
  registerJsonParser(app);

  app.setErrorHandler((err: FastifyError, request, reply) => {
    if (err instanceof AppError) {
      // A failure on our side (an SMS or payment company down): keep why, for whoever looks.
      if (err.statusCode >= 500 && err.cause !== undefined) {
        request.log.error({ err: err.cause, code: err.code }, 'upstream failure');
      }
      return reply.status(err.statusCode).send(body(err.message, err.code, err.details));
    }

    if (hasZodFastifySchemaValidationErrors(err)) {
      const details: Record<string, string> = {};
      for (const v of err.validation) {
        const key = fieldPath(v.instancePath);
        details[key] ??= v.message ?? 'Invalid value';
      }
      return reply.status(400).send(body('Validation failed', 'VALIDATION_ERROR', details));
    }

    if (err.code === 'FST_ERR_CTP_BODY_TOO_LARGE') {
      return reply.status(413).send(body('Request is too large', 'PAYLOAD_TOO_LARGE'));
    }

    // Other client mistakes Fastify detects (wrong content type, bad headers…) stay 4xx.
    if (typeof err.statusCode === 'number' && err.statusCode >= 400 && err.statusCode < 500) {
      const code = err.statusCode === 415 ? 'UNSUPPORTED_MEDIA_TYPE' : 'BAD_REQUEST';
      return reply.status(err.statusCode).send(body(err.message, code));
    }

    if (isResponseSerializationError(err)) {
      request.log.error({ err }, 'response did not match its schema');
    } else {
      request.log.error({ err }, 'unhandled error');
    }
    return reply.status(500).send(body('Something went wrong', 'INTERNAL_ERROR'));
  });

  app.setNotFoundHandler((_request, reply) => {
    return reply.status(404).send(body('Not found', 'NOT_FOUND'));
  });
}
