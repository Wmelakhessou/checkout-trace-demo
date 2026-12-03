// Minimal GraphQL client over fetch. Sentry's fetch instrumentation adds the
// trace headers. GraphQL errors come back as HTTP 200 with an `errors` array,
// which no SDK reports on its own, so we capture them here.
import { Sentry } from './sentry.js';

const GRAPHQL_URL = import.meta.env.VITE_GRAPHQL_URL ?? 'http://localhost:4000/graphql';

export class GraphQLResponseError extends Error {
  constructor(operationName, errors) {
    super(`${operationName}: ${errors[0]?.message ?? 'GraphQL error'}`);
    this.name = 'GraphQLResponseError';
    this.operationName = operationName;
    this.errors = errors;
  }
}

export async function gql(operationName, query, variables = {}) {
  const res = await fetch(GRAPHQL_URL, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ operationName, query, variables }),
  });
  const body = await res.json();

  if (body.errors?.length) {
    const err = new GraphQLResponseError(operationName, body.errors);
    const code = body.errors[0].extensions?.code ?? 'UNKNOWN';
    Sentry.captureException(err, {
      // Group by operation + error code, not by the message text.
      fingerprint: ['graphql', operationName, code],
      tags: {
        'graphql.operation': operationName,
        'graphql.error_code': code,
        'http.status_code': String(res.status),
      },
      contexts: {
        graphql: {
          operationName,
          variables,
          errors: body.errors.map(({ message, path, extensions }) => ({
            message,
            path,
            code: extensions?.code,
          })),
        },
      },
    });
    throw err;
  }
  return body.data;
}
