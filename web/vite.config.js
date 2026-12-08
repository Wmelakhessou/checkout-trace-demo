import { readFileSync } from 'node:fs';
import { defineConfig } from 'vite';

// HTTPS=1 serves the page over HTTPS with the certificate in .cert/ (see README).
// The Android WebView only receives the app's trace on HTTPS pages.
const https = process.env.HTTPS === '1'
  ? { key: readFileSync('.cert/localhost-key.pem'), cert: readFileSync('.cert/localhost.pem') }
  : undefined;

export default defineConfig({
  server: {
    https,
    // Same-origin GraphQL for the HTTPS page (an HTTPS page can't call the HTTP gateway).
    // Set VITE_GRAPHQL_URL=https://localhost:5443/graphql to use it.
    proxy: { '/graphql': 'http://127.0.0.1:4000' },
  },
});
