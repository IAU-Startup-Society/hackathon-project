import { HttpException, HttpStatus } from '@nestjs/common';
import { PROBLEM_CODE_INFO, type ProblemCode } from '@accesslens/contracts';

/** Error codes, statuses, titles and retryability come from the contract (07 §6). */
export { PROBLEM_CODE_INFO as PROBLEM_CODES, type ProblemCode } from '@accesslens/contracts';

export interface ValidationIssue {
  /** JSON Pointer (RFC 6901) into the validated input, e.g. "/location/lat". */
  pointer: string;
  message: string;
}

export interface ProblemBody {
  type: string;
  title: string;
  status: number;
  code: ProblemCode;
  retryable: boolean;
  requestId: string;
  detail?: string;
  instance?: string;
  errors?: ValidationIssue[];
  [extra: string]: unknown;
}

/** Throw from services/controllers to produce a specific problem code. */
export class ProblemException extends HttpException {
  constructor(
    readonly code: ProblemCode,
    readonly detail?: string,
    readonly extra: Record<string, unknown> = {},
  ) {
    super(detail ?? PROBLEM_CODE_INFO[code].title, PROBLEM_CODE_INFO[code].status);
  }
}

/** Thrown by the global Standard Schema validation pipe. */
export class ValidationProblemException extends ProblemException {
  constructor(readonly issues: ValidationIssue[]) {
    super('validation_failed', 'One or more fields are invalid.');
  }
}

export function toPointer(path: ReadonlyArray<PropertyKey | { key: PropertyKey }> | undefined): string {
  if (!path || path.length === 0) return '';
  return (
    '/' +
    path
      .map((seg) => String(typeof seg === 'object' && seg !== null ? seg.key : seg))
      .map((s) => s.replace(/~/g, '~0').replace(/\//g, '~1'))
      .join('/')
  );
}

export function codeForStatus(status: number): ProblemCode {
  switch (status) {
    case HttpStatus.BAD_REQUEST:
      return 'validation_failed';
    case HttpStatus.UNAUTHORIZED:
      return 'unauthorized';
    case HttpStatus.FORBIDDEN:
      return 'forbidden';
    case HttpStatus.NOT_FOUND:
      return 'not_found';
    case HttpStatus.CONFLICT:
      return 'conflict';
    case HttpStatus.PAYLOAD_TOO_LARGE:
      return 'payload_too_large';
    case HttpStatus.UNSUPPORTED_MEDIA_TYPE:
      return 'unsupported_media_type';
    case HttpStatus.TOO_MANY_REQUESTS:
      return 'rate_limited';
    default:
      return 'internal_error';
  }
}
