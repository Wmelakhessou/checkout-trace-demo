// GraphQL gateway. Apollo Server on Express + OpenTelemetry zero-code instrumentation.
// No Sentry SDK here. Trace context arrives in the W3C `traceparent` header that
// the Sentry mobile / browser SDKs send when propagateTraceparent is enabled.
const express = require('express');
const cors = require('cors');
const { ApolloServer } = require('@apollo/server');
const { expressMiddleware } = require('@as-integrations/express5');
const { GraphQLError } = require('graphql');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const PAYMENTS_URL = process.env.PAYMENTS_URL ?? 'http://localhost:4001';

const campaigns = [
  { id: '1', title: 'Community garden rebuild', goal: 25000, raised: 18250 },
  { id: '2', title: 'School robotics team travel', goal: 8000, raised: 6120 },
  { id: '3', title: 'Animal shelter winter heating', goal: 15000, raised: 4300 },
];

const typeDefs = `#graphql
  type Campaign {
    id: ID!
    title: String!
    goal: Int!
    raised: Int!
  }

  type Donation {
    id: ID!
    campaignId: ID!
    amount: Int!
    status: String!
  }

  type Query {
    campaigns: [Campaign!]!
    campaign(id: ID!): Campaign
  }

  type Mutation {
    donate(campaignId: ID!, amount: Int!): Donation
  }
`;

const resolvers = {
  Query: {
    campaigns: () => campaigns,
    campaign: (_, { id }) => {
      const found = campaigns.find((c) => c.id === id);
      if (!found) {
        throw new GraphQLError(`Campaign ${id} not found`, {
          extensions: { code: 'CAMPAIGN_NOT_FOUND' },
        });
      }
      return found;
    },
  },
  Mutation: {
    donate: async (_, { campaignId, amount }) => {
      const res = await fetch(`${PAYMENTS_URL}/charge`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ campaignId, amount }),
      });
      const body = await res.json();
      if (!res.ok) {
        throw new GraphQLError('Payment was declined', {
          extensions: { code: 'PAYMENT_DECLINED', reason: body.reason },
        });
      }
      return body;
    },
  },
};

// GraphQL returns HTTP 200 even when resolvers fail, so the HTTP server span
// would look healthy. This plugin marks the active span as an error and records
// the GraphQL error codes, so the backend trace shows the failure in Jaeger.
const otelErrorPlugin = {
  async requestDidStart() {
    return {
      async didEncounterErrors({ errors, operationName }) {
        const span = trace.getActiveSpan();
        if (!span) return;
        const codes = errors.map((e) => e.extensions?.code ?? 'INTERNAL_SERVER_ERROR');
        span.setStatus({ code: SpanStatusCode.ERROR, message: errors[0].message });
        span.setAttribute('graphql.operation.name', operationName ?? 'anonymous');
        span.setAttribute('graphql.error.codes', codes);
        for (const err of errors) span.recordException(err);
      },
    };
  },
};

async function main() {
  const server = new ApolloServer({ typeDefs, resolvers, plugins: [otelErrorPlugin] });
  await server.start();

  const app = express();
  app.use(
    '/graphql',
    // Per Sentry's "Dealing with CORS Issues" docs: allow the trace headers the
    // browser SDK attaches (sentry-trace, baggage, and traceparent).
    cors({
      origin: true,
      allowedHeaders: ['content-type', 'sentry-trace', 'baggage', 'traceparent'],
    }),
    express.json(),
    expressMiddleware(server),
  );

  const port = Number(process.env.PORT ?? 4000);
  app.listen(port, () => console.log(`gateway listening on :${port}/graphql`));
}

main();
