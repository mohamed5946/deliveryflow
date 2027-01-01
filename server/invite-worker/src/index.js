import { InviteState, timingSafeEqual } from './invite-core.js';

function json(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}

function bearer(request) {
  const auth = request.headers.get('authorization') || '';
  return auth.startsWith('Bearer ') ? auth.slice(7) : '';
}
function isAdmin(request, env) {
  return Boolean(env.OWNER_API_KEY) && timingSafeEqual(bearer(request), env.OWNER_API_KEY);
}

export class InviteStore {
  constructor(state, env) { this.state = state; this.env = env; }
  async load() {
    if (!this.data) this.data = new InviteState(await this.state.storage.get('invite') || {});
    return this.data;
  }
  async save() { await this.state.storage.put('invite', this.data.toJSON()); }
  async fetch(request) {
    const url = new URL(request.url);
    const now = Date.now();
    const pepper = this.env.INVITE_PEPPER;
    if (!pepper) return json({ ok: false, status: 'server_not_configured' }, 500);
    const data = await this.load();

    if (url.pathname === '/enroll' && request.method === 'POST') {
      // One-device enrollment, only inside the short window opened at
      // deploy time (ENROLLMENT_OPEN_UNTIL, epoch ms). After the first
      // device enrolls this always refuses; reset needs the admin key.
      const openUntil = Number(this.env.ENROLLMENT_OPEN_UNTIL || 0);
      if (!openUntil || now > openUntil) return json({ ok: false, status: 'enrollment_closed' }, 403);
      let body = {};
      try { body = await request.json(); } catch { return json({ ok: false, status: 'invalid' }, 400); }
      const secretHash = String(body.secretHash || '').toLowerCase();
      if (!/^[0-9a-f]{64}$/.test(secretHash)) return json({ ok: false, status: 'invalid' }, 400);
      const result = await data.enrollOwner(now, secretHash);
      await this.save();
      return json(result, result.ok ? 200 : 409);
    }
    if (url.pathname === '/reset-device' && request.method === 'POST') {
      if (!isAdmin(request, this.env)) return json({ ok: false, status: 'unauthorized' }, 401);
      const result = data.resetOwnerDevice(now);
      await this.save();
      return json(result);
    }

    const owner = isAdmin(request, this.env) || await data.isOwnerDevice(bearer(request));
    if (url.pathname === '/current' && request.method === 'GET') {
      if (!owner) return json({ ok: false, status: 'unauthorized' }, 401);
      const result = await data.ensureCurrent(now, pepper);
      await this.save();
      return json({ ok: true, ...result, ttlSeconds: 300, secondsLeft: Math.max(0, Math.ceil((result.expiresAt - now) / 1000)) });
    }
    if (url.pathname === '/reset' && request.method === 'POST') {
      if (!owner) return json({ ok: false, status: 'unauthorized' }, 401);
      const result = await data.reset(now, pepper);
      await this.save();
      return json({ ok: true, ...result, ttlSeconds: 300, secondsLeft: 300 });
    }
    if (url.pathname === '/status' && request.method === 'GET') {
      if (!owner) return json({ ok: false, status: 'unauthorized' }, 401);
      return json({ ok: true, ...data.status(now) });
    }
    if (url.pathname === '/redeem' && request.method === 'POST') {
      let body = {};
      try { body = await request.json(); } catch { return json({ ok: false, status: 'invalid' }, 400); }
      const code = String(body.code || '').trim();
      if (!/^\d{6}$/.test(code)) return json({ ok: false, status: 'invalid', attemptsLeft: 5 }, 400);
      const attemptKey = body.deviceId || request.headers.get('cf-connecting-ip') || 'unknown';
      const result = await data.redeem(now, pepper, code, attemptKey);
      await this.save();
      return json(result, result.ok ? 200 : result.status === 'locked' ? 429 : 401);
    }
    return json({ ok: false, status: 'not_found' }, 404);
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/health') return json({ ok: true, service: 'deliveryflow-invite', version: 'trial-2' });
    const routes = {
      '/v1/invite/current': '/current',
      '/v1/invite/reset': '/reset',
      '/v1/invite/status': '/status',
      '/v1/invite/redeem': '/redeem',
      '/v1/owner/enroll': '/enroll',
      '/v1/owner/reset-device': '/reset-device',
    };
    const target = routes[url.pathname];
    if (!target) return json({ ok: false, status: 'not_found' }, 404);
    const id = env.INVITE_STORE.idFromName('deliveryflow-invite-v1');
    const stub = env.INVITE_STORE.get(id);
    return stub.fetch(new Request(new URL(target, url.origin), request));
  }
};
