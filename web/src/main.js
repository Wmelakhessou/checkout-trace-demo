import { Sentry, enableReplay } from './sentry.js';
import { gql } from './graphql.js';

const $ = (id) => document.getElementById(id);
const params = new URLSearchParams(location.search);
const campaignId = params.get('campaign') ?? '1';

// --- Consent -----------------------------------------------------------------
// The native app passes the user's choice as ?replayConsent=granted|denied.
// Opened in a plain browser (no parameter), the page asks on its own.
const consent = params.get('replayConsent');
if (consent === 'granted') {
  enableReplay();
} else if (consent !== 'denied') {
  $('consent').style.display = 'block';
  $('consent-yes').onclick = () => { enableReplay(); $('consent').style.display = 'none'; };
  $('consent-no').onclick = () => { $('consent').style.display = 'none'; };
}

// --- Native bridge -----------------------------------------------------------
// Tell the native app the checkout finished, so it can close the WebView.
function notifyNative(message) {
  window.webkit?.messageHandlers?.checkout?.postMessage(message); // iOS (WKScriptMessageHandler)
  window.CheckoutAndroid?.postMessage(JSON.stringify(message)); // Android (addJavascriptInterface)
}

// --- UI ------------------------------------------------------------------------
function showTraceId() {
  const span = Sentry.getActiveSpan();
  const traceId = span
    ? Sentry.spanToJSON(span).trace_id
    : Sentry.getCurrentScope().getPropagationContext().traceId;
  $('trace-id').textContent = traceId ?? '(none)';
}

function show(text, ok) {
  $('result').textContent = text;
  $('result').className = ok ? 'ok' : 'bad';
}

async function loadCampaign(id) {
  const data = await gql(
    'Campaign',
    `query Campaign($id: ID!) { campaign(id: $id) { id title goal raised } }`,
    { id },
  );
  const c = data.campaign;
  $('title').textContent = c.title;
  $('progress').style.width = `${Math.min(100, (c.raised / c.goal) * 100)}%`;
  $('raised').textContent = `$${c.raised.toLocaleString()} raised of $${c.goal.toLocaleString()}`;
}

async function donate(amount) {
  // A span for the user action, so the GraphQL call has a named parent.
  return Sentry.startSpan({ name: 'checkout.donate', op: 'ui.action' }, async () => {
    showTraceId();
    try {
      const data = await gql(
        'Donate',
        `mutation Donate($campaignId: ID!, $amount: Int!) {
           donate(campaignId: $campaignId, amount: $amount) { id status amount }
         }`,
        { campaignId, amount },
      );
      show(`Thank you! Donation ${data.donate.id} ${data.donate.status}.`, true);
      notifyNative({ status: 'succeeded', donationId: data.donate.id });
    } catch (e) {
      show(`Donation failed: ${e.message}`, false);
      notifyNative({ status: 'failed', reason: e.message });
    }
  });
}

$('donate').onclick = () => donate(Number($('amount').value));
$('donate-declined').onclick = () => donate(5000);
$('missing').onclick = async () => {
  try { await loadCampaign('999'); } catch (e) { show(`Could not load campaign: ${e.message}`, false); }
  showTraceId();
};
$('js-error').onclick = () => {
  throw new Error('Checkout widget crashed while rendering the receipt');
};

loadCampaign(campaignId)
  .catch((e) => show(`Could not load campaign: ${e.message}`, false))
  .finally(showTraceId);
