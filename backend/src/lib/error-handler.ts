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

/** Every error leaves the server as `{ error, code, details? }` (spec §4). */
export function registerErrorHandling(app: FastifyInstance): void {
  app.setErrorHandler((err: FastifyError, request, reply) => {
    if (err instanceof AppError) {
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

    if (err.code === 'FST_ERR_CTP_INVALID_JSON_BODY' || err.name === 'SyntaxError') {
      return reply
        .status(400)
        .send(body('Validation failed', 'VALIDATION_ERROR', { body: 'Invalid JSON' }));
    }

    if (err.code === 'FST_ERR_CTP_BODY_TOO_LARGE') {
      return reply.status(413).send(body('Request is too large', 'PAYLOAD_TOO_LARGE'));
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
