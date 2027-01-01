#!/usr/bin/env python3
"""Exercise the production Haxe/Genes development loop on exact Node."""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import queue
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from pathlib import Path
from typing import Callable


ROOT = Path(__file__).resolve().parents[2]
PROJECT_FIXTURE = ROOT / "fixtures" / "project-cli" / "project"
NODE_IMAGE = (
    "docker.io/library/node@sha256:"
    "b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"
)
PLAYWRIGHT_IMAGE = (
    "mcr.microsoft.com/playwright@sha256:"
    "6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
)
BROWSER_READY_TIMEOUT_SECONDS = 120
BROWSER_STOP_TIMEOUT_SECONDS = 10
OWNED_PATHS = (
    Path("build/nextjs/_GeneratedFiles.json"),
    Path("build/nextjs/.wphx/effective-inputs.json"),
    Path("dist/wordpress-hx-build.json"),
    Path("dist/wordpress-hx.zip"),
)


def load_contract():
    """scripts/project-cli/test-contract.py, for its closed schema validator and event checks."""
    spec = importlib.util.spec_from_file_location("project_cli_contract", ROOT / "scripts/project-cli/test-contract.py")
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


CONTRACT = load_contract()
EVENT_VALIDATOR = CONTRACT.ClosedSchemaValidator(json.loads((ROOT / "schemas" / "cli-event.schema.json").read_text()))


def canonical(value: object, *, newline: bool = False) -> bytes:
    result = json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
        allow_nan=False,
    ).encode()
    return result + (b"\n" if newline else b"")


def owned_bytes(project: Path) -> dict[str, bytes]:
    return {path.as_posix(): (project / path).read_bytes() for path in OWNED_PATHS}


def edit_project(session: DevSession, source: str) -> None:
    """Make edits where the watcher runs. Docker Desktop may delay host changes.

    Stage whole files beside the watched project so a rebuild cannot read a
    truncated input. Keep the original bytes there until the matching repair.
    """
    session.run_node(
        """
const fs = require('fs');
const site = 'src/acme/site/Site.hx';
const added = 'src/acme/site/components/Added.hxx';
const renamed = 'src/acme/site/components/Renamed.hxx';
const lock = '.wphx/project.lock.json';
const hxml = '.wphx/bootstrap/project.hxml';
const original = file => '../' + require('path').basename(file) + '.original';

function save(file, bytes) {
  fs.writeFileSync('../save.partial', bytes, {flag: 'wx'});
  fs.renameSync('../save.partial', file);
}
function amend(file, prefix, suffix) {
  const bytes = fs.readFileSync(file);
  fs.writeFileSync(original(file), bytes, {flag: 'wx'});
  save(file, Buffer.concat([Buffer.from(prefix), bytes, Buffer.from(suffix)]));
}
function restore(file) {
  fs.renameSync(original(file), file);
}
"""
        + source
    )


def make_tools(evidence: Path) -> Path:
    tools = evidence / "tools"
    tools.mkdir()
    haxe = tools / "haxe"
    haxe.write_text(
        """#!/usr/bin/env node
'use strict';
const crypto = require('crypto');
const fs = require('fs');
const net = require('net');
const path = require('path');
const args = process.argv.slice(2);
const trace = process.env.WPHX_FAKE_TRACE;
function record(event, detail = {}) {
  if (trace) fs.appendFileSync(trace, JSON.stringify({event, pid: process.pid, ...detail}) + '\\n');
}
function canonical(value) {
  if (value === null || typeof value !== 'object') return JSON.stringify(value);
  if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
  return '{' + Object.keys(value).sort().map(key => JSON.stringify(key) + ':' + canonical(value[key])).join(',') + '}';
}
function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}
// For the services that must become ready. The process tree starts four Node processes one after another, which took
// more than 3 s on a loaded machine. The wait ends when the service answers, so a longer limit does not slow a test that
// passes. It is below the 20 s of wait_for, so that a service that never answers is reported by wphx dev itself.
const READY_LIMIT_MS = 15000;
function serviceNode(sourceDigest, serviceId, dependsOn, readiness) {
  const tracePath = '.wphx/runtime/service-trace.jsonl';
  return {
    dependsOn: dependsOn.map(id => 'service/' + id),
    id: 'service/' + serviceId,
    kind: 'development.service',
    payload: {
      command: {
        arguments: ['src/dev-service.mjs', serviceId, '{port}', tracePath],
        component: 'runtime.node',
        executable: 'node'
      },
      dependsOn,
      environment: [],
      port: {preferred: 44100, strict: false},
      readiness,
      reload: 'none',
      restart: {backoffMs: 50, maxAttempts: 1},
      serviceId,
      serviceKind: 'external',
      url: {path: '/', scheme: 'http'},
      workingDirectory: '.'
    },
    profileCapabilities: [],
    projections: [{artifactKind: 'development.service', emitterId: 'wordpresshx.dev', projectionId: 'dev/service/' + serviceId}],
    relatedSources: [],
    schemaId: 'wordpress-hx.semantic-node.development.service.v1',
    source: {
      end: {column: 1, line: 1, offset: 1},
      path: 'src/acme/site/Site.hx',
      sourceSha256: sourceDigest,
      start: {column: 0, line: 1, offset: 0},
      symbol: 'acme.site.Site.' + serviceId
    }
  };
}
function wordpressNode(sourceDigest) {
  const node = serviceNode(
    sourceDigest,
    'wordpress',
    [],
    {intervalMs: 50, kind: 'http', path: '/wp-json/', text: '', timeoutMs: READY_LIMIT_MS}
  );
  node.payload.command = null;
  node.payload.environment = ['WP_DB_PASSWORD'];
  node.payload.port = {preferred: 44200, strict: false};
  node.payload.reload = 'full-page';
  node.payload.serviceKind = 'wordpress';
  node.source.symbol = 'acme.site.Site.wordpress';
  return node;
}
function writeServicePlan(mode, source) {
  if (!mode) return;
  const lockBytes = fs.readFileSync('.wphx/project.lock.json');
  const lock = JSON.parse(lockBytes);
  const sourceDigest = sha256(Buffer.from(source));
  const nodes = mode === 'none'
    ? []
    : mode === 'timeout'
    ? [serviceNode(sourceDigest, 'timeout', [], {intervalMs: 50, kind: 'tcp', path: '/', text: '', timeoutMs: 300})]
    : mode === 'process-tree'
      ? [serviceNode(sourceDigest, 'process-tree', [], {intervalMs: 50, kind: 'http', path: '/health', text: '', timeoutMs: READY_LIMIT_MS})]
    : mode === 'process-tree-rapid'
      ? [serviceNode(sourceDigest, 'process-tree-rapid', [], {intervalMs: 50, kind: 'http', path: '/health', text: '', timeoutMs: READY_LIMIT_MS})]
    : mode === 'slow-stop'
      ? [serviceNode(sourceDigest, 'slow-stop', [], {intervalMs: 50, kind: 'http', path: '/health', text: '', timeoutMs: READY_LIMIT_MS})]
    : mode === 'wordpress'
      ? [wordpressNode(sourceDigest)]
      : [
        serviceNode(sourceDigest, 'api', [], {intervalMs: 50, kind: 'http', path: '/health', text: '', timeoutMs: READY_LIMIT_MS}),
        serviceNode(sourceDigest, 'frontend', ['api'], {intervalMs: 50, kind: 'log', path: '/', text: 'FRONTEND_READY', timeoutMs: READY_LIMIT_MS})
      ];
  if (mode === 'process-tree' || mode === 'process-tree-rapid') {
    nodes[0].payload.environment = ['WPHX_TREE_SECRET'];
  }
  const plan = {
    canonicalization: 'wordpress-hx.canonical-json.v1',
    generator: {
      collectorId: 'wordpress-hx.build.semantic-plan',
      collectorSourceSha256: '1'.repeat(64),
      collectorVersion: '1.0.0',
      sdkVersion: '0.0.0',
      toolchainSha256: sha256(lockBytes)
    },
    nodeSchemas: [{
      authority: 'core',
      consumerEmitters: ['wordpresshx.dev'],
      kind: 'development.service',
      schemaId: 'wordpress-hx.semantic-node.development.service.v1',
      schemaSha256: '0e344463d1316909a97a08a2381f9ee6c7cd5a57fd158952b0ac8cab9b911d57',
      version: 1
    }],
    nodes,
    planDigestAlgorithm: 'sha256-canonical-json-without-planDigest-v1',
    profile: {
      catalogRevision: lock.profile.catalogRevision,
      catalogSha256: lock.profile.catalogSha256,
      profileId: lock.profile.id
    },
    project: {projectId: lock.project.id, projectVersion: '0.1.0', sourceTreeSha256: sourceDigest},
    schema: 'wordpress-hx.semantic-plan.v1'
  };
  plan.planDigest = sha256(Buffer.from(canonical(plan)));
  fs.writeFileSync('.wphx/runtime/semantic-plan.next.json', canonical(plan) + '\\n');
}
function compile(hxml) {
  if (hxml !== '.wphx/bootstrap/project.hxml') process.exit(64);
  const sourcePath = path.join(process.cwd(), 'src/acme/site/Site.hx');
  const initial = fs.readFileSync(sourcePath, 'utf8');
  // Apply the staged second save only once this compile has read the first.
  // A separate docker exec could miss the entire slow compile on a busy host.
  if (initial.includes('SLOW_HAXE first snapshot')) {
    fs.renameSync('../next-site', sourcePath);
  }
  const delay = initial.includes('SLOW_HAXE') ? 500 : 10;
  setTimeout(() => {
    // Let the background check see a save before it exits, without racing a host edit against the watcher.
    const server = args.includes('--connect');
    const staged = !server && fs.existsSync('../typing-save.hx');
    if (staged) fs.renameSync('../typing-save.hx', sourcePath);
    const source = fs.readFileSync(sourcePath, 'utf8');
    // The child can succeed on a repair that is already gone when it exits.
    if (staged && fs.existsSync('../typing-undo.hx')) fs.renameSync('../typing-undo.hx', sourcePath);
    if (source.includes('BROKEN_HAXE') || (server && source.includes('SERVER_ONLY_ERROR'))) {
      process.stderr.write('src/acme/site/Site.hx:1: characters 1-6 : synthetic typing failure\\n');
      process.exit(1);
    }
    const hxmlSource = fs.readFileSync(hxml, 'utf8').split(/\\r?\\n/);
    if (!hxmlSource.includes('--no-output')) process.exit(65);
    record('compile', {hxml});
    const modePath = '.wphx/runtime/service-mode.txt';
    const serviceMode = fs.existsSync(modePath)
      ? fs.readFileSync(modePath, 'utf8').trim()
      : process.env.WPHX_FAKE_SERVICE_PLAN;
    writeServicePlan(serviceMode, source);
    // The first direct check consumed typing-save.hx. Let the next direct
    // compile succeed on that same input just as a different edit lands.
    if (!server && !staged && fs.existsSync('../typing-build.hx')) {
      fs.renameSync('../typing-build.hx', sourcePath);
    }
    process.exit(0);
  }, delay);
}
if (args.length === 1 && args[0] === '--version') {
  process.stdout.write('4.3.7\\n');
} else if (args.length === 2 && args[0] === '--wait') {
  const port = Number(args[1]);
  const server = net.createServer(socket => socket.end());
  let stopped = false;
  const stop = signal => {
    if (stopped) return;
    stopped = true;
    server.close(() => {
      record('stopped', {port, signal});
      process.exit(0);
    });
    setTimeout(() => process.exit(0), 1000).unref();
  };
  // A server that ignores SIGTERM, so that wphx dev is still stopping it when a second Ctrl-C arrives.
  const ignoreTerm = fs.existsSync('.wphx/runtime/server-ignores-term');
  process.on('SIGTERM', () => ignoreTerm ? record('ignored-term', {port}) : stop('SIGTERM'));
  process.on('SIGINT', () => stop('SIGINT'));
  server.listen(port, '127.0.0.1', () => record('started', {port}));
  server.on('error', () => process.exit(69));
} else if (args.includes('--connect')) {
  const connectIndex = args.indexOf('--connect');
  const port = Number(args[connectIndex + 1]);
  const command = args[connectIndex + 2];
  const socket = net.createConnection({host: '127.0.0.1', port});
  const timeout = setTimeout(() => process.exit(69), 1000);
  socket.once('error', () => process.exit(69));
  socket.once('connect', () => {
    clearTimeout(timeout);
    socket.destroy();
    if (command === '-version') {
      process.stdout.write('4.3.7\\n');
      process.exit(0);
    }
    compile(command);
  });
} else if (args.includes('.wphx/bootstrap/project.hxml')) {
  compile('.wphx/bootstrap/project.hxml');
} else {
  process.exit(64);
}
"""
    )
    haxe.chmod(0o755)
    if sys.platform == "win32":
        fake_haxe = os.environ.get("WPHX_WINDOWS_FAKE_HAXE_EXE")
        if fake_haxe is None:
            raise AssertionError(
                "WPHX_WINDOWS_FAKE_HAXE_EXE is required for the Windows Job Object gate"
            )
        shutil.copy2(fake_haxe, tools / "haxe.exe")
        os.environ["WPHX_WINDOWS_FAKE_HAXE_SCRIPT"] = str(haxe.resolve())
    lix = tools / "lix"
    lix.write_text(
        "#!/bin/sh\nset -eu\n[ \"${1:-}\" = --version ]\nprintf '%s\\n' 15.12.2\n"
    )
    lix.chmod(0o755)
    docker = tools / "docker"
    docker.write_text(
        """#!/usr/bin/env node
'use strict';
const fs = require('fs');
const http = require('http');
const path = require('path');
const args = process.argv.slice(2);
let trace;
function record(event, detail = {}) {
  if (trace) fs.appendFileSync(trace, JSON.stringify({event, pid: process.pid, ...detail}) + '\\n');
}
if (args[0] !== 'compose') process.exit(64);
if (args[1] === 'version') {
  process.stdout.write('Docker Compose version v2.38.2\\n');
  process.exit(0);
}
const fileIndex = args.indexOf('--file');
if (fileIndex < 0 || fileIndex + 1 >= args.length) process.exit(64);
const composePath = args[fileIndex + 1];
trace = path.join(path.dirname(composePath), 'docker-events.jsonl');
const command = args.includes('up') ? 'up' : args.includes('down') ? 'down' : '';
if (command === 'down') {
  record('down', {composePath, volumes: args.includes('--volumes')});
  process.exit(0);
}
if (command !== 'up') process.exit(64);
const config = JSON.parse(fs.readFileSync(composePath, 'utf8'));
const database = config.services.database;
const wordpress = config.services.wordpress;
if (database.image !== 'docker.io/library/mariadb@sha256:49117dcc565cf51aa57ac5fca59ab31213402ff0eae6ffc13c46a37b938f7e4b') process.exit(65);
if (wordpress.image !== 'docker.io/library/wordpress@sha256:9a37e25aa7cb8b01a7a6c9ff0af7b9c0aca1ff78b489dd3756f90142a58d3161') process.exit(66);
if (wordpress.environment.WORDPRESS_DB_PASSWORD !== '${WPHX_INTERNAL_WORDPRESS_DB_PASSWORD:?required}') process.exit(67);
if (wordpress.environment.WPHX_DEV_RELOAD_CLIENT !== '${WPHX_INTERNAL_WORDPRESS_RELOAD_CLIENT:?required}') process.exit(67);
if (wordpress.environment.WPHX_DEV_RELOAD_EVENTS !== '${WPHX_INTERNAL_WORDPRESS_RELOAD_EVENTS:?required}') process.exit(67);
const mapping = wordpress.ports[0];
const match = /^127\\.0\\.0\\.1:([0-9]+):80$/.exec(mapping);
if (!match) process.exit(68);
const port = Number(match[1]);
const origin = `http://127.0.0.1:${port}`;
const reloadClient = process.env.WPHX_INTERNAL_WORDPRESS_RELOAD_CLIENT;
const reloadEvents = process.env.WPHX_INTERNAL_WORDPRESS_RELOAD_EVENTS;
if (typeof reloadClient !== 'string' || typeof reloadEvents !== 'string') process.exit(69);
const clientUrl = new URL(reloadClient);
const eventsUrl = new URL(reloadEvents);
const clientMatch = /^\\/wordpresshx\\/reload\\/([0-9a-f]{64})\\/client\\.js$/.exec(clientUrl.pathname);
const eventsMatch = /^\\/wordpresshx\\/reload\\/([0-9a-f]{64})\\/events$/.exec(eventsUrl.pathname);
if (clientUrl.protocol !== 'http:' || clientUrl.hostname !== '127.0.0.1') process.exit(69);
if (clientUrl.origin !== eventsUrl.origin || !clientMatch || !eventsMatch || clientMatch[1] !== eventsMatch[1]) process.exit(69);
if (!Array.isArray(wordpress.volumes) || wordpress.volumes.length !== 1) process.exit(69);
const reloadVolume = wordpress.volumes[0];
if (reloadVolume.type !== 'bind' || reloadVolume.read_only !== true) process.exit(69);
if (reloadVolume.target !== '/var/www/html/wp-content/mu-plugins') process.exit(69);
if (!reloadVolume.source.endsWith('.mu-plugins')) process.exit(69);
const reloadPlugin = fs.readFileSync(path.join(reloadVolume.source, 'wordpresshx-dev-reload.php'), 'utf8');
if (!reloadPlugin.includes('(static function (): void {') || !reloadPlugin.trimEnd().endsWith('})();')) process.exit(69);
if (!reloadPlugin.includes("add_action('send_headers'")) process.exit(69);
if (!reloadPlugin.includes("add_action('wp_footer'") || !reloadPlugin.includes('WPHX_DEV_RELOAD_EVENTS')) process.exit(69);
if (reloadPlugin.includes(clientMatch[1])) process.exit(69);
const pageTrace = path.join(path.dirname(composePath), 'browser-page-loads.jsonl');
record('up', {
  composePath,
  declaredPresent: process.env.WP_DB_PASSWORD !== undefined,
  internalPresent: typeof process.env.WPHX_INTERNAL_WORDPRESS_DB_PASSWORD === 'string',
  port,
  reloadClientPresent: true,
  secretPresent: process.env.WPHX_UNDECLARED_SECRET !== undefined
});
function requestStatus(target, headers = {}) {
  return new Promise((resolve, reject) => {
    const request = http.get(target, {headers}, response => {
      resolve(response.statusCode);
      response.destroy();
    });
    request.once('error', reject);
  });
}
async function probeReloadSecurity() {
  const invalid = new URL(reloadClient);
  invalid.pathname = '/wordpresshx/reload/invalid/client.js';
  const results = {
    allowedClient: await requestStatus(reloadClient, {referer: `${origin}/`}),
    allowedEvents: await requestStatus(reloadEvents, {origin}),
    badReferer: await requestStatus(reloadClient, {referer: 'http://127.0.0.1:1/'}),
    invalidCapability: await requestStatus(invalid),
    wrongOrigin: await requestStatus(reloadEvents, {origin: 'http://127.0.0.1:1'})
  };
  record('reload-security', results);
  if (JSON.stringify(results) !== JSON.stringify({allowedClient: 200, allowedEvents: 200, badReferer: 403, invalidCapability: 404, wrongOrigin: 403})) process.exit(69);
}
const server = http.createServer((request, response) => {
  if (request.url === '/wp-json/') {
    response.statusCode = 200;
    response.end();
    return;
  }
  if (request.url === '/') {
    fs.appendFileSync(pageTrace, JSON.stringify({event: 'page-load'}) + '\\n');
    response.writeHead(200, {'cache-control': 'no-store', 'content-type': 'text/html; charset=utf-8'});
    response.end(`<!doctype html><html><head><meta charset="utf-8"><title>WordPressHx reload fixture</title><script>const key='wordpresshx-page-loads';const loads=Number(sessionStorage.getItem(key)||'0')+1;sessionStorage.setItem(key,String(loads));document.documentElement.dataset.wordpresshxPageLoads=String(loads);</script></head><body><main>WordPressHx reload fixture</main><script src="${reloadClient}" data-wordpresshx-reload-events="${reloadEvents}" async></script></body></html>`);
    return;
  }
  response.statusCode = 404;
  response.end();
});
let stopped = false;
function stop(signal) {
  if (stopped) return;
  stopped = true;
  server.close(() => {
    record('stopped', {signal});
    process.exit(0);
  });
  setTimeout(() => process.exit(0), 1000).unref();
}
process.on('SIGTERM', () => stop('SIGTERM'));
process.on('SIGINT', () => stop('SIGINT'));
server.listen(port, '127.0.0.1', () => {
  probeReloadSecurity().catch(() => process.exit(69));
});
"""
    )
    docker.chmod(0o755)
    return tools


