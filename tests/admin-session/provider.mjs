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
// Keep both authenticated clients open across the owner's revocation.
const second = createClient(origin, process.env.LOCAL_ANON_KEY, {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
});
const adminEmail = 'admin-' + randomUUID() + '@example.test';
const adminAccount = success(await second.auth.signUp({email:adminEmail,password:randomBytes(24).toString('hex')}));
const adminId = adminAccount.user.id;
assert.match(adminId, /^[0-9a-f-]{36}$/);
execFileSync('psql',['-X','-q','-v','ON_ERROR_STOP=1','-h','127.0.0.1','-p','54322','-U','postgres','-d','postgres'],{
  env:{...process.env,PGPASSWORD:'postgres'},
  input:`insert into public.league_members values ('${leagueId}','${adminId}','admin');
    create table public.qa_match (league_id uuid primary key, venue text not null);
    insert into public.qa_match values ('${leagueId}', 'Cancha 1');
    alter table public.qa_match enable row level security;
    grant select,update(venue) on public.qa_match to authenticated;
    create policy managers on public.qa_match for all to authenticated
      using (private.is_league_admin(league_id)) with check (private.is_league_admin(league_id));
    notify pgrst, 'reload schema';`,
});
const secondFactor = success(await second.auth.mfa.enroll({factorType:'totp',issuer:'Junta11 QA'}));
success(await second.auth.mfa.challengeAndVerify({factorId:secondFactor.id,code:sixDigits(secondFactor.totp.secret)}));
assert.equal(success(await second.rpc('touch_admin_session')),true);
const editVenue = (actor,venue) => actor.from('qa_match').update({venue}).eq('league_id',leagueId).select('venue');
const readVenue = actor => actor.from('qa_match').select('venue').eq('league_id',leagueId);
for (let n=0;n<20;n++) {
  const check=await readVenue(client);
  if (!check.error) break;
  if (check.error.code!=='PGRST205' || n===19) success(check);
  await new Promise(resolve=>setTimeout(resolve,250));
}
assert.deepEqual(success(await editVenue(second,'Cancha 2')),[{venue:'Cancha 2'}]);
success(await client.rpc('remove_league_admin',{p_league_id:leagueId,p_email:adminEmail}));
assert.deepEqual(success(await readVenue(second)),[]);
assert.deepEqual(success(await editVenue(second,'Cambio revocado')),[]);
assert.deepEqual(success(await readVenue(client)),[{venue:'Cancha 2'}]);
assert.deepEqual(success(await editVenue(client,'Cancha 3')),[{venue:'Cancha 3'}]);
success(await second.auth.signOut({scope:'local'}));
console.log('PASS revocation with two live MFA sessions and retained owner access');

success(await auth.signOut({scope:'local'}));
success(await auth.signInWithPassword({email,password}));
const assurance = success(await auth.mfa.getAuthenticatorAssuranceLevel());
assert.equal(assurance.currentLevel,'aal1');
assert.equal(assurance.nextLevel,'aal2');
assert.equal(await touch(),false);
assert.deepEqual(await members(),[]);
console.log('PASS real TOTP enroll/verify, PostgREST membership, logout and second login');

success(await auth.signOut({scope:'local'}));
const recovering = createClient(origin, process.env.LOCAL_ANON_KEY, {
  auth: { flowType:'pkce', persistSession:false, autoRefreshToken:false, detectSessionInUrl:false },
});
const callback = 'ar.junta11.app://auth/callback';
success(await recovering.auth.resetPasswordForEmail(email,{redirectTo:callback}));

async function recoveryLink() {
  const mailbox = 'http://127.0.0.1:54324/api/v1';
  for (let n=0; n<20; n++) {
    const list = await (await fetch(mailbox + '/messages')).json();
    const mail = list.messages.find(m => m.To.some(t => t.Address === email));
    if (mail) {
      const message = await (await fetch(mailbox + '/message/' + encodeURIComponent(mail.ID))).json();
      const href = message.HTML.match(/href="([^"]+)"/i)?.[1];
      assert.ok(href, 'Missing recovery link in test inbox');
      const url = new URL(href.replaceAll('&amp;','&'));
      assert.equal(url.origin,origin);
      assert.equal(url.pathname,'/auth/v1/verify');
      return url;
    }
    await new Promise(resolve => setTimeout(resolve,500));
  }
  throw new Error('Recovery email did not arrive in the local test inbox');
}
const confirmation = await fetch(await recoveryLink(),{redirect:'manual'});
assert.equal(confirmation.status,303);
const target = new URL(confirmation.headers.get('location'));
assert.equal(target.protocol+'//'+target.host+target.pathname,callback);
const code = target.searchParams.get('code');
assert.ok(code,'Missing PKCE callback code');
success(await recovering.auth.exchangeCodeForSession(code));
assert.equal(success(await recovering.rpc('touch_admin_session')),false);
assert.deepEqual(success(await recovering.from('league_members').select('league_id')),[]);

// A previously consumed TOTP must not be reused for this new session.
await new Promise(resolve => setTimeout(resolve,31000-Date.now()%30000));
success(await recovering.auth.mfa.challengeAndVerify({factorId,code:sixDigits(enrolled.totp.secret)}));
const changedPassword = randomBytes(24).toString('hex');
success(await recovering.auth.updateUser({password:changedPassword}));
success(await recovering.auth.signOut({scope:'local'}));
success(await recovering.auth.signInWithPassword({email,password:changedPassword}));
assert.equal(success(await recovering.rpc('touch_admin_session')),false);
console.log('PASS delivered recovery email, native PKCE callback, MFA and new password');
