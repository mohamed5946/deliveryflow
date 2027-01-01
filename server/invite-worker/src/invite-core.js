export const INVITE_TTL_MS = 5 * 60 * 1000;
export const MAX_ATTEMPTS = 5;
export const LOCKOUT_MS = 15 * 60 * 1000;

export function generateCode(randomInt = secureRandomInt) {
  return String(randomInt(1000000)).padStart(6, '0');
}

function secureRandomInt(maxExclusive) {
  const limit = Math.floor(0x100000000 / maxExclusive) * maxExclusive;
  const buf = new Uint32Array(1);
  do { crypto.getRandomValues(buf); } while (buf[0] >= limit);
  return buf[0] % maxExclusive;
}

export async function hmacHex(secret, value) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(value));
  return [...new Uint8Array(sig)].map(b => b.toString(16).padStart(2, '0')).join('');
}

export function timingSafeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export class InviteState {
  constructor(data = {}) {
    this.current = data.current || null; // {hash, createdAt, expiresAt, status}
    this.attempts = data.attempts || {}; // keyHash -> {count, lockedUntil, windowStart}
    this.audit = data.audit || [];
  }
  toJSON() { return { current: this.current, attempts: this.attempts, audit: this.audit.slice(-200) }; }
  log(event, at, meta = {}) { this.audit.push({ event, at, ...meta }); this.audit = this.audit.slice(-200); }

  async ensureCurrent(now, pepper, randomInt) {
    if (this.current && this.current.status === 'active' && now < this.current.expiresAt) {
      return { created: false, code: null, expiresAt: this.current.expiresAt, status: 'active' };
    }
    if (this.current && this.current.status === 'active' && now >= this.current.expiresAt) {
      this.current.status = 'expired'; this.log('expired', now);
    }
    const code = generateCode(randomInt);
    this.current = { hash: await hmacHex(pepper, code), createdAt: now, expiresAt: now + INVITE_TTL_MS, status: 'active' };
    this.log('generated', now);
    return { created: true, code, expiresAt: this.current.expiresAt, status: 'active' };
  }

  async reset(now, pepper, randomInt) {
    if (this.current?.status === 'active') this.log('revoked', now);
    this.current = null;
    return this.ensureCurrent(now, pepper, randomInt);
  }

  async redeem(now, pepper, code, attemptKey) {
    const keyHash = await hmacHex(pepper, `attempt:${attemptKey || 'unknown'}`);
    const rec = this.attempts[keyHash] || { count: 0, lockedUntil: 0, windowStart: now };
    if (rec.lockedUntil > now) {
      this.attempts[keyHash] = rec;
      return { ok: false, status: 'locked', retryAfterSeconds: Math.ceil((rec.lockedUntil - now) / 1000), attemptsLeft: 0 };
    }
    if (!this.current || this.current.status !== 'active' || now >= this.current.expiresAt) {
      if (this.current?.status === 'active') { this.current.status = 'expired'; this.log('expired', now); }
      return { ok: false, status: 'expired', attemptsLeft: MAX_ATTEMPTS - rec.count };
    }
    const candidate = await hmacHex(pepper, String(code || ''));
    if (timingSafeEqual(candidate, this.current.hash)) {
      this.current.status = 'used'; this.current.usedAt = now;
      delete this.attempts[keyHash];
      this.log('redeemed', now);
      return { ok: true, status: 'redeemed' };
    }
    rec.count += 1;
    if (rec.count >= MAX_ATTEMPTS) { rec.lockedUntil = now + LOCKOUT_MS; rec.count = 0; this.log('locked', now); }
    this.attempts[keyHash] = rec;
    this.log('redeem_failed', now);
    return { ok: false, status: rec.lockedUntil > now ? 'locked' : 'invalid', attemptsLeft: rec.lockedUntil > now ? 0 : MAX_ATTEMPTS - rec.count, retryAfterSeconds: rec.lockedUntil > now ? Math.ceil((rec.lockedUntil - now) / 1000) : undefined };
  }

  status(now) {
    if (!this.current) return { status: 'none', expiresAt: null, secondsLeft: 0 };
    const expired = this.current.status === 'active' && now >= this.current.expiresAt;
    return { status: expired ? 'expired' : this.current.status, expiresAt: this.current.expiresAt, secondsLeft: Math.max(0, Math.ceil((this.current.expiresAt - now) / 1000)) };
  }
}
