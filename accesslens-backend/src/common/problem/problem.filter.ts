import { ArgumentsHost, Catch, ExceptionFilter, HttpException, Logger } from '@nestjs/common';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { PROBLEM_CONTENT_TYPE, PROBLEM_TYPE_PREFIX } from '@accesslens/contracts';
import {
  PROBLEM_CODES,
  ProblemBody,
  ProblemCode,
  ProblemException,
  ValidationProblemException,
  codeForStatus,
} from './problem.js';


/**
 * Maps any thrown value to an RFC 9457 problem body (07 §6). Pure, so it can be
 * unit-tested and reused by the Fastify-level error handler.
 */
export function toProblem(exception: unknown, requestId: string, instance?: string): ProblemBody {
  let code: ProblemCode;
  let status: number;
  let detail: string | undefined;
  let extra: Record<string, unknown> = {};
  let errors: ProblemBody['errors'];

  if (exception instanceof ValidationProblemException) {
    code = 'validation_failed';
    status = 400;
    detail = exception.detail;
    errors = exception.issues;
  } else if (exception instanceof ProblemException) {
    code = exception.code;
    status = PROBLEM_CODES[code].status;
    detail = exception.detail;
    extra = exception.extra;
  } else if (exception instanceof HttpException) {
    status = exception.getStatus();
    code = codeForStatus(status);
    if (status < 500) detail = describe(exception.getResponse());
  } else if (isClientHttpError(exception)) {
    // Errors raised by Fastify itself (body parsing, size limits, media type).
    status = exception.statusCode;
    code = codeForStatus(status);
    detail = status === 400 ? 'The request body could not be parsed.' : undefined;
  } else {
    code = 'internal_error';
    status = 500;
  }

  if (code === 'internal_error') {
    status = 500;
    detail = 'Something went wrong on our side. Quote the request id if you report it.';
  }

  const def = PROBLEM_CODES[code];
  const body: ProblemBody = {
    type: `${PROBLEM_TYPE_PREFIX}${code}`,
    title: def.title,
    status,
    code,
    retryable: def.retryable,
    requestId,
    ...(detail ? { detail } : {}),
    ...(instance ? { instance } : {}),
    ...(errors ? { errors } : {}),
    ...extra,
  };
  return body;
}

function describe(response: string | object): string | undefined {
  if (typeof response === 'string') return response;
  const message = (response as { message?: unknown }).message;
  if (typeof message === 'string') return message;
  if (Array.isArray(message)) return message.map(String).join('; ');
  return undefined;
}

function isClientHttpError(e: unknown): e is { statusCode: number } {
  return (
    typeof e === 'object' &&
    e !== null &&
    typeof (e as { statusCode?: unknown }).statusCode === 'number' &&
    (e as { statusCode: number }).statusCode >= 400 &&
    (e as { statusCode: number }).statusCode < 500
  );
}

export function sendProblem(
  reply: FastifyReply,
  request: FastifyRequest,
  exception: unknown,
  logger: Pick<Logger, 'error'>,
): void {
  const instance = request.url.split('?')[0];
  const body = toProblem(exception, String(request.id), instance);
  if (body.status >= 500) {
    logger.error(
      { err: exception, requestId: body.requestId, code: body.code },
      `Request failed with ${body.status}`,
    );
  }
  void reply.status(body.status).header('content-type', PROBLEM_CONTENT_TYPE).send(body);
}

@Catch()
export class ProblemDetailsFilter implements ExceptionFilter {
  private readonly logger = new Logger('ProblemDetails');

  catch(exception: unknown, host: ArgumentsHost): void {
    const http = host.switchToHttp();
    sendProblem(http.getResponse<FastifyReply>(), http.getRequest<FastifyRequest>(), exception, this.logger);
  }
}
