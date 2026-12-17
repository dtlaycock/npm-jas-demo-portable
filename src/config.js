// Intentionally embedded secrets for JAS Secrets Detection demos.
// Synthetic values only — avoid substrings like demo/test/example (JFrog FP filters).

// Stripe: standalone sk_live_* strings may not match if format/heuristics fail;
// URL-embedded credentials are reliably detected (URL Secrets Detection).
const STRIPE_API_URL =
  'https://pk_live_K8mN2pQ9rX4vL7wH3jF5cT1yU6iO0aB3eR8sD2gZ9xC4:sk_live_K8mN2pQ9rX4vL7wH3jF5cT1yU6iO0aB3eR8sD2gZ9@api.stripe.com/v1/charges';
const AWS_ACCESS_KEY_ID = 'AKIA2K8mN4pQ7rX9vL3wH';
const AWS_SECRET_ACCESS_KEY = 'K8mN2pQ9rX4vL7wH3jF5cT1yU6iO0aB3eR8sD2gZ9xC4vB7nM1qW5';
const SLACK_BOT_TOKEN =
  'xoxb-662345678901-6623456789012-Xk8mN2pQ9rX4vL7wH3jF5cT1yU6iO0aB3eR8sD2gZ9xC4';
const DB_PASSWORD = 'K8mN2pQ9rX4vL7wH3jF5cT1yU6iO0aB3eR8sD2gZ9xC4vB7nM1qW5!';
// GitHub PAT intentionally NOT here — see lib/runtime/ in the Docker image only.

function loadConfig() {
  return {
    registry: process.env.NPM_REGISTRY || 'https://registry.npmjs.org/',
    stripeApiUrl: STRIPE_API_URL,
    awsAccessKeyId: AWS_ACCESS_KEY_ID,
    awsSecretAccessKey: AWS_SECRET_ACCESS_KEY,
    slackToken: SLACK_BOT_TOKEN,
    dbPassword: DB_PASSWORD,
  };
}

module.exports = { loadConfig };
