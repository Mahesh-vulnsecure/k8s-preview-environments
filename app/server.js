'use strict';
// Tiny sample app for the preview kit. No dependencies.
const http = require('http');
const os = require('os');

const port = Number(process.env.PORT || 8080);
const info = () => ({
  app: 'preview-sample',
  message: `Hello from preview environment for PR #${process.env.PREVIEW_PR || 'n/a'}`,
  pr: process.env.PREVIEW_PR || null,
  commit: process.env.PREVIEW_SHA || null,
  host: os.hostname(),
  databaseConfigured: Boolean(process.env.DATABASE_URL),
});

const server = http.createServer((req, res) => {
  if (req.url === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'text/plain' });
    return res.end('ok');
  }
  if (req.url === '/' || req.url === '/info') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(info(), null, 2) + '\n');
  }
  res.writeHead(404, { 'Content-Type': 'text/plain' });
  res.end('not found\n');
});

server.listen(port, () => console.log(`listening on :${port}`));
process.on('SIGTERM', () => server.close(() => process.exit(0)));
