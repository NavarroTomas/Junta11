import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { createClient } from '@supabase/supabase-js';

// Only the anonymous key of a disposable stack on loopback is accepted by this test.
const origin = 'http://127.0.0.1:54321';
const client = createClient(origin, process.env.LOCAL_ANON_KEY, {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
});
const email = 'owner-' + randomUUID() + '@example.test';
const password = randomBytes(24).toString('hex');
const auth = client.auth;

function success(result) {
  if (result.error) throw new Error(result.error.code || result.error.message);
  return result.data;
}
function sixDigits(secret) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = Array.from(secret.replace(/=+$/,'').toUpperCase(), c => {
    const value = alphabet.indexOf(c);
    assert.ok(value >= 0, 'Invalid test factor format');
    return value.toString(2).padStart(5,'0');
  }).join('');
  const key = Buffer.from(bits.match(/.{8}/g).map(byte => parseInt(byte,2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)));
  const digest = createHmac('sha1',key).update(counter).digest();
  const offset = digest[digest.length-1] & 15;
  return ((digest.readUInt32BE(offset) & 0x7fffffff) % 1000000).toString().padStart(6,'0');
}
const account = success(await auth.signUp({email,password}));
assert.ok(account.session && account.user);
const userId = account.user.id;
assert.match(userId, /^[0-9a-f-]{36}$/);
const leagueId = randomUUID();
// Provision the test membership from the fixture owner, outside the ordinary client.
execFileSync('psql',['-X','-q','-v','ON_ERROR_STOP=1','-h','127.0.0.1','-p','54322','-U','postgres','-d','postgres'],{
  env:{...process.env,PGPASSWORD:'postgres'},
  input:`insert into public.league_members values ('${leagueId}','${userId}','owner')`,
});
const members = async () => success(await client.from('league_members').select('league_id'));
const touch = async () => success(await client.rpc('touch_admin_session'));

assert.equal(await touch(),false);
assert.deepEqual(await members(),[]);
const enrolled = success(await auth.mfa.enroll({factorType:'totp',issuer:'Junta11 QA'}));
const factorId = enrolled.id;
success(await auth.mfa.challengeAndVerify({factorId,code:sixDigits(enrolled.totp.secret)}));
assert.equal(success(await auth.mfa.getAuthenticatorAssuranceLevel()).currentLevel,'aal2');
assert.equal(await touch(),true);
assert.deepEqual(await members(),[{league_id:leagueId}]);
success(await auth.signOut({scope:'local'}));
success(await auth.signInWithPassword({email,password}));
const assurance = success(await auth.mfa.getAuthenticatorAssuranceLevel());
assert.equal(assurance.currentLevel,'aal1');
assert.equal(assurance.nextLevel,'aal2');
assert.equal(await touch(),false);
assert.deepEqual(await members(),[]);
console.log('PASS real TOTP enroll/verify, PostgREST membership, logout and second login');
