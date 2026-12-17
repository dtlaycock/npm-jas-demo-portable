const express = require('express');
const fs = require('fs');
const axios = require('axios');
const { exec } = require('child_process');
const _ = require('lodash');

const app = express();
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// js-path-traversal / js-lfi — tainted req.query.path → fs.readFileSync
app.get('/file', (req, res) => {
  const content = fs.readFileSync(req.query.path, 'utf8');
  res.send(content);
});

// js-code-injection — tainted req.query.code → eval
app.get('/eval', (req, res) => {
  const result = eval(req.query.code);
  res.json({ result });
});

// js-command-injection — tainted req.query.input → exec
app.get('/grep', (req, res) => {
  exec('grep ' + req.query.input + ' /var/log/app.log', (err, stdout) => {
    if (err) {
      res.status(500).send(String(err));
      return;
    }
    res.send(stdout);
  });
});

// js-sql-injection — tainted req.query.id in SQL string
app.get('/user', (req, res) => {
  const sql = "SELECT * FROM users WHERE id = '" + req.query.id + "'";
  res.json({ sql });
});

// js-ssrf — tainted req.query.url → axios.get (also supports contextual analysis)
app.get('/proxy', (req, res) => {
  axios
    .get(req.query.url, { timeout: 5000 })
    .then((response) => res.json(response.data))
    .catch((err) => res.status(502).send(String(err)));
});

// js-template-injection — tainted req.body.template → lodash.template
app.post('/render', (req, res) => {
  const compiled = _.template(req.body.template);
  res.send(compiled(req.body.context || {}));
});

// js-xss — reflect tainted query param without encoding
app.get('/welcome', (req, res) => {
  res.send('<html><body>Hello ' + req.query.name + '</body></html>');
});

module.exports = app;
