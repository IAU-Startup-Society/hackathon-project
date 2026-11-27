import { type ArgumentMetadata, Injectable, StandardSchemaValidationPipe } from '@nestjs/common';
import { ValidationProblemException, type ValidationIssue, toPointer } from './problem/problem.js';

/** Structural subset of a Standard Schema issue (avoids a direct @standard-schema/spec dependency). */
interface SchemaIssue {
  readonly message: string;
  readonly path?: ReadonlyArray<PropertyKey | { readonly key: PropertyKey }> | undefined;
}

/** Request location used as the first JSON-pointer segment (contract `ProblemFieldError.pointer`). */
const LOCATION: Record<string, string> = { body: 'body', query: 'query', param: 'path' };

export function issuesToProblem(
  issues: readonly SchemaIssue[],
  location?: string,
): ValidationProblemException {
  const prefix = location ? `/${location}` : '';
  return new ValidationProblemException(
    issues.map(
      (issue): ValidationIssue => ({ pointer: `${prefix}${toPointer(issue.path)}`, message: issue.message }),
    ),
  );
}

/**
 * Global pipe: NestJS 12 built-in Standard Schema validation (zod 4 schemas from
 * @accesslens/contracts, attached with `@Body({ schema })`, `@Query({ schema })`,
 * `@Param({ schema })`), mapped to `validation_failed` with pointers such as
 * `/body/displayHandle` or `/query/bbox` (07 §6).
 */
@Injectable()
export class ContractValidationPipe extends StandardSchemaValidationPipe {
  override async transform<T = unknown>(value: T, metadata: ArgumentMetadata): Promise<T> {
    const schema = metadata.schema;
    if (!schema || !this.toValidate(metadata)) return value;
    this.stripProtoKeys(value);
    const result = await this.validate<T>(value, schema);
    if (result.issues) throw issuesToProblem(result.issues, LOCATION[metadata.type]);
    return result.value;
  }
}

export function createValidationPipe(): ContractValidationPipe {
  return new ContractValidationPipe();
}
