// Synthetic vulnerable npm app for JFrog Advanced Security demos.
// DO NOT deploy or import into real applications.

const app = require('./app');
const _ = require('lodash');
const { loadConfig } = require('./config');

// CVE-2020-8203 — lodash prototype pollution via zipObjectDeep (SCA / contextual)
function applyConfigZipped(keys, values) {
  return _.zipObjectDeep(keys, values);
}

function main() {
  const config = loadConfig();
  const port = process.env.PORT || 3000;

  app.listen(port, () => {
    process.stdout.write(
      JSON.stringify({
        status: 'listening',
        port,
        registry: config.registry,
        sample: applyConfigZipped(['app.version'], ['1.0.0']),
      }) + '\n'
    );
  });
}

module.exports = { app, applyConfigZipped, main };

if (require.main === module) {
  main();
}