def install_service_fixture(project: Path) -> None:
    (project / "src/dev-service.mjs").write_text(
        """import {spawn} from 'node:child_process';
import {errorMonitor} from 'node:events';
import fs from 'node:fs';
import http from 'node:http';

const [serviceId, portText, tracePath] = process.argv.slice(2);
const port = Number(portText);
function record(event) {
  fs.appendFileSync(tracePath, JSON.stringify({
    event,
    pid: process.pid,
    ppid: process.ppid,
    port,
    secretPresent: process.env.WPHX_UNDECLARED_SECRET !== undefined,
    treeSecretPresent: process.env.WPHX_TREE_SECRET === 'tree-secret-value',
    serviceId
  }) + '\\n');
}
let server;
let timer;
function stop(signal) {
  if (timer) clearInterval(timer);
  if (server) {
    server.close(() => {
      record('stopped');
      process.exit(0);
    });
    setTimeout(() => process.exit(0), 1000).unref();
  } else if (serviceId === 'process-tree') {
    // wphx kills what is left of the tree when this process ends. So let the grandchild record the signal first.
    const end = Date.now() + 2000;
    const wait = setInterval(() => {
      if (Date.now() < end && !fs.readFileSync(tracePath, 'utf8').includes('"ignored-term"')) return;
      clearInterval(wait);
      record('stopped');
      process.exit(0);
    }, 10);
  } else {
    record('stopped');
    process.exit(0);
  }
}
// slow-stop ignores the graceful stop, so wphx dev waits for its bounded forced stop.
process.on('SIGTERM', () => serviceId === 'slow-stop' ? record('ignored-term') : stop('SIGTERM'));
process.on('SIGINT', () => stop('SIGINT'));
process.on('SIGBREAK', () => stop('SIGBREAK'));
if (serviceId === 'process-tree' || serviceId === 'process-tree-rapid') {
  const rapidMarker = '.wphx/runtime/rapid-leader-exit.once';
  const rapidExit = serviceId === 'process-tree-rapid' && !fs.existsSync(rapidMarker);
  if (rapidExit) {
    fs.writeFileSync(rapidMarker, 'armed\\n');
    const rapidTrigger = '.wphx/runtime/rapid-leader-trigger';
    const rapidTimer = setInterval(() => {
      if (!fs.existsSync(rapidTrigger)) return;
      clearInterval(rapidTimer);
      record('leader-exit');
      process.exit(0);
    }, 10);
  }
  spawn(process.execPath, ['src/dev-service-child.mjs', serviceId, portText, tracePath, String(process.pid), rapidExit ? 'rapid' : 'stable'], {
    env: process.env,
    stdio: 'inherit'
  });
  record('started');
  timer = setInterval(() => {}, 1000);
} else if (serviceId === 'timeout') {
  record('started');
  timer = setInterval(() => {}, 1000);
} else {
  server = http.createServer((request, response) => {
    response.statusCode = request.url === '/health' ? 204 : 200;
    response.end();
  });
  // Observe the native failure without consuming the error or changing the exit.
  server.once(errorMonitor, error => {
    if (error.syscall === 'listen') {
      record(error.code === 'EADDRINUSE' ? 'EADDRINUSE' : 'listen-error');
    }
  });
  server.listen(port, '127.0.0.1', () => {
    record('started');
    if (serviceId === 'frontend') process.stdout.write('FRONTEND_READY\\n');
  });
}
"""
    )
    (project / "src/dev-service-child.mjs").write_text(
        """import {spawn} from 'node:child_process';
import fs from 'node:fs';

const [serviceId, portText, tracePath, rootPid, behavior] = process.argv.slice(2);
function record(event) {
  fs.appendFileSync(tracePath, JSON.stringify({
    event,
    pid: process.pid,
    ppid: process.ppid,
    port: Number(portText),
    role: 'child',
    secretPresent: process.env.WPHX_UNDECLARED_SECRET !== undefined,
    serviceId,
    treeSecretPresent: process.env.WPHX_TREE_SECRET === 'tree-secret-value'
  }) + '\\n');
}
spawn(process.execPath, ['src/dev-service-grandchild.mjs', serviceId, portText, tracePath, rootPid, behavior], {
  env: process.env,
  stdio: 'inherit'
});
record('started');
process.on('SIGTERM', () => {
  record('stopped');
  process.exit(0);
});
process.on('SIGBREAK', () => {
  record('stopped');
  process.exit(0);
});
setInterval(() => {}, 1000);
"""
    )
    (project / "src/dev-service-grandchild.mjs").write_text(
        """import fs from 'node:fs';
import http from 'node:http';

const [serviceId, portText, tracePath, rootPid, behavior] = process.argv.slice(2);
const port = Number(portText);
function record(event) {
  fs.appendFileSync(tracePath, JSON.stringify({
    event,
    pid: process.pid,
    ppid: process.ppid,
    port,
    role: 'grandchild',
    secretPresent: process.env.WPHX_UNDECLARED_SECRET !== undefined,
    serviceId,
    treeSecretPresent: process.env.WPHX_TREE_SECRET === 'tree-secret-value'
  }) + '\\n');
}
const server = http.createServer((request, response) => {
  response.statusCode = request.url === '/health' ? 204 : 404;
  response.end();
});
process.on('SIGTERM', () => record('ignored-term'));
process.on('SIGBREAK', () => record('ignored-term'));
server.listen(port, '127.0.0.1', () => {
  record('started');
  if (behavior === 'rapid') {
    setTimeout(() => fs.writeFileSync('.wphx/runtime/rapid-leader-trigger', rootPid + '\\n'), 200);
  }
});
"""
    )
    (project / "src/dev-service-unrelated.mjs").write_text(
        """import fs from 'node:fs';

const [pidPath] = process.argv.slice(2);
// Complete or absent: the test reads the file as soon as it exists.
fs.writeFileSync(pidPath + '.partial', process.pid + '\\n');
fs.renameSync(pidPath + '.partial', pidPath);
process.on('SIGTERM', () => process.exit(0));
setInterval(() => {}, 1000);
"""
    )


