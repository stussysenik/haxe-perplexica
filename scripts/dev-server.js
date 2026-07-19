#!/usr/bin/env node
/**
 * Simple dev server for haxe-perplexica web client.
 * Serves static files from out/web/ with basic logging.
 * Usage: node scripts/dev-server.js [port]
 */

const http = require('http');
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const PORT = process.argv[2] || 3000;
const WEB_DIR = path.join(__dirname, '../out/web');

const server = http.createServer((req, res) => {
  // CORS headers for development
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');

  if (req.method === 'OPTIONS') {
    res.writeHead(200);
    res.end();
    return;
  }

  let filePath = path.join(WEB_DIR, req.url === '/' ? 'index.html' : req.url);

  // Resolve directory requests to index.html
  if (fs.existsSync(filePath) && fs.statSync(filePath).isDirectory()) {
    filePath = path.join(filePath, 'index.html');
  }

  // Security: prevent directory traversal
  if (!filePath.startsWith(WEB_DIR)) {
    res.writeHead(403);
    res.end('Forbidden');
    return;
  }

  // Serve file
  fs.readFile(filePath, (err, data) => {
    if (err) {
      console.log(`404 ${req.method} ${req.url}`);
      res.writeHead(404);
      res.end('Not found');
      return;
    }

    const ext = path.extname(filePath);
    const mimeTypes = {
      '.html': 'text/html; charset=utf-8',
      '.js': 'application/javascript; charset=utf-8',
      '.css': 'text/css; charset=utf-8',
      '.json': 'application/json',
      '.png': 'image/png',
      '.jpg': 'image/jpeg',
      '.svg': 'image/svg+xml',
      '.woff': 'font/woff',
      '.woff2': 'font/woff2',
    };

    const contentType = mimeTypes[ext] || 'application/octet-stream';
    res.writeHead(200, { 'Content-Type': contentType });
    res.end(data);

    console.log(`200 ${req.method} ${req.url} (${(data.length / 1024).toFixed(1)}K)`);
  });
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`
╔══════════════════════════════════════════════════════════╗
║          Haxe-Perplexica Dev Server                      ║
╠══════════════════════════════════════════════════════════╣
║  Web Server Running                                      ║
║  → http://localhost:${PORT}
║                                                          ║
║  To rebuild on changes, run in another terminal:         ║
║  → make web                                              ║
║                                                          ║
║  Or watch for changes:                                   ║
║  → ls client/web/*.hx shared/**/*.hx | entr make web    ║
╚══════════════════════════════════════════════════════════╝
  `);
});

// Graceful shutdown
process.on('SIGINT', () => {
  console.log('\nShutting down dev server...');
  server.close(() => {
    console.log('Server stopped');
    process.exit(0);
  });
});
