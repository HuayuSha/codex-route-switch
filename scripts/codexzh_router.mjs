#!/opt/homebrew/bin/node
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Readable } from 'node:stream';

const home = os.homedir();
const codexHome = process.env.CODEX_HOME || path.join(home, '.codex');
const routerConfigPath = process.env.CODEXZH_ROUTER_CONFIG || path.join(codexHome, 'etc', 'codexzh-router.json');
const statePath = process.env.CODEXZH_ROUTER_STATE || path.join(codexHome, 'tmp', 'codexzh-router-state.json');
const authPath = process.env.CODEXZH_ROUTER_AUTH || path.join(codexHome, 'auth.json');
const logPath = process.env.CODEXZH_ROUTER_LOG || path.join(codexHome, 'log', 'codexzh-router.log');

function ensureDir(filePath) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
}

function readJSON(filePath, fallback = null) {
  try {
    return JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch {
    return fallback;
  }
}

function writeJSON(filePath, value) {
  ensureDir(filePath);
  fs.writeFileSync(filePath, JSON.stringify(value, null, 2));
}

function log(message, extra = undefined) {
  ensureDir(logPath);
  const line = `[${new Date().toISOString()}] ${message}${extra ? ` ${JSON.stringify(extra)}` : ''}\n`;
  fs.appendFileSync(logPath, line);
}

function localDateString() {
  const now = new Date();
  const yyyy = now.getFullYear();
  const mm = String(now.getMonth() + 1).padStart(2, '0');
  const dd = String(now.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
}

function legacyToModern(config) {
  return {
    version: 2,
    providerName: 'codexzh',
    localBaseUrl: 'http://127.0.0.1:8787/v1',
    selectedRoute: config.preferredRoute || 'codexzh',
    resetRoute: 'codexzh',
    dailyReset: { hour: 0, minute: 0 },
    insufficientPatterns: config.insufficientPatterns || ['insufficient', '余额', 'quota', 'credit', 'billing', 'balance', '额度'],
    fallbackOrder: ['codexzh', '4399ai', 'codex_shared'],
    routes: {
      codexzh: {
        label: 'codexzh',
        baseUrl: config.upstreamBaseUrl || 'https://api.codexzh.com/v1',
        apiKey: config.primaryApiKey || ''
      },
      '4399ai': {
        label: '4399ai',
        baseUrl: config.extraBaseUrl || 'https://api.4399ai.cn/v1',
        apiKey: config.extraApiKey || ''
      },
      codex_shared: {
        label: 'codex_shared',
        baseUrl: config.backupBaseUrl || config.upstreamBaseUrl || 'https://api.codexzh.com/v1',
        apiKey: config.backupApiKey || ''
      }
    }
  };
}

function normalizeModernConfig(config) {
  if (config?.routes) {
    return {
      version: config.version || 2,
      providerName: config.providerName || 'codexzh',
      localBaseUrl: config.localBaseUrl || 'http://127.0.0.1:8787/v1',
      selectedRoute: config.selectedRoute || 'codexzh',
      resetRoute: config.resetRoute || 'codexzh',
      dailyReset: {
        hour: config.dailyReset?.hour ?? 0,
        minute: config.dailyReset?.minute ?? 0,
      },
      insufficientPatterns: config.insufficientPatterns || ['insufficient', '余额', 'quota', 'credit', 'billing', 'balance', '额度'],
      fallbackOrder: Array.isArray(config.fallbackOrder) && config.fallbackOrder.length ? config.fallbackOrder : Object.keys(config.routes),
      routes: config.routes,
      listenHost: config.listenHost || '127.0.0.1',
      listenPort: config.listenPort || 8787,
    };
  }
  return {
    ...legacyToModern(config || {}),
    listenHost: config?.listenHost || '127.0.0.1',
    listenPort: config?.listenPort || 8787,
  };
}

function loadRouterConfig() {
  const raw = readJSON(routerConfigPath);
  if (!raw) throw new Error(`Missing router config: ${routerConfigPath}`);
  return normalizeModernConfig(raw);
}

function saveRouterConfig(config, overrides = {}) {
  const mergedRoutes = overrides.routes || config.routes || {};
  // 保护：routes 为空时拒绝写入，防止损坏配置文件
  if (!mergedRoutes || Object.keys(mergedRoutes).length === 0) {
    log('saveRouterConfig skipped: routes is empty, refusing to overwrite config');
    return;
  }
  const next = {
    version: 2,
    providerName: overrides.providerName || config.providerName || 'codexzh',
    localBaseUrl: overrides.localBaseUrl || config.localBaseUrl || 'http://127.0.0.1:8787/v1',
    selectedRoute: overrides.selectedRoute || config.selectedRoute || 'codexzh',
    resetRoute: overrides.resetRoute || config.resetRoute || 'codexzh',
    dailyReset: overrides.dailyReset || config.dailyReset || { hour: 0, minute: 0 },
    insufficientPatterns: overrides.insufficientPatterns || config.insufficientPatterns || ['insufficient', '余额', 'quota', 'credit', 'billing', 'balance', '额度'],
    fallbackOrder: overrides.fallbackOrder || config.fallbackOrder || ['codexzh', '4399ai', 'codex_shared'],
    routes: mergedRoutes,
    listenHost: overrides.listenHost || config.listenHost || '127.0.0.1',
    listenPort: overrides.listenPort || config.listenPort || 8787,
  };
  writeJSON(routerConfigPath, next);
}

function writeActiveAuth(key) {
  writeJSON(authPath, { OPENAI_API_KEY: key });
}

function buildRoutes(config) {
  const order = config.fallbackOrder || [];
  const routes = [];
  for (const routeId of order) {
    const route = config.routes?.[routeId];
    if (route?.apiKey && route?.baseUrl) {
      routes.push({ id: routeId, label: route.label || routeId, baseUrl: route.baseUrl, apiKey: route.apiKey });
    }
  }
  return routes;
}

function routeById(config, routeId) {
  return buildRoutes(config).find((route) => route.id === routeId) || buildRoutes(config)[0] || null;
}

function normalizeState(config, forceResetRoute = false) {
  const today = localDateString();
  let state = readJSON(statePath, null);
  const preferred = forceResetRoute ? (config.resetRoute || 'codexzh') : (config.selectedRoute || 'codexzh');
  const preferredRoute = routeById(config, preferred);
  const shouldReset = !state || forceResetRoute || state.lastResetDate !== today || !routeById(config, state.active) || state.active !== preferredRoute?.id;
  if (shouldReset) {
    state = {
      active: preferredRoute?.id || 'codexzh',
      lastResetDate: today,
      switchedAt: forceResetRoute ? null : new Date().toISOString()
    };
    writeJSON(statePath, state);
    if (preferredRoute?.apiKey) writeActiveAuth(preferredRoute.apiKey);
    saveRouterConfig(config, { selectedRoute: state.active });
    log('State normalized', { date: today, active: state.active, forced: forceResetRoute });
  }
  return state;
}

function setActiveRoute(route, config) {
  const next = {
    active: route.id,
    lastResetDate: localDateString(),
    switchedAt: new Date().toISOString()
  };
  writeJSON(statePath, next);
  if (route.apiKey) writeActiveAuth(route.apiKey);
  saveRouterConfig(config, { selectedRoute: route.id });
  log('Switched active route', { route: route.id, baseUrl: route.baseUrl });
  return next;
}

function nextFallbackRoute(config, currentId) {
  const routes = buildRoutes(config);
  const idx = routes.findIndex((route) => route.id === currentId);
  if (idx === -1) return null;
  return routes[idx + 1] || null;
}

function isInsufficientBalance(status, text, patterns) {
  if (status < 400) return false;
  const lowered = (text || '').toLowerCase();
  return patterns.some((pattern) => lowered.includes(String(pattern).toLowerCase()));
}

function sanitizeHeaders(headers) {
  const next = { ...headers };
  delete next.host;
  delete next['content-length'];
  return next;
}

async function forward(req, bodyBuffer, route) {
  const url = new URL(req.url || '/', route.baseUrl).toString();
  const headers = sanitizeHeaders(req.headers);
  headers.authorization = `Bearer ${route.apiKey}`;
  return fetch(url, {
    method: req.method,
    headers,
    body: bodyBuffer.length ? bodyBuffer : undefined,
    redirect: 'manual',
    duplex: 'half'
  });
}

async function send(res, upstream, bodyText = null) {
  const headers = Object.fromEntries(upstream.headers.entries());
  res.writeHead(upstream.status, headers);
  if (bodyText !== null) {
    res.end(bodyText);
    return;
  }
  if (!upstream.body) {
    res.end();
    return;
  }
  Readable.fromWeb(upstream.body).pipe(res);
}

async function handle(req, res) {
  const config = loadRouterConfig();
  normalizeState(config);
  const state = readJSON(statePath, null) || { active: config.selectedRoute || 'codexzh' };
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const bodyBuffer = Buffer.concat(chunks);

  try {
    let route = routeById(config, state.active) || routeById(config, config.selectedRoute);
    if (!route) {
      log('No valid route found', { active: state.active, selectedRoute: config.selectedRoute, availableRoutes: Object.keys(config.routes || {}) });
      res.writeHead(503, { 'content-type': 'application/json' });
      res.end(JSON.stringify({ error: 'no_route', detail: 'No valid route with apiKey and baseUrl configured' }));
      return;
    }
    let upstream = await forward(req, bodyBuffer, route);
    const contentType = upstream.headers.get('content-type') || '';

    if (upstream.status >= 400 && contentType.includes('application/json')) {
      const text = await upstream.text();
      if (isInsufficientBalance(upstream.status, text, config.insufficientPatterns)) {
        const nextRoute = nextFallbackRoute(config, route.id);
        if (nextRoute) {
          setActiveRoute(nextRoute, config);
          upstream = await forward(req, bodyBuffer, nextRoute);
          await send(res, upstream);
          return;
        }
      }
      await send(res, upstream, text);
      return;
    }

    await send(res, upstream);
  } catch (error) {
    log('Proxy request failed', { message: String(error.message || error) });
    res.writeHead(502, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: 'proxy_failed', detail: String(error.message || error) }));
  }
}

if (process.argv.includes('--reset-primary')) {
  const config = loadRouterConfig();
  normalizeState(config, true);
  process.exit(0);
}

const config = loadRouterConfig();
saveRouterConfig(config);
normalizeState(config);
http.createServer((req, res) => {
  handle(req, res);
}).listen(config.listenPort, config.listenHost, () => {
  log('Router started', { host: config.listenHost, port: config.listenPort, selectedRoute: loadRouterConfig().selectedRoute, fallbackOrder: loadRouterConfig().fallbackOrder });
});