class DevSession:
    def __init__(
        self,
        runtime: Path,
        evidence: Path,
        project: Path,
        tools: Path,
        *,
        service_mode: str | None = None,
    ) -> None:
        self.name = "wordpresshx-sdk044-" + uuid.uuid4().hex[:12]
        self.events: list[dict[str, object]] = []
        self.stdout_lines: list[str] = []
        self.stderr_lines: list[str] = []
        self.updates: queue.Queue[None] = queue.Queue()
        cli_arguments = ["node", "/runtime/index.js", "dev"]
        if service_mode is None:
            cli_arguments.append("--services=none")
        cli_arguments.extend(["--project", "/evidence/project", "--json"])
        command = [
            "docker",
            "run",
            "--rm",
            "--init",
            "--name",
            self.name,
            "--network",
            "none",
            "--user",
            f"{os.getuid()}:{os.getgid()}",
            "--mount",
            f"type=bind,src={runtime.resolve()},dst=/runtime,readonly",
            "--mount",
            f"type=bind,src={evidence.resolve()},dst=/evidence",
            "--env",
            "PATH=/evidence/tools:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
            "--env",
            "WPHX_FAKE_TRACE=/evidence/compiler-events.jsonl",
            "--env",
            "WPHX_UNDECLARED_SECRET=must-not-reach-services",
        ]
        if service_mode is not None:
            command.extend(["--env", f"WPHX_FAKE_SERVICE_PLAN={service_mode}"])
        if service_mode == "wordpress":
            command.extend(["--env", "WP_DB_PASSWORD=declared-test-only"])
        if service_mode in {"process-tree", "process-tree-rapid"}:
            command.extend(["--env", "WPHX_TREE_SECRET=tree-secret-value"])
        command.extend(
            [
                "-w",
                "/evidence/project",
                NODE_IMAGE,
                *cli_arguments,
            ]
        )
        self.process = subprocess.Popen(
            command,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            bufsize=1,
        )
        assert self.process.stdout is not None
        assert self.process.stderr is not None
        self.stdout_complete = threading.Event()
        self.stdout_thread = threading.Thread(
            target=self._read_stdout, args=(self.process.stdout,), daemon=True
        )
        self.stderr_thread = threading.Thread(
            target=self._read_stderr, args=(self.process.stderr,), daemon=True
        )
        self.stdout_thread.start()
        self.stderr_thread.start()

    def _read_stdout(self, stream) -> None:
        for line in stream:
            self.stdout_lines.append(line)
            value = json.loads(line)
            assert line.encode() == canonical(value, newline=True)
            if value.get("schema") == "wordpress-hx.cli-event.v1":
                self.events.append(value)
            self.updates.put(None)
        self.stdout_complete.set()

    def _read_stderr(self, stream) -> None:
        for line in stream:
            self.stderr_lines.append(line)
            self.updates.put(None)

    def wait_for(
        self,
        event: str,
        *,
        after: int = 0,
        predicate: Callable[[dict[str, object]], bool] | None = None,
        timeout: float = 20.0,
        failure_detail: Callable[[], str] | None = None,
    ) -> tuple[int, dict[str, object]]:
        deadline = time.monotonic() + timeout
        while True:
            for index in range(after, len(self.events)):
                candidate = self.events[index]
                if candidate["event"] == event and (
                    predicate is None or predicate(candidate)
                ):
                    return index, candidate
            status = self.process.poll()
            remaining = deadline - time.monotonic()
            if status is not None or remaining <= 0:
                reason = (
                    f"development process exited {status} before {event}"
                    if status is not None
                    else f"timed out waiting for {event}"
                )
                detail = (
                    failure_detail()
                    if failure_detail is not None
                    else f"stdout:{''.join(self.stdout_lines)}\nstderr:{''.join(self.stderr_lines)}"
                )
                raise AssertionError(f"{reason}\n{detail}")
            try:
                self.updates.get(timeout=min(remaining, 0.25))
            except queue.Empty:
                pass

    def stop(self) -> None:
        result = subprocess.run(
            ["docker", "kill", "--signal=SIGINT", self.name],
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0 and self.process.poll() is None:
            raise AssertionError(f"could not signal development container: {result.stderr}")
        status = self.process.wait(timeout=15)
        self.read_to_end()
        assert status == 130, f"development container exited {status}"

    def signal_pid(self, pid: int) -> None:
        result = subprocess.run(
            [
                "docker",
                "exec",
                self.name,
                "node",
                "-e",
                "process.kill(Number(process.argv[1]), 'SIGKILL')",
                str(pid),
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"could not kill owned service {pid}: {result.stderr}"
            )

    def wait_exit(self, expected: int, timeout: float = 20.0) -> None:
        status = self.process.wait(timeout=timeout)
        self.read_to_end()
        assert status == expected, f"development container exited {status}"

    def read_to_end(self) -> None:
        """After the process ended: wait until both readers reach the end of their pipes.

        The last events, such as command-completed, can still be in the pipe
        when the process has exited, and a loaded machine can take seconds to
        schedule the reader. The pipes close once wphx dev (or its container)
        has exited, since nothing it starts shares them; the limit only reports
        a pipe that stays open."""
        for thread in (self.stdout_thread, self.stderr_thread):
            thread.join(timeout=60)
            assert not thread.is_alive(), (
                "an output pipe of wphx dev was still open 60 s after it exited: a process it started holds it"
            )

    def assert_container_removed(self, timeout: float = 5.0) -> None:
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            result = subprocess.run(
                ["docker", "inspect", self.name],
                text=True,
                capture_output=True,
                check=False,
            )
            if result.returncode != 0:
                return
            time.sleep(0.05)
        raise AssertionError(f"development container {self.name} was not removed")

    def run_node(self, source: str) -> None:
        result = subprocess.run(
            [
                "docker",
                "exec",
                "--workdir",
                "/evidence/project",
                self.name,
                "node",
                "-e",
                source,
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"in-container edit failed {result.returncode}\n"
                f"stdout:{result.stdout}\nstderr:{result.stderr}"
            )

    def run_node_result(self, source: str, *arguments: object) -> str:
        result = subprocess.run(
            [
                "docker",
                "exec",
                "--workdir",
                "/evidence/project",
                self.name,
                "node",
                "-e",
                source,
                *[str(argument) for argument in arguments],
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"in-container probe failed {result.returncode}\n"
                f"stdout:{result.stdout}\nstderr:{result.stderr}"
            )
        return result.stdout.strip()

    def start_unrelated(self, pid_path: str) -> None:
        result = subprocess.run(
            [
                "docker",
                "exec",
                "--detach",
                "--workdir",
                "/evidence/project",
                self.name,
                "node",
                "src/dev-service-unrelated.mjs",
                pid_path,
            ],
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"could not start unrelated process: {result.stderr}"
            )

    def force_cleanup(self) -> None:
        if self.process.poll() is None:
            subprocess.run(
                ["docker", "kill", self.name],
                text=True,
                capture_output=True,
                check=False,
            )
            self.process.wait(timeout=10)


class LocalDevSession(DevSession):
    """Run the process-tree case without weakening the exact hosted Docker gate."""

    def __init__(
        self,
        runtime: Path,
        evidence: Path,
        project: Path,
        tools: Path,
        *,
        service_mode: str | None = None,
        service_probe: bool = False,
    ) -> None:
        self.name = "wordpresshx-sdk044-local-" + uuid.uuid4().hex[:12]
        self.events = []
        self.stdout_lines = []
        self.stderr_lines = []
        self.updates = queue.Queue()
        environment = os.environ.copy()
        environment.update(
            {
                "PATH": f"{tools.resolve()}{os.pathsep}{environment['PATH']}",
                "WPHX_FAKE_TRACE": str(evidence / "compiler-events.jsonl"),
                "WPHX_UNDECLARED_SECRET": "must-not-reach-services",
            }
        )
        if service_mode is not None:
            environment["WPHX_FAKE_SERVICE_PLAN"] = service_mode
        if service_mode in {"process-tree", "process-tree-rapid"}:
            environment["WPHX_TREE_SECRET"] = "tree-secret-value"
        self.project = project
        self.evidence = evidence
        creationflags = (
            subprocess.CREATE_NEW_PROCESS_GROUP if sys.platform == "win32" else 0
        )
        command = (
            [
                "node",
                str((runtime / "win-probe.js").resolve()),
                str(project.resolve()),
                service_mode,
            ]
            if service_probe and service_mode is not None
            else [
                "node",
                str((runtime / "index.js").resolve()),
                "dev",
                "--project",
                str(project.resolve()),
                "--json",
            ]
        )
        self.process = subprocess.Popen(
            command,
            cwd=project,
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            bufsize=1,
            start_new_session=sys.platform != "win32",
            creationflags=creationflags,
        )
        assert self.process.stdout is not None
        assert self.process.stderr is not None
        self.stdout_complete = threading.Event()
        self.stdout_thread = threading.Thread(
            target=self._read_stdout, args=(self.process.stdout,), daemon=True
        )
        self.stderr_thread = threading.Thread(
            target=self._read_stderr, args=(self.process.stderr,), daemon=True
        )
        self.stdout_thread.start()
        self.stderr_thread.start()

    def stop(self) -> None:
        self.process.send_signal(
            signal.CTRL_BREAK_EVENT if sys.platform == "win32" else signal.SIGINT
        )
        status = self.process.wait(timeout=15)
        self.read_to_end()
        assert status == 130, f"local development process exited {status}"

    def signal_pid(self, pid: int) -> None:
        try:
            os.kill(pid, signal.SIGTERM if sys.platform == "win32" else signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass

    def assert_container_removed(self, timeout: float = 5.0) -> None:
        assert self.process.poll() is not None

    def run_node(self, source: str) -> None:
        result = subprocess.run(
            ["node", "-e", source],
            cwd=self.project,
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"local edit failed {result.returncode}\n"
                f"stdout:{result.stdout}\nstderr:{result.stderr}"
            )

    def run_node_result(self, source: str, *arguments: object) -> str:
        result = subprocess.run(
            ["node", "-e", source, *[str(argument) for argument in arguments]],
            cwd=self.project,
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            raise AssertionError(
                f"local probe failed {result.returncode}\n"
                f"stdout:{result.stdout}\nstderr:{result.stderr}"
            )
        return result.stdout.strip()

    def start_unrelated(self, pid_path: str) -> None:
        creationflags = (
            subprocess.CREATE_NEW_PROCESS_GROUP if sys.platform == "win32" else 0
        )
        subprocess.Popen(
            ["node", "src/dev-service-unrelated.mjs", pid_path],
            cwd=self.project,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=sys.platform != "win32",
            creationflags=creationflags,
        )

    def force_cleanup(self) -> None:
        if sys.platform == "win32":
            if self.process.poll() is None:
                self.process.kill()
                self.process.wait(timeout=10)
            return
        trace_path = self.project / ".wphx/runtime/service-trace.jsonl"
        if trace_path.exists():
            for value in service_trace(self.project):
                if value.get("event") != "started":
                    continue
                pid = int(value["pid"])
                try:
                    os.killpg(pid, signal.SIGKILL)
                except ProcessLookupError:
                    try:
                        os.kill(pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                except PermissionError:
                    pass
        if self.process.poll() is None:
            try:
                os.killpg(self.process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            self.process.wait(timeout=10)
        # A wphx dev that was killed leaves its compile server; a container ends it, this machine does not.
        stop_fake_servers(self.evidence)


def validate_event_stream(
    events: list[dict[str, object]], *, expected_exit: int = 130
) -> None:
    """One complete `wphx dev --json` run: `validate_cli_run` of test-contract.py checks each event against the closed
    event schema and the machine-path rule, and the run's order and exit code."""
    CONTRACT.validate_cli_run(events, EVENT_VALIDATOR, exit_code=expected_exit)
    assert {event["command"] for event in events} == {"dev"}


def run_bounded(runtime: Path, evidence: Path, project_name: str) -> None:
    command = [
        "docker",
        "run",
        "--rm",
        "--network",
        "none",
        "--user",
        f"{os.getuid()}:{os.getgid()}",
        "--mount",
        f"type=bind,src={runtime.resolve()},dst=/runtime,readonly",
        "--mount",
        f"type=bind,src={evidence.resolve()},dst=/evidence",
        "--env",
        "PATH=/evidence/tools:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
        "-w",
        f"/evidence/{project_name}",
        NODE_IMAGE,
        "node",
        "/runtime/index.js",
        "build",
        "--project",
        f"/evidence/{project_name}",
        "--json",
    ]
    result = subprocess.run(command, text=True, capture_output=True, check=False)
    if result.returncode != 0:
        raise AssertionError(
            f"clean oracle build exited {result.returncode}\n{result.stdout}\n{result.stderr}"
        )


def service_trace(project: Path) -> list[dict[str, object]]:
    path = project / ".wphx/runtime/service-trace.jsonl"
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()]


def docker_trace(project: Path) -> list[dict[str, object]]:
    path = project / ".wphx/runtime/docker-events.jsonl"
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()]


def browser_page_loads(project: Path) -> int:
    path = project / ".wphx/runtime/browser-page-loads.jsonl"
    if not path.exists():
        return 0
    return len(path.read_text().splitlines())


def wait_for_path(path: Path, process: subprocess.Popen[str], timeout: float) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists():
            return
        if process.poll() is not None:
            stdout, stderr = process.communicate()
            raise AssertionError(
                f"browser exited {process.returncode} before {path.name}\n"
                f"stdout:{stdout}\nstderr:{stderr}"
            )
        time.sleep(0.05)
    raise AssertionError(f"timed out waiting for browser marker {path}")


def stop_browser_process(process: subprocess.Popen[str], container_name: str) -> None:
    try:
        subprocess.run(
            ["docker", "kill", container_name],
            text=True,
            capture_output=True,
            check=False,
            timeout=BROWSER_STOP_TIMEOUT_SECONDS,
        )
    except subprocess.TimeoutExpired:
        pass
    if process.poll() is not None:
        return
    try:
        process.terminate()
    except ProcessLookupError:
        return
    try:
        process.wait(timeout=BROWSER_STOP_TIMEOUT_SECONDS)
    except subprocess.TimeoutExpired:
        try:
            process.kill()
        except ProcessLookupError:
            return
        try:
            process.wait(timeout=BROWSER_STOP_TIMEOUT_SECONDS)
        except subprocess.TimeoutExpired:
            pass


def wait_for_docker_event(project: Path, event: str, timeout: float = 5.0) -> dict[str, object]:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        for value in docker_trace(project):
            if value["event"] == event:
                return value
        time.sleep(0.05)
    raise AssertionError(f"timed out waiting for controlled Docker event {event}")


def service_ids(events: list[dict[str, object]], event_name: str) -> list[object]:
    return [
        event["payload"]["serviceId"]
        for event in events
        if event["event"] == event_name
    ]


def wait_for_process_group_gone(
    session: DevSession, process_group_id: int, timeout: float = 2.0
) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = session.run_node_result(
            "const id=Number(process.argv[1]);"
            "try{process.kill(process.platform==='win32'?id:-id,0);"
            "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
            process_group_id,
        )
        if result == "dead":
            return
        time.sleep(0.025)
    raise AssertionError(
        f"owned process group still live after bounded termination: {process_group_id}"
    )


def process_group_alive(session: DevSession, process_group_id: int) -> bool:
    return (
        session.run_node_result(
            "const id=Number(process.argv[1]);"
            "try{process.kill(process.platform==='win32'?id:-id,0);"
            "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
            process_group_id,
        )
        == "alive"
    )


def wait_for_process_ids_gone(
    session: DevSession, process_ids: list[int], timeout: float = 2.0
) -> None:
    deadline = time.monotonic() + timeout
    remaining = process_ids
    while time.monotonic() < deadline:
        remaining = [
            process_id
            for process_id in process_ids
            if session.run_node_result(
                "try{process.kill(Number(process.argv[1]),0);"
                "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
                process_id,
            )
            == "alive"
        ]
        if not remaining:
            return
        time.sleep(0.025)
    raise AssertionError(
        f"owned process IDs still live after bounded termination: {remaining}"
    )


def prepare_service_case(
    parent: Path, name: str
) -> tuple[Path, Path, Path]:
    evidence = parent / name
    evidence.mkdir()
    project = evidence / "project"
    shutil.copytree(PROJECT_FIXTURE, project)
    install_service_fixture(project)
    return evidence, project, make_tools(evidence)


def admit_runtime_environment(
    project: Path, name: str, service_id: str
) -> None:
    config_path = project / "wordpress-hx.json"
    config = json.loads(config_path.read_text())
    runtime_environment = config["environment"]["runtime"]
    runtime_environment.append(
        {
            "name": name,
            "required": True,
            "classification": "secret-runtime",
            "services": [service_id],
        }
    )
    runtime_environment.sort(key=lambda value: value["name"])
    config_path.write_text(json.dumps(config, ensure_ascii=False, indent=2) + "\n")

    lock_path = project / ".wphx/project.lock.json"
    lock = json.loads(lock_path.read_text())
    lock["project"]["configSemanticSha256"] = hashlib.sha256(
        canonical(config)
    ).hexdigest()
    lock.pop("lockDigest")
    lock["lockDigest"] = hashlib.sha256(canonical(lock)).hexdigest()
    lock_path.write_bytes(canonical(lock, newline=True))


def validate_wordpress_compose(path: Path) -> None:
    environment = os.environ.copy()
    environment.update(
        {
            "WP_DB_PASSWORD": "compose-validation-only",
            "WPHX_INTERNAL_WORDPRESS_DB_PASSWORD": "compose-validation-only",
            "WPHX_INTERNAL_WORDPRESS_DB_ROOT_PASSWORD": "compose-validation-root-only",
            "WPHX_INTERNAL_WORDPRESS_RELOAD_CLIENT": "http://127.0.0.1:45000/wordpresshx/reload/"
            + "a" * 64
            + "/client.js",
            "WPHX_INTERNAL_WORDPRESS_RELOAD_EVENTS": "http://127.0.0.1:45000/wordpresshx/reload/"
            + "a" * 64
            + "/events",
        }
    )
    result = subprocess.run(
        ["docker", "compose", "--file", str(path), "config", "--quiet"],
        text=True,
        capture_output=True,
        check=False,
        env=environment,
    )
    if result.returncode != 0:
        raise AssertionError(
            f"real Docker Compose rejected generated provider config: {result.stderr}"
        )
    assert not result.stdout


def healthy_start_detail(
    project: Path, session: DevSession, service_id: str
) -> str:
    """Report only known fixture outcomes. An early stop alone cannot establish a port conflict."""
    # The process can exit while its last events are still in the pipe.
    # Check EOF before copying so a partial snapshot can never claim completion.
    complete = session.stdout_complete.is_set()
    events = session.events.copy()

    def observed(kind: str) -> bool | None:
        if service_id in service_ids(events, kind):
            return True
        return False if complete else None

    listen = "unobserved"
    try:
        for row in service_trace(project):
            if isinstance(row, dict) and row.get("serviceId") == service_id:
                if row.get("event") in ("started", "EADDRINUSE", "listen-error"):
                    listen = row["event"]
    except (OSError, ValueError):
        listen = "unreadable"
    diagnostic = None
    for event in events:
        if event["event"] == "diagnostic":
            code = event["payload"].get("diagnostic", {}).get("code")
            if code in ("WPHX2321", "WPHX2323"):
                diagnostic = code
                break
    # Diagnostics are run-wide. Only the fixture trace ties a listen result to this service.
    return canonical(
        {
            "waitingFor": service_id,
            "stdoutComplete": complete,
            "starting": observed("service-starting"),
            "stopped": observed("service-stopped"),
            "listen": listen,
            "runDiagnostic": diagnostic,
        }
    ).decode()


def check_service_start_evidence(parent: Path) -> None:
    """Exercise the Node listen failure without racing the CLI's free-port selection."""
    project = parent / "listen-conflict"
    (project / "src").mkdir(parents=True)
    trace = project / ".wphx/runtime/service-trace.jsonl"
    trace.parent.mkdir(parents=True)
    install_service_fixture(project)
    with socket.socket() as holder:
        holder.bind(("127.0.0.1", 0))
        holder.listen()
        result = subprocess.run(
            ["node", "src/dev-service.mjs", "api", str(holder.getsockname()[1]), str(trace)],
            cwd=project,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=10,
            check=False,
        )
    assert result.returncode != 0

    # Hold the reader until the supervisor has exited and wait_for has reported
    # its failure. No scheduling delay or port allocation can decide the result.
    release = threading.Event()

    class DelayedSession(LocalDevSession):
        def _read_stdout(self, stream) -> None:
            release.wait()
            super()._read_stdout(stream)

    events = [
        {"event": kind, "payload": {"serviceId": service_id}}
        for service_id in ("api", "frontend")
        for kind in ("service-starting", "service-stopped")
    ]
    events.append(
        {"event": "diagnostic", "payload": {"diagnostic": {"code": "WPHX2321", "message": "private"}}}
    )
    output = "".join(
        canonical({"schema": "wordpress-hx.cli-event.v1", **item}, newline=True).decode()
        for item in events
    )
    (project / "index.js").write_text(
        f"process.stdout.write({json.dumps(output)});\n"
        "process.stderr.write(process.env.WPHX_UNDECLARED_SECRET);\n"
        "process.exitCode = 9;\n"
    )
    session = DelayedSession(runtime=project, evidence=project, project=project, tools=project)

    def report(service_id: str) -> dict[str, object]:
        try:
            session.wait_for(
                "service-ready",
                failure_detail=lambda: healthy_start_detail(project, session, service_id),
            )
        except AssertionError as error:
            reason, detail = str(error).split("\n", 1)
            assert reason == "development process exited 9 before service-ready"
            return json.loads(detail)
        raise AssertionError("the supervisor exited without reporting readiness")

    with session.process:
        try:
            status = session.process.wait(timeout=10)
            assert status == 9
            pending = report("api")
        finally:
            release.set()
            session.force_cleanup()
            for reader in (session.stdout_thread, session.stderr_thread):
                reader.join(timeout=5)
                assert not reader.is_alive()

    assert pending == {
        "waitingFor": "api",
        "starting": None,
        "stopped": None,
        "listen": "EADDRINUSE",
        "runDiagnostic": None,
        "stdoutComplete": False,
    }, pending
    # Only api tried to bind. The same CLI stop for another service is insufficient evidence.
    for service_id, expected in (("api", "EADDRINUSE"), ("frontend", "unobserved")):
        assert report(service_id) == {
            "waitingFor": service_id,
            "starting": True,
            "stopped": True,
            "listen": expected,
            "runDiagnostic": "WPHX2321",
            "stdoutComplete": True,
        }
    assert report("absent")["stopped"] is False


def run_healthy_service_case(runtime: Path, parent: Path) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(parent, "services-healthy")
    session = DevSession(
        runtime, evidence, project, tools, service_mode="healthy"
    )
    try:
        api_index, api = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId") == "api",
            failure_detail=lambda: healthy_start_detail(project, session, "api"),
        )
        _, frontend = session.wait_for(
            "service-ready",
            after=api_index + 1,
            predicate=lambda value: value["payload"].get("serviceId") == "frontend",
            failure_detail=lambda: healthy_start_detail(project, session, "frontend"),
        )
        session.wait_for("watch-ready")
        assert service_ids(session.events, "service-starting") == ["api", "frontend"]
        assert service_ids(session.events, "service-ready") == ["api", "frontend"]
        api_port = int(
            str(api["payload"]["url"])
            .removeprefix("http://127.0.0.1:")
            .removesuffix("/")
        )
        frontend_port = int(
            str(frontend["payload"]["url"])
            .removeprefix("http://127.0.0.1:")
            .removesuffix("/")
        )
        assert 44100 <= api_port <= 44200
        assert 44100 <= frontend_port <= 44200
        assert api_port != frontend_port

        running = [
            value for value in service_trace(project) if value["event"] == "started"
        ]
        assert [value["serviceId"] for value in running] == ["api", "frontend"]
        assert [value["port"] for value in running] == [api_port, frontend_port]
        assert all(value["secretPresent"] is False for value in running)

        session.stop()
        session.wait_for("command-completed", timeout=2)
        validate_event_stream(session.events)
        assert service_ids(session.events, "service-stopped") == [
            "frontend",
            "api",
            "compiler",
        ]
        stopped = [
            value["serviceId"]
            for value in service_trace(project)
            if value["event"] == "stopped"
        ]
        assert stopped == ["frontend", "api"]
        assert not session.stderr_lines
        session.assert_container_removed()
        return {
            "readyOrder": ["api", "frontend"],
            "distinctLoopbackPorts": 2,
            "portSearchRange": [44100, 44200],
            "shutdownOrder": ["frontend", "api", "compiler"],
        }
    finally:
        session.force_cleanup()


def run_restart_service_case(runtime: Path, parent: Path) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(parent, "services-restart")
    session = DevSession(
        runtime, evidence, project, tools, service_mode="healthy"
    )
    try:
        _, first_api = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId") == "api",
        )
        first_frontend_index, _ = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId") == "frontend",
        )
        first_running = [
            value for value in service_trace(project) if value["event"] == "started"
        ]
        session.signal_pid(
            int(
                next(
                    value["pid"]
                    for value in first_running
                    if value["serviceId"] == "api"
                )
            )
        )

        second_api_index, second_api = session.wait_for(
            "service-ready",
            after=first_frontend_index + 1,
            predicate=lambda value: value["payload"].get("serviceId") == "api",
        )
        session.wait_for(
            "service-ready",
            after=second_api_index + 1,
            predicate=lambda value: value["payload"].get("serviceId") == "frontend",
        )
        assert first_api["payload"]["url"] == second_api["payload"]["url"]
        restarted = [
            value for value in service_trace(project) if value["event"] == "started"
        ]
        assert [value["serviceId"] for value in restarted] == [
            "api",
            "frontend",
            "api",
            "frontend",
        ]
        assert all(value["secretPresent"] is False for value in restarted)
        session.signal_pid(
            int(
                [
                    value["pid"]
                    for value in restarted
                    if value["serviceId"] == "api"
                ][-1]
            )
        )

        diagnostic_index, _ = session.wait_for(
            "diagnostic",
            predicate=lambda value: value["payload"]
            .get("diagnostic", {})
            .get("code")
            == "WPHX2325",
        )
        session.wait_for("command-completed", after=diagnostic_index + 1)
        session.wait_exit(7)
        validate_event_stream(session.events, expected_exit=7)
        assert service_ids(session.events, "service-stopped") == [
            "frontend",
            "api",
            "frontend",
            "api",
            "compiler",
        ]
        assert not session.stderr_lines
        session.assert_container_removed()
        return {"starts": 4, "restartAttempts": 1, "exitCode": 7}
    finally:
        session.force_cleanup()


def run_timeout_service_case(runtime: Path, parent: Path) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(parent, "services-timeout")
    session = DevSession(
        runtime, evidence, project, tools, service_mode="timeout"
    )
    try:
        diagnostic_index, _ = session.wait_for(
            "diagnostic",
            predicate=lambda value: value["payload"]
            .get("diagnostic", {})
            .get("code")
            == "WPHX2323",
        )
        session.wait_for("watch-ready")
        # wphx dev stops the timed-out service's whole process tree before it reports the timeout.
        stopped_index, _ = session.wait_for(
            "service-stopped",
            predicate=lambda value: value["payload"].get("serviceId") == "timeout",
        )
        assert stopped_index < diagnostic_index
        # The 300 ms readiness limit runs from the start of the service host, a Node process that then starts the
        # service, another Node process. On a loaded machine the limit can end before the service has run any of
        # its code; the graceful stop then ends it before it records anything (and before it could install its
        # SIGTERM handler). A service that did start installed its handler first, so it records "stopped" before
        # it exits, which is before wphx dev reports service-stopped. The graceful stop of a service that is known
        # to run is checked by the process-tree and hangup cases, which wait for service-ready.
        timed_out = service_trace(project)
        events = [value["event"] for value in timed_out]
        assert events in ([], ["started", "stopped"]), timed_out
        assert all(value["serviceId"] == "timeout" for value in timed_out), timed_out
        assert all(value["secretPresent"] is False for value in timed_out), timed_out

        session.stop()
        session.wait_for("command-completed", timeout=2)
        validate_event_stream(session.events)
        assert service_ids(session.events, "service-stopped") == [
            "timeout",
            "compiler",
        ]
        assert not session.stderr_lines
        session.assert_container_removed()
        return {"diagnostic": "WPHX2323", "exitCode": 130}
    finally:
        session.force_cleanup()


def run_process_tree_service_case(
    runtime: Path,
    parent: Path,
    *,
    local: bool = False,
    service_probe: bool = False,
) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(parent, "services-process-tree")
    admit_runtime_environment(project, "WPHX_TREE_SECRET", "process-tree")
    mode_path = project / ".wphx/runtime/service-mode.txt"
    mode_path.parent.mkdir(parents=True, exist_ok=True)
    mode_path.write_text("process-tree\n")
    session = (
        LocalDevSession(
            runtime,
            evidence,
            project,
            tools,
            service_mode="process-tree",
            service_probe=service_probe,
        )
        if local
        else DevSession(
            runtime, evidence, project, tools, service_mode="process-tree"
        )
    )
    unrelated_pid: int | None = None
    try:
        _, ready = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId")
            == "process-tree",
        )
        session.wait_for("watch-ready")
        port = int(
            str(ready["payload"]["url"])
            .removeprefix("http://127.0.0.1:")
            .removesuffix("/")
        )
        started = [
            value
            for value in service_trace(project)
            if value["event"] == "started"
        ]
        assert len(started) == 3, started
        assert all(value["treeSecretPresent"] is True for value in started)
        assert all(value["secretPresent"] is False for value in started)
        owned_pids = [int(value["pid"]) for value in started]
        assert len(set(owned_pids)) == 3
        root = next(value for value in started if value.get("role") is None)
        process_group_id = int(root["ppid"])
        assert process_group_id not in owned_pids

        unrelated_path = ".wphx/runtime/unrelated.pid"
        session.start_unrelated(unrelated_path)
        unrelated_host_path = project / unrelated_path
        deadline = time.monotonic() + 5
        unrelated_pid = read_pid_file(unrelated_host_path, deadline)

        if service_probe:
            session.stop()
        else:
            transition_start = len(session.events)
            session.run_node(
                "const fs=require('fs');"
                "fs.writeFileSync('.wphx/runtime/service-mode.txt','none\\n');"
                "fs.appendFileSync('src/acme/site/Site.hx','\\n// remove process tree\\n');"
            )
            session.wait_for(
                "service-stopped",
                after=transition_start,
                predicate=lambda value: value["payload"].get("serviceId")
                == "process-tree",
                timeout=15,
            )
            session.wait_for(
                "build-published",
                after=transition_start,
                predicate=lambda value: value["payload"].get("generation") == 2,
            )

        stopped_trace = service_trace(project)
        assert any(
            value["event"] == "ignored-term"
            and value.get("role") == "grandchild"
            for value in stopped_trace
        ), stopped_trace
        wait_for_process_group_gone(session, process_group_id)
        wait_for_process_ids_gone(session, owned_pids)
        assert (
            session.run_node_result(
                "try{process.kill(Number(process.argv[1]),0);"
                "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
                unrelated_pid,
            )
            == "alive"
        )
        assert (
            session.run_node_result(
                "const net=require('net');"
                "const server=net.createServer();"
                "server.once('error',()=>process.exit(1));"
                "server.listen(Number(process.argv[1]),'127.0.0.1',()=>{"
                "process.stdout.write('free');server.close()})",
                port,
            )
            == "free"
        )

        session.signal_pid(unrelated_pid)
        unrelated_pid = None
        if not service_probe:
            session.stop()
        session.wait_for("command-completed", timeout=2)
        validate_event_stream(session.events)
        expected_stopped = (
            ["process-tree"]
            if service_probe
            else ["process-tree", "compiler"]
        )
        assert service_ids(session.events, "service-stopped") == expected_stopped
        assert not session.stderr_lines
        session.assert_container_removed()
        return {
            "descendants": 2,
            "forcedIgnoringDescendant": True,
            "ownedProcessCount": 4,
            "ownedProcessGroupGone": True,
            "portReleased": port,
            "unrelatedProcessPreserved": True,
        }
    finally:
        if unrelated_pid is not None and session.process.poll() is None:
            session.signal_pid(unrelated_pid)
        session.force_cleanup()


def run_rapid_leader_service_case(
    runtime: Path,
    parent: Path,
    *,
    local: bool = False,
    service_probe: bool = False,
) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(
        parent, "services-process-tree-rapid"
    )
    service_id = "process-tree-rapid"
    admit_runtime_environment(project, "WPHX_TREE_SECRET", service_id)
    mode_path = project / ".wphx/runtime/service-mode.txt"
    mode_path.parent.mkdir(parents=True, exist_ok=True)
    mode_path.write_text(service_id + "\n")
    session = (
        LocalDevSession(
            runtime,
            evidence,
            project,
            tools,
            service_mode=service_id,
            service_probe=service_probe,
        )
        if local
        else DevSession(
            runtime, evidence, project, tools, service_mode=service_id
        )
    )
    unrelated_pid: int | None = None
    try:
        first_start, _ = session.wait_for(
            "service-starting",
            predicate=lambda value: value["payload"].get("serviceId")
            == service_id,
        )
        unrelated_path = ".wphx/runtime/unrelated.pid"
        session.start_unrelated(unrelated_path)
        unrelated_host_path = project / unrelated_path
        deadline = time.monotonic() + 5
        unrelated_pid = read_pid_file(unrelated_host_path, deadline)

        first_stop, _ = session.wait_for(
            "service-stopped",
            after=first_start,
            predicate=lambda value: value["payload"].get("serviceId")
            == service_id,
            timeout=15,
        )
        _, second_ready = session.wait_for(
            "service-ready",
            after=first_stop + 1,
            predicate=lambda value: value["payload"].get("serviceId")
            == service_id,
            timeout=15,
        )
        started = [
            value
            for value in service_trace(project)
            if value["event"] == "started"
        ]
        assert len(started) == 6, started
        assert all(value["treeSecretPresent"] is True for value in started)
        assert all(value["secretPresent"] is False for value in started)
        roots = [value for value in started if value.get("role") is None]
        assert len(roots) == 2
        first_group_id = int(roots[0]["ppid"])
        second_group_id = int(roots[1]["ppid"])
        assert first_group_id != second_group_id
        assert any(
            value["event"] == "leader-exit"
            and int(value["pid"]) == int(roots[0]["pid"])
            for value in service_trace(project)
        )
        wait_for_process_group_gone(session, first_group_id)
        wait_for_process_ids_gone(
            session,
            [int(value["pid"]) for value in started[:3]],
        )
        assert process_group_alive(session, second_group_id)
        assert (
            session.run_node_result(
                "try{process.kill(Number(process.argv[1]),0);"
                "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
                unrelated_pid,
            )
            == "alive"
        )

        port = int(
            str(second_ready["payload"]["url"])
            .removeprefix("http://127.0.0.1:")
            .removesuffix("/")
        )
        if service_probe:
            session.stop()
        else:
            transition_start = len(session.events)
            session.run_node(
                "const fs=require('fs');"
                "fs.writeFileSync('.wphx/runtime/service-mode.txt','none\\n');"
                "fs.appendFileSync('src/acme/site/Site.hx','\\n// remove rapid tree\\n');"
            )
            session.wait_for(
                "service-stopped",
                after=transition_start,
                predicate=lambda value: value["payload"].get("serviceId")
                == service_id,
                timeout=15,
            )
            session.wait_for(
                "build-published",
                after=transition_start,
                predicate=lambda value: value["payload"].get("generation") == 2,
            )
        wait_for_process_group_gone(session, second_group_id)
        wait_for_process_ids_gone(
            session,
            [int(value["pid"]) for value in started[3:]],
        )
        assert (
            session.run_node_result(
                "const net=require('net');"
                "const server=net.createServer();"
                "server.once('error',()=>process.exit(1));"
                "server.listen(Number(process.argv[1]),'127.0.0.1',()=>{"
                "process.stdout.write('free');server.close()})",
                port,
            )
            == "free"
        )
        assert (
            session.run_node_result(
                "try{process.kill(Number(process.argv[1]),0);"
                "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
                unrelated_pid,
            )
            == "alive"
        )

        session.signal_pid(unrelated_pid)
        unrelated_pid = None
        if not service_probe:
            session.stop()
        session.wait_for("command-completed", timeout=2)
        validate_event_stream(session.events)
        expected_stopped = (
            [service_id, service_id]
            if service_probe
            else [service_id, service_id, "compiler"]
        )
        assert service_ids(session.events, "service-stopped") == expected_stopped
        assert not session.stderr_lines
        session.assert_container_removed()
        return {
            "firstGroupGoneBeforeReplacementReady": True,
            "rapidPayloadLeaderExit": True,
            "replacementGroupDistinct": True,
            "replacementGroupStopped": True,
            "unrelatedProcessPreserved": True,
        }
    finally:
        if unrelated_pid is not None and session.process.poll() is None:
            session.signal_pid(unrelated_pid)
        session.force_cleanup()


def run_abrupt_supervisor_exit_case(
    runtime: Path, parent: Path, *, service_probe: bool = False
) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(
        parent, "services-process-tree-abrupt-supervisor"
    )
    service_id = "process-tree"
    admit_runtime_environment(project, "WPHX_TREE_SECRET", service_id)
    mode_path = project / ".wphx/runtime/service-mode.txt"
    mode_path.parent.mkdir(parents=True, exist_ok=True)
    mode_path.write_text(service_id + "\n")
    session = LocalDevSession(
        runtime,
        evidence,
        project,
        tools,
        service_mode=service_id,
        service_probe=service_probe,
    )
    unrelated_pid: int | None = None
    try:
        _, ready = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId")
            == service_id,
        )
        session.wait_for("watch-ready")
        port = int(
            str(ready["payload"]["url"])
            .removeprefix("http://127.0.0.1:")
            .removesuffix("/")
        )
        started = [
            value
            for value in service_trace(project)
            if value["event"] == "started"
        ]
        assert len(started) == 3, started
        assert all(value["treeSecretPresent"] is True for value in started)
        owned_pids = [int(value["pid"]) for value in started]
        root = next(value for value in started if value.get("role") is None)
        process_group_id = int(root["ppid"])
        assert process_group_id not in owned_pids

        unrelated_path = ".wphx/runtime/unrelated.pid"
        session.start_unrelated(unrelated_path)
        unrelated_host_path = project / unrelated_path
        deadline = time.monotonic() + 5
        unrelated_pid = read_pid_file(unrelated_host_path, deadline)

        session.process.kill()
        session.process.wait(timeout=10)
        session.read_to_end()

        wait_for_process_group_gone(session, process_group_id, timeout=5)
        wait_for_process_ids_gone(session, owned_pids, timeout=5)
        assert (
            session.run_node_result(
                "try{process.kill(Number(process.argv[1]),0);"
                "process.stdout.write('alive')}catch{process.stdout.write('dead')}",
                unrelated_pid,
            )
            == "alive"
        )
        assert (
            session.run_node_result(
                "const net=require('net');"
                "const server=net.createServer();"
                "server.once('error',()=>process.exit(1));"
                "server.listen(Number(process.argv[1]),'127.0.0.1',()=>{"
                "process.stdout.write('free');server.close()})",
                port,
            )
            == "free"
        )

        session.signal_pid(unrelated_pid)
        unrelated_pid = None
        return {
            "ownedProcessCount": 4,
            "parentPipeEofTerminatesTree": True,
            "portReleased": port,
            "runtimeSecretProcessesGone": True,
            "unrelatedProcessPreserved": True,
        }
    finally:
        if unrelated_pid is not None:
            session.signal_pid(unrelated_pid)
        session.force_cleanup()


def read_pid_file(path: Path, deadline: float) -> int:
    """The process ID, one line, that src/dev-service-unrelated.mjs writes to `path`.

    The writer renames a complete file into place, so the file is absent or
    whole; a line without its newline would still be read as unfinished."""
    while time.monotonic() < deadline:
        text = path.read_text() if path.exists() else ""
        if text.endswith("\n") and text[:-1].isdigit():
            return int(text[:-1])
        time.sleep(0.025)
    raise AssertionError(f"no process ID in {path}")


def stop_fake_servers(evidence: Path) -> None:
    """SIGKILL each fake compile server of the trace that still runs as one; an ended one's ID may name another program."""
    trace = evidence / "compiler-events.jsonl"
    if not trace.exists():
        return
    for pid in compiler_server_pids(evidence):
        listing = subprocess.run(["ps", "-o", "args=", "-p", str(pid)], text=True, capture_output=True, check=False)
        if "--wait" in listing.stdout.split():
            try:
                os.kill(pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass


def compiler_server_pids(evidence: Path) -> list[int]:
    """The fake compile servers that wphx dev started, from the fake haxe's trace."""
    trace = evidence / "compiler-events.jsonl"
    return [
        int(value["pid"])
        for value in (json.loads(line) for line in trace.read_text().splitlines())
        if value["event"] == "started"
    ]


def run_second_interrupt_case(runtime: Path, parent: Path) -> dict[str, object]:
    """A second Ctrl-C while the shutdown waits exits at once and stops everything.

    The slow-stop service and the fake compile server both ignore SIGTERM,
    so after the first SIGINT the shutdown waits 3 s for the service's
    graceful stop and 1.5 s for the server's. A second SIGINT within that wait
    must end wphx dev within 2 s with exit 130, leave no process of the
    service or of the compile server, say that nothing it started still runs
    (WPHX2106), and end the event stream with command-completed. wphx dev runs
    on the host, where the test can see those processes after it exits.
    """
    evidence, project, tools = prepare_service_case(parent, "services-second-interrupt")
    service_id = "slow-stop"
    mode_path = project / ".wphx/runtime/service-mode.txt"
    mode_path.parent.mkdir(parents=True, exist_ok=True)
    mode_path.write_text(service_id + "\n")
    (project / ".wphx/runtime/server-ignores-term").write_text("ignore\n")
    session = LocalDevSession(runtime, evidence, project, tools, service_mode=service_id)
    try:
        session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId") == service_id,
        )
        session.wait_for("watch-ready")
        started = [value for value in service_trace(project) if value["event"] == "started"]
        assert len(started) == 1, started
        owned_pids = [int(started[0]["pid"])]
        # The service host leads the service's process group.
        process_group_id = int(started[0]["ppid"])
        servers = compiler_server_pids(evidence)
        assert len(servers) == 1, servers
        traced = len(service_trace(project))

        session.process.send_signal(signal.SIGINT)
        session.wait_for("shutdown-started", timeout=5)
        deadline = time.monotonic() + 5
        compiler_trace = evidence / "compiler-events.jsonl"
        while not (
            any(value["event"] == "ignored-term" for value in service_trace(project)[traced:])
            and '"ignored-term"' in compiler_trace.read_text()
        ):
            assert time.monotonic() < deadline, "the service or the compile server never received its graceful stop"
            time.sleep(0.025)
        # Both are still being stopped: wphx dev waits up to 3 s for the service and 1.5 s for the server.
        assert process_group_alive(session, process_group_id)
        assert not [pid for pid in servers if subprocess.run(["kill", "-0", str(pid)], capture_output=True).returncode != 0]
        second = time.monotonic()
        session.process.send_signal(signal.SIGINT)
        status = session.process.wait(timeout=15)
        elapsed = time.monotonic() - second
        session.read_to_end()
        assert status == 130, f"wphx dev exited {status} after a second SIGINT"
        assert elapsed < 2.0, f"wphx dev took {elapsed:.2f} s to exit after a second SIGINT"
        wait_for_process_group_gone(session, process_group_id)
        wait_for_process_ids_gone(session, owned_pids + servers)
        validate_event_stream(session.events)
        warnings = [
            value["payload"]["diagnostic"]
            for value in session.events
            if value["event"] == "diagnostic"
            and value["payload"]["diagnostic"]["code"] == "WPHX2106"
        ]
        assert len(warnings) == 1, warnings
        assert warnings[0]["severity"] == "warning", warnings
        assert "nothing that it started still runs" in warnings[0]["message"], warnings
        assert not session.stderr_lines
        return {
            "exitCode": status,
            "exitedWithinSeconds": 2,
            "ownedProcessGroupGone": True,
            "compileServerGone": True,
        }
    finally:
        session.force_cleanup()
        stop_fake_servers(evidence)


def run_hangup_case(runtime: Path, parent: Path) -> dict[str, object]:
    """Closing the terminal stops wphx dev cleanly with exit 129.

    A shell sends SIGHUP to the whole process group of each job when its
    terminal closes. wphx dev must then run its whole shutdown, as for Ctrl-C:
    stop both services (frontend, then api), stop its compile server, and end
    the event stream with command-completed and exit code 129.
    """
    evidence, project, tools = prepare_service_case(parent, "services-hangup")
    session = LocalDevSession(runtime, evidence, project, tools, service_mode="healthy")
    try:
        session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId") == "frontend",
        )
        session.wait_for("watch-ready")
        servers = compiler_server_pids(evidence)
        assert len(servers) == 1, servers
        os.killpg(session.process.pid, signal.SIGHUP)
        session.wait_exit(129, timeout=15)
        validate_event_stream(session.events, expected_exit=129)
        assert service_ids(session.events, "service-stopped") == ["frontend", "api", "compiler"]
        stopped = [value["serviceId"] for value in service_trace(project) if value["event"] == "stopped"]
        assert stopped == ["frontend", "api"], stopped
        wait_for_process_ids_gone(session, servers)
        assert not session.stderr_lines
        return {"exitCode": 129, "shutdownOrder": ["frontend", "api", "compiler"]}
    finally:
        session.force_cleanup()
        stop_fake_servers(evidence)


