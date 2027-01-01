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

const b64 = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes)));
const unb64 = (text) => Uint8Array.from(atob(text), c => c.charCodeAt(0));

// The active code is stored AES-GCM-encrypted (key derived from the
// server pepper) so the owner app can re-display it after a restart,
// while redeem still compares HMAC hashes. Plaintext never persists.
async function codeKey(pepper) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`code-enc:${pepper}`));
  return crypto.subtle.importKey('raw', digest, 'AES-GCM', false, ['encrypt', 'decrypt']);
}
async function encryptCode(pepper, code) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await codeKey(pepper), new TextEncoder().encode(code));
  return { iv: b64(iv), ct: b64(ct) };
}
async function decryptCode(pepper, enc) {
  if (!enc) return null;
  try {
    const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(enc.iv) }, await codeKey(pepper), unb64(enc.ct));
    return new TextDecoder().decode(pt);
  } catch { return null; }
}

export class InviteState {
  constructor(data = {}) {
    this.current = data.current || null; // {hash, enc, createdAt, expiresAt, status}
    this.attempts = data.attempts || {}; // keyHash -> {count, lockedUntil, windowStart}
    this.audit = data.audit || [];
    this.ownerDevice = data.ownerDevice || null; // {secretHash, enrolledAt}
  }
  toJSON() { return { current: this.current, attempts: this.attempts, audit: this.audit.slice(-200), ownerDevice: this.ownerDevice }; }

  // One-device owner enrollment (TOFU during a short deploy window):
  // the generator app generates a device secret, stores it in Android
  // Keystore, and enrolls its SHA-256 hash here. The secret itself is
  // never stored server-side, in the APK, or in chat/logs.
  async enrollOwner(now, secretHash) {
    if (this.ownerDevice) return { ok: false, status: 'already_enrolled' };
    this.ownerDevice = { secretHash, enrolledAt: now };
    this.log('owner_enrolled', now);
    return { ok: true, status: 'enrolled' };
  }
  async isOwnerDevice(secret) {
    if (!this.ownerDevice || !secret) return false;
    const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(secret));
    const hash = [...new Uint8Array(digest)].map(b => b.toString(16).padStart(2, '0')).join('');
    return timingSafeEqual(hash, this.ownerDevice.secretHash);
  }
  resetOwnerDevice(now) {
    this.ownerDevice = null;
    this.log('owner_device_reset', now);
    return { ok: true, status: 'reset' };
  }
  log(event, at, meta = {}) { this.audit.push({ event, at, ...meta }); this.audit = this.audit.slice(-200); }

  async ensureCurrent(now, pepper, randomInt) {
    if (this.current && this.current.status === 'active' && now < this.current.expiresAt) {
      const code = await decryptCode(pepper, this.current.enc);
      if (code) return { created: false, code, createdAt: this.current.createdAt, expiresAt: this.current.expiresAt, status: 'active' };
      // Legacy hash-only record: cannot re-display, rotate to a fresh code.
      this.current.status = 'expired'; this.log('rotated_unreadable', now);
    }
    if (this.current && this.current.status === 'active' && now >= this.current.expiresAt) {
      this.current.status = 'expired'; this.log('expired', now);
    }
    const code = generateCode(randomInt);
    this.current = { hash: await hmacHex(pepper, code), enc: await encryptCode(pepper, code), createdAt: now, expiresAt: now + INVITE_TTL_MS, status: 'active' };
    this.log('generated', now);
    return { created: true, code, createdAt: now, expiresAt: this.current.expiresAt, status: 'active' };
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
    const candidate = await hmacHex(pepper, String(code || ''));
    if (this.current?.status === 'used' && timingSafeEqual(candidate, this.current.hash)) {
      return { ok: false, status: 'used', attemptsLeft: MAX_ATTEMPTS - rec.count };
    }
    if (!this.current || this.current.status !== 'active' || now >= this.current.expiresAt) {
      if (this.current?.status === 'active') { this.current.status = 'expired'; this.log('expired', now); }
      return { ok: false, status: 'expired', attemptsLeft: MAX_ATTEMPTS - rec.count };
    }
    if (timingSafeEqual(candidate, this.current.hash)) {
      this.current.status = 'used'; this.current.usedAt = now;
      delete this.attempts[keyHash];
      this.log('redeemed', now);
      return { ok: true, status: 'success' };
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
