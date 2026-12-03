// Payments service. Plain Express + OpenTelemetry zero-code instrumentation.
// No Sentry SDK here: this stands in for the customer's OTel-instrumented backend.
const express = require('express');
const { trace, SpanStatusCode } = require('@opentelemetry/api');

const app = express();
app.use(express.json());

const tracer = trace.getTracer('payments');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

app.post('/charge', async (req, res) => {
  const { campaignId, amount } = req.body ?? {};

  // A child span so the backend trace has some depth beyond the HTTP server span.
  await tracer.startActiveSpan('fraud.check', async (span) => {
    span.setAttribute('payment.amount', amount);
    await sleep(40 + Math.random() * 60);
    span.end();
  });

  if (amount > 1000) {
    // Business failure: the card is declined. The gateway turns this into a
    // GraphQL error that still goes back to the client as HTTP 200.
    const span = trace.getActiveSpan();
    span?.setStatus({ code: SpanStatusCode.ERROR, message: 'card_declined' });
    span?.setAttribute('payment.decline_reason', 'amount_over_limit');
    return res.status(402).json({ error: 'card_declined', reason: 'amount_over_limit' });
  }

  await tracer.startActiveSpan('ledger.write', async (span) => {
    await sleep(20 + Math.random() * 30);
    span.end();
  });

  res.json({
    id: `ch_${Math.random().toString(36).slice(2, 10)}`,
    campaignId,
    amount,
    status: 'succeeded',
  });
});

const port = Number(process.env.PORT ?? 4001);
app.listen(port, () => console.log(`payments listening on :${port}`));