def run_wordpress_service_case(
    runtime: Path, parent: Path, browser_tooling: Path
) -> dict[str, object]:
    evidence, project, tools = prepare_service_case(parent, "services-wordpress")
    session = DevSession(
        runtime, evidence, project, tools, service_mode="wordpress"
    )
    browser_name = session.name + "-browser"
    browser: subprocess.Popen[str] | None = None
    try:
        _, ready = session.wait_for(
            "service-ready",
            predicate=lambda value: value["payload"].get("serviceId")
            == "wordpress",
        )
        session.wait_for("watch-ready")
        assert ready["payload"]["url"] == "http://127.0.0.1:44200/"
        assert ready["payload"]["readiness"] == "http"
        assert ready["payload"]["reload"] == "full-page"
        assert service_ids(session.events, "service-starting") == ["wordpress"]

        compose_files = list(
            (project / ".wphx/runtime").glob("wphx-*.compose.json")
        )
        assert len(compose_files) == 1
        compose_bytes = compose_files[0].read_bytes()
        compose = json.loads(compose_bytes)
        assert compose_bytes == canonical(compose, newline=True)
        assert stat.S_IMODE(compose_files[0].stat().st_mode) == 0o600
        assert b"declared-test-only" not in compose_bytes
        assert b"/wordpresshx/reload/" not in compose_bytes
        plugin_directories = list(
            (project / ".wphx/runtime").glob("wphx-*.mu-plugins")
        )
        assert len(plugin_directories) == 1
        plugin_path = plugin_directories[0] / "wordpresshx-dev-reload.php"
        assert stat.S_IMODE(plugin_directories[0].stat().st_mode) == 0o755
        assert stat.S_IMODE(plugin_path.stat().st_mode) == 0o644
        plugin_source = plugin_path.read_text()
        assert "add_action('wp_footer'" in plugin_source
        assert "WPHX_DEV_RELOAD_CLIENT" in plugin_source
        assert "/wordpresshx/reload/" not in plugin_source
        plugin_lint = subprocess.run(
            ["php", "-l", str(plugin_path)],
            text=True,
            capture_output=True,
            check=False,
        )
        assert plugin_lint.returncode == 0, plugin_lint.stderr
        validate_wordpress_compose(compose_files[0])

        started = [
            value for value in docker_trace(project) if value["event"] == "up"
        ]
        assert [value["event"] for value in started] == ["up"], started
        assert started[0]["port"] == 44200
        assert started[0]["declaredPresent"] is False
        assert started[0]["internalPresent"] is True
        assert started[0]["reloadClientPresent"] is True
        assert started[0]["secretPresent"] is False
        security = wait_for_docker_event(project, "reload-security")
        assert {
            key: security[key]
            for key in (
                "allowedClient",
                "allowedEvents",
                "badReferer",
                "invalidCapability",
                "wrongOrigin",
            )
        } == {
            "allowedClient": 200,
            "allowedEvents": 200,
            "badReferer": 403,
            "invalidCapability": 404,
            "wrongOrigin": 403,
        }

        browser_evidence = evidence / "browser"
        browser_evidence.mkdir()
        browser = subprocess.Popen(
            [
                "docker",
                "run",
                "--rm",
                "--name",
                browser_name,
                "--network",
                f"container:{session.name}",
                "--ipc=host",
                "--mount",
                f"type=bind,src={browser_tooling.resolve()},dst=/tooling,readonly",
                "--mount",
                f"type=bind,src={browser_evidence.resolve()},dst=/browser",
                "-w",
                "/tooling",
                PLAYWRIGHT_IMAGE,
                "node",
                "test-browser-reload.mjs",
                "http://127.0.0.1:44200/",
                "/browser",
            ],
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        # A fresh hosted runner may need to pull the immutable browser image
        # before Docker creates the named container. Keep that acquisition
        # outside the page-readiness semantics while retaining a hard bound.
        wait_for_path(
            browser_evidence / "browser-ready",
            browser,
            BROWSER_READY_TIMEOUT_SECONDS,
        )
        assert browser_page_loads(project) == 1

        failed_start = len(session.events)
        session.run_node(
            "const fs=require('fs');"
            "fs.appendFileSync('src/acme/site/Site.hx','\\n// BROKEN_HAXE\\n');"
        )
        session.wait_for("diagnostic", after=failed_start)
        session.wait_for("build-retained", after=failed_start)
        time.sleep(0.75)
        assert browser_page_loads(project) == 1
        assert browser.poll() is None

        rebuild_start = len(session.events)
        session.run_node(
            "const fs=require('fs');"
            "const path='src/acme/site/Site.hx';"
            "fs.writeFileSync('../save.partial',fs.readFileSync(path,'utf8').replace('// BROKEN_HAXE\\n','// wordpress reload\\n'));"
            "fs.renameSync('../save.partial',path);"
        )
        published_index, _ = session.wait_for(
            "build-published",
            after=rebuild_start,
            predicate=lambda value: value["payload"].get("generation") == 2,
        )
        _, reload_event = session.wait_for(
            "reload-requested",
            after=published_index + 1,
            predicate=lambda value: value["payload"].get("serviceId")
            == "wordpress",
        )
        assert reload_event["payload"]["reason"] == (
            "complete ownership transaction published"
        )
        browser_status = browser.wait(timeout=20)
        browser_stdout, browser_stderr = browser.communicate()
        assert browser_status == 0, (
            f"browser reload proof exited {browser_status}\n"
            f"stdout:{browser_stdout}\nstderr:{browser_stderr}"
        )
        browser_result = json.loads(
            (browser_evidence / "browser-result.json").read_text()
        )
        assert browser_result["loads"] == 2
        assert browser_result["navigation"] == "reload"
        assert browser_page_loads(project) == 2
        assert service_ids(session.events, "service-starting") == ["wordpress"]
        assert service_ids(session.events, "service-stopped") == []
        assert [value["event"] for value in docker_trace(project)] == [
            "up",
            "reload-security",
        ]
        assert all(
            b"wordpresshx/reload" not in payload
            and b"WPHX_DEV_RELOAD" not in payload
            for payload in owned_bytes(project).values()
        )
        assert all(
            "/wordpresshx/reload/" not in line for line in session.stdout_lines
        )

        session.stop()
        session.wait_for("command-completed", timeout=2)
        validate_event_stream(session.events)
        assert service_ids(session.events, "service-stopped") == [
            "wordpress",
            "compiler",
        ]
        assert [value["event"] for value in docker_trace(project)] == [
            "up",
            "reload-security",
            "stopped",
            "down",
        ]
        # wphx does not install an explicit Dev.wordpress() site, so it does not keep it.
        assert docker_trace(project)[-1]["volumes"] is True
        assert not list((project / ".wphx/runtime").glob("wphx-*.compose.json"))
        assert not list((project / ".wphx/runtime").glob("wphx-*.mu-plugins"))
        assert not session.stderr_lines
        session.assert_container_removed()
        return {
            "provider": "docker-compose-v2",
            "browser": browser_result,
            "failedBuildReloads": 0,
            "reloadAfterGeneration": 2,
            "serviceRestartsOnSourceEdit": 0,
        }
    finally:
        if browser is not None and browser.poll() is None:
            stop_browser_process(browser, browser_name)
        session.force_cleanup()


def run_service_cases(
    runtime: Path, parent: Path, browser_tooling: Path
) -> dict[str, object]:
    check_service_start_evidence(parent)
    return {
        "healthy": run_healthy_service_case(runtime, parent),
        "processTree": run_process_tree_service_case(runtime, parent),
        "processTreeRapidLeader": run_rapid_leader_service_case(runtime, parent),
        "restart": run_restart_service_case(runtime, parent),
        "timeout": run_timeout_service_case(runtime, parent),
        "wordpress": run_wordpress_service_case(runtime, parent, browser_tooling),
        # On the host, where the test sees the owned processes after wphx dev exits.
        "secondInterrupt": run_second_interrupt_case(runtime, parent),
        "hangup": run_hangup_case(runtime, parent),
    }


def check_typing_save(runtime: Path, parent: Path) -> None:
    """Distinguish a real disagreement from edits during either direct compile."""
    def sequence(events):
        return [
            event["payload"]["diagnostic"]["code"] if event["event"] == "diagnostic" else event["event"]
            for event in events
            if event["event"] in ("diagnostic", "build-retained", "build-published", "compiler-server-ready", "rebuild-scheduled")
        ]

    evidence = parent / "typing-save"
    project = evidence / "project"
    shutil.copytree(PROJECT_FIXTURE, project)
    session = DevSession(runtime, evidence, project, make_tools(evidence))
    try:
        _, live = session.wait_for("build-published")
        session.wait_for("watch-ready")
        site = "src/acme/site/Site.hx"
        original = (project / site).read_bytes()
        owned = owned_bytes(project)
        lease = project / ".wphx/runtime/compiler-server.json"
        server = lease.read_bytes()
        start = len(session.events)
        edit_project(
            session,
            r"""
const bytes = fs.readFileSync(site);
fs.writeFileSync('../typing-save.hx', bytes, {flag: 'wx'});
fs.writeFileSync('../typing-undo.hx', Buffer.concat([Buffer.from('// BROKEN_HAXE undo\n'), bytes]), {flag: 'wx'});
amend(site, '// BROKEN_HAXE undo\n', '');
""",
        )
        first, reported = session.wait_for("build-retained", after=start)
        end, confirmed = session.wait_for("build-retained", after=first + 1)
        for retained in (reported, confirmed):
            assert retained["payload"]["retainedManifestDigest"] == live["payload"]["manifestDigest"]
        failure = ["rebuild-scheduled", "WPHX2002", "build-retained"]
        observed = sequence(session.events[start : end + 1])
        assert observed == failure * 2, observed
        assert not (evidence / "typing-save.hx").exists() and not (evidence / "typing-undo.hx").exists()
        assert (project / site).read_bytes() == b"// BROKEN_HAXE undo\n" + original
        assert owned_bytes(project) == owned
        assert lease.read_bytes() == server

        # Both direct compiles read the same input in the server-only cases.
        # Only the edit during the direct build invalidates its verdict.
        stale = ["WPHX2200", "build-retained", "rebuild-scheduled"]
        for generation, rejected, background, foreground, expected in (
            (2, "BROKEN_HAXE", "repaired", None, []),
            (3, "SERVER_ONLY_ERROR", "SERVER_ONLY_ERROR", "later edit", stale),
            (4, "SERVER_ONLY_ERROR", "SERVER_ONLY_ERROR", None, ["WPHX2104"]),
        ):
            start = len(session.events)
            edit_project(
                session,
                rf"""
const bytes = fs.readFileSync(original(site));
const snapshot = tag => Buffer.concat([Buffer.from('// ' + tag + '\n'), bytes]);
const foreground = {json.dumps(foreground)};
fs.writeFileSync('../typing-save.hx', snapshot('{background}'), {{flag: 'wx'}});
if (foreground !== null) fs.writeFileSync('../typing-build.hx', snapshot(foreground), {{flag: 'wx'}});
save(site, snapshot('{rejected}'));
""",
            )
            first, _ = session.wait_for("build-retained", after=start)
            end, published = session.wait_for("build-published", after=first + 1)
            events = session.events[start : end + 1]
            observed = sequence(events)
            assert observed == [*failure, "rebuild-scheduled", *expected, "build-published"], observed
            for retained in (event for event in events if event["event"] == "build-retained"):
                assert retained["payload"]["retainedManifestDigest"] == live["payload"]["manifestDigest"]
            if foreground is not None:
                assert lease.read_bytes() == server
            assert published["payload"]["generation"] == generation
            assert not (evidence / "typing-save.hx").exists()
            assert not (evidence / "typing-build.hx").exists()
            source = (project / site).read_bytes()
            assert source == f"// {foreground or background}\n".encode() + original
            inputs = json.loads((project / "build/nextjs/.wphx/effective-inputs.json").read_bytes())
            recorded = next(entry for entry in inputs["files"] if entry["path"] == site)
            assert recorded["sha256"] == hashlib.sha256(source).hexdigest()
            live = published
        session.stop()
        validate_event_stream(session.events)
        assert not (project / ".wphx/runtime/compiler-server.json").exists()
    finally:
        session.force_cleanup()


def run(runtime: Path, browser_tooling: Path) -> dict[str, object]:
    temporary_parent = Path(tempfile.gettempdir()).resolve()
    with tempfile.TemporaryDirectory(
        prefix="wordpresshx-sdk044-production-", dir=temporary_parent
    ) as raw:
        evidence = Path(raw)
        project = evidence / "project"
        shutil.copytree(PROJECT_FIXTURE, project)
        tools = make_tools(evidence)
        session = DevSession(runtime, evidence, project, tools)
        try:
            server_index, server_event = session.wait_for("compiler-server-ready")
            initial_index, initial_event = session.wait_for(
                "build-published",
                predicate=lambda value: value["payload"].get("generation") == 1,
            )
            watch_index, _ = session.wait_for("watch-ready")
            assert server_index < initial_index < watch_index
            initial_owned = owned_bytes(project)
            initial_manifest = initial_event["payload"]["manifestDigest"]
            assert (project / ".wphx/runtime/compiler-server.json").is_file()

            burst_start = len(session.events)
            session.run_node(
                "const fs=require('fs');"
                "fs.appendFileSync('src/acme/site/Site.hx','\\n// burst source\\n');"
                "setTimeout(()=>fs.appendFileSync('assets/brand.txt','burst asset\\n'),20);"
            )
            _, generation_two = session.wait_for(
                "build-published",
                after=burst_start,
                predicate=lambda value: value["payload"].get("generation") == 2,
            )
            burst_events = session.events[burst_start:]
            detected = next(
                value for value in burst_events if value["event"] == "change-detected"
            )
            changed_paths = detected["payload"]["changedPaths"]
            assert changed_paths == sorted(set(changed_paths))
            assert {
                "assets/brand.txt",
                "src/acme/site/Site.hx",
            }.issubset(set(changed_paths)), json.dumps(burst_events, sort_keys=True)
            assert detected["payload"]["coalescedChanges"] == len(changed_paths)
            assert (
                sum(value["event"] == "rebuild-scheduled" for value in burst_events) == 1
            )
            assert generation_two["payload"]["manifestDigest"] != initial_manifest
            generation_two_owned = owned_bytes(project)

            failed_start = len(session.events)
            edit_project(session, r"amend(site, '// BROKEN_HAXE\n', '');")
            _, diagnostic = session.wait_for(
                "diagnostic",
                after=failed_start,
                predicate=lambda value: value["payload"]
                .get("diagnostic", {})
                .get("code")
                == "WPHX2002",
            )
            _, retained = session.wait_for("build-retained", after=failed_start)
            assert retained["payload"]["retainedManifestDigest"] == generation_two["payload"][
                "manifestDigest"
            ]
            assert owned_bytes(project) == generation_two_owned
            failed_owned = owned_bytes(project)
            assert failed_owned != initial_owned
            assert diagnostic["status"] == "failed"
            # The stub compiler reports `src/acme/site/Site.hx:1: characters 1-6`.
            assert diagnostic["payload"]["diagnostic"]["source"] == {
                "path": "src/acme/site/Site.hx",
                "origin": "project",
                "line": 1,
                "column": 1,
                "endLine": 1,
                "endColumn": 6,
            }, diagnostic

            repair_start = len(session.events)
            # One exec keeps the repair and the new module in the same edit burst.
            edit_project(
                session,
                r"""
restore(site);
fs.mkdirSync('src/acme/site/components');
save(added, 'package acme.site.components;\nclass Added {}\n');
""",
            )
            _, generation_three = session.wait_for(
                "build-published",
                after=repair_start,
                predicate=lambda value: value["payload"].get("generation") == 3,
            )
            assert generation_three["payload"]["manifestDigest"] != retained["payload"][
                "retainedManifestDigest"
            ]

            rename_start = len(session.events)
            edit_project(session, "fs.renameSync(added, renamed);")
            session.wait_for(
                "build-published",
                after=rename_start,
                predicate=lambda value: value["payload"].get("generation") == 4,
            )
            delete_start = len(session.events)
            edit_project(session, "fs.unlinkSync(renamed);")
            delete_index, _ = session.wait_for(
                "build-published",
                after=delete_start,
                predicate=lambda value: value["payload"].get("generation") == 5,
            )
            session.wait_for(
                "stage-skipped",
                after=delete_index + 1,
                predicate=lambda value: value["stage"] == "watching"
                and value["payload"].get("reason")
                == "published generation has no admitted reload adapter",
            )
            time.sleep(0.3)

            lock_path = ".wphx/project.lock.json"
            before_lock_edit = owned_bytes(project)
            lock_failure_start = len(session.events)
            edit_project(session, "amend(lock, '', ' ');")
            corrupt_index, _ = session.wait_for(
                "change-detected",
                after=lock_failure_start,
                predicate=lambda value: lock_path in value["payload"]["changedPaths"],
            )
            session.wait_for(
                "diagnostic",
                after=corrupt_index + 1,
                predicate=lambda value: value["stage"] == "profile-resolution"
                and value["status"] == "failed"
                and value["payload"]["diagnostic"]["code"] == "WPHX1019"
                and value["payload"]["diagnostic"]["severity"] == "error"
                and value["payload"]["diagnostic"].get("source", {}).get("path") == lock_path,
            )
            assert owned_bytes(project) == before_lock_edit
            time.sleep(0.2)
            lock_repair_start = len(session.events)
            edit_project(session, "restore(lock);")
            restored_index, _ = session.wait_for(
                "change-detected",
                after=lock_repair_start,
                predicate=lambda value: lock_path in value["payload"]["changedPaths"],
            )
            session.wait_for(
                "stage-skipped",
                after=restored_index + 1,
                predicate=lambda value: value["stage"] == "watching",
            )
            assert owned_bytes(project) == before_lock_edit

            restart_start = len(session.events)
            edit_project(session, r"amend(hxml, '', '# compiler identity change\n');")
            _, replacement_server = session.wait_for(
                "compiler-server-ready", after=restart_start
            )
            assert replacement_server["payload"]["serverCompatibilityDigest"] != server_event[
                "payload"
            ]["serverCompatibilityDigest"]
            session.wait_for(
                "diagnostic",
                after=restart_start,
                predicate=lambda value: value["payload"]
                .get("diagnostic", {})
                .get("code")
                == "WPHX3008",
            )
            projection_retained_index, _ = session.wait_for(
                "build-retained", after=restart_start
            )
            assert not any(
                value["event"] == "build-published"
                for value in session.events[
                    restart_start : projection_retained_index + 1
                ]
            )

            projection_repair_start = len(session.events)
            edit_project(session, "restore(hxml);")
            _, restored_server = session.wait_for(
                "compiler-server-ready", after=projection_repair_start
            )
            assert restored_server["payload"]["serverCompatibilityDigest"] == server_event[
                "payload"
            ]["serverCompatibilityDigest"]
            session.wait_for(
                "build-published",
                after=projection_repair_start,
                predicate=lambda value: value["payload"].get("generation") == 6,
            )

            stability_start = len(session.events)
            edit_project(
                session,
                r"""
const source = fs.readFileSync(site);
const snapshot = name => Buffer.concat([source, Buffer.from('\n// SLOW_HAXE ' + name + ' snapshot\n')]);
fs.writeFileSync('../next-site', snapshot('second'), {flag: 'wx'});
save(site, snapshot('first'));
""",
            )
            session.wait_for("rebuild-scheduled", after=stability_start)
            session.wait_for(
                "diagnostic",
                after=stability_start,
                predicate=lambda value: value["payload"]
                .get("diagnostic", {})
                .get("code")
                == "WPHX2200",
            )
            stability_retained_index, _ = session.wait_for(
                "build-retained", after=stability_start
            )
            assert not any(
                value["event"] == "build-published"
                for value in session.events[stability_start : stability_retained_index + 1]
            )
            _, final_generation = session.wait_for(
                "build-published",
                after=stability_retained_index + 1,
                predicate=lambda value: value["payload"].get("generation") == 7,
                timeout=30,
            )
            final_owned = owned_bytes(project)
            assert final_generation["payload"]["manifestDigest"] == json.loads(
                final_owned["build/nextjs/_GeneratedFiles.json"]
            )["manifestDigest"]

            session.stop()
            session.wait_for("command-completed", timeout=2)
            validate_event_stream(session.events)
            assert not (project / ".wphx/runtime/compiler-server.json").exists()
            assert all("/evidence/" not in line for line in session.stdout_lines)
            assert all(str(evidence) not in line for line in session.stdout_lines)
            assert not session.stderr_lines

            compiler_trace = [
                json.loads(line)
                for line in (evidence / "compiler-events.jsonl").read_text().splitlines()
            ]
            starts = [value for value in compiler_trace if value["event"] == "started"]
            stops = [value for value in compiler_trace if value["event"] == "stopped"]
            assert len(starts) >= 2
            assert len(stops) == len(starts)
            assert {value["port"] for value in starts} == {
                value["port"] for value in stops
            }

            clean = evidence / "clean"
            shutil.copytree(project, clean)
            for generated_root in (clean / "build", clean / "dist"):
                if generated_root.exists():
                    shutil.rmtree(generated_root)
            runtime_root = clean / ".wphx/runtime"
            if runtime_root.exists():
                shutil.rmtree(runtime_root)
            run_bounded(runtime, evidence, "clean")
            assert owned_bytes(clean) == final_owned

            check_typing_save(runtime, evidence)
            service_cases = run_service_cases(runtime, evidence, browser_tooling)

            return {
                "schema": "wordpress-hx.sdk044-production-summary.v1",
                "compilerStarts": len(starts),
                "publishedGenerations": 7,
                "finalManifestDigest": final_generation["payload"]["manifestDigest"],
                "finalFingerprint": json.loads(
                    final_owned["build/nextjs/.wphx/effective-inputs.json"]
                )["fingerprint"],
                "nodeImage": NODE_IMAGE,
                "outcome": "passed",
                "serviceCases": service_cases,
            }
        finally:
            session.force_cleanup()


def main() -> None:
    if len(sys.argv) == 3 and sys.argv[1] in {
        "--local-process-tree",
        "--windows-process-tree",
    }:
        service_probe = sys.argv[1] == "--windows-process-tree"
        temporary_parent = Path(tempfile.gettempdir()).resolve()
        with tempfile.TemporaryDirectory(
            prefix="wordpresshx-sdk044-process-tree-", dir=temporary_parent
        ) as raw:
            summary = run_process_tree_service_case(
                Path(sys.argv[2]),
                Path(raw),
                local=True,
                service_probe=service_probe,
            )
            rapid_summary = run_rapid_leader_service_case(
                Path(sys.argv[2]),
                Path(raw),
                local=True,
                service_probe=service_probe,
            )
            abrupt_summary = run_abrupt_supervisor_exit_case(
                Path(sys.argv[2]),
                Path(raw),
                service_probe=service_probe,
            )
            summary = {
                "abruptSupervisorExit": abrupt_summary,
                "normal": summary,
                "rapidLeader": rapid_summary,
            }
        print(json.dumps(summary, sort_keys=True, separators=(",", ":")))
        return
    if len(sys.argv) != 3:
        raise SystemExit(
            "usage: test-production.py <compiled-runtime-root> <browser-tooling-root>\n"
            "   or: test-production.py --local-process-tree <compiled-runtime-root>\n"
            "   or: test-production.py --windows-process-tree <compiled-runtime-root>"
        )
    summary = run(Path(sys.argv[1]), Path(sys.argv[2]))
    print(json.dumps(summary, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
