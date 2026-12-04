const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const ts=require('typescript');
require.extensions['.ts']=(mod,file)=>mod._compile(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,file);
const {restoreDraft,validateDraft,standings}=require('../src/lib/platform/domain.ts');
const {canResumeRegistration,registrationEmailError,normalizeEmail}=require('../src/lib/platform/registration.ts');
const valid={version:1,requestId:'dcd97ade-c9d1-4573-a5ed-e411d8a8b67a',purpose:'friends',mode:'teams',name:'Domingo',description:'',expectedParticipants:8,format:'round_robin',primaryColor:'#216348',secondaryColor:'#dbe99d'};
const draft=restoreDraft(valid,valid),complete={version:1,requestId:draft.requestId,questionsComplete:true};
assert.equal(canResumeRegistration('/registro',false,draft,complete),false,'A cached complete draft must not skip questions on register');
assert.equal(canResumeRegistration('/registro',true,draft,complete),false,'New league registrations also start with questions');
assert.equal(canResumeRegistration('/crear-liga',false,draft,complete),false,'An email callback without a session cannot bypass questions');
assert.equal(canResumeRegistration('/crear-liga',true,draft,null),false,'Legacy complete drafts cannot imply completed questions');
assert.equal(canResumeRegistration('/crear-liga',true,draft,{...complete,requestId:'other'}),false,'Progress belongs to its draft');
assert.equal(canResumeRegistration('/crear-liga',true,{...draft,name:''},complete),false,'Invalid drafts never resume at creation');
assert.equal(canResumeRegistration('/crear-liga',true,draft,complete),true,'Confirmed users resume their answered questions');
assert.equal(normalizeEmail('  persona@example.com  '),'persona@example.com');
assert.equal(registrationEmailError('  persona+liga@example.com  '),null);
for(const email of ['','persona','persona@','persona @example.com'])assert.ok(registrationEmailError(email));
const bundle=fs.readFileSync(path.join(__dirname,'../public/junta11/platform.js'),'utf8');
const client=bundle.match(/function platformClient\(\)[\s\S]*?\n\}/)?.[0];
assert.ok(client?.includes(require('../scripts/platform-environment.cjs').platformEnvironment().NEXT_PUBLIC_SUPABASE_URL),'The actual bundled client must use the connected project, not a documentation example');
assert.ok(!client.includes('xyzcompany.supabase.co'));
console.log('Registration regressions passed: old drafts, authenticated resume, email validation and deployed API host');

assert.equal(validateDraft({...valid,expectedParticipants:0}),null,'A league may start without an estimate');
assert.equal(restoreDraft({...valid,expectedParticipants:0},valid).expectedParticipants,0,'Keep the undefined estimate when restoring');
for(const expectedParticipants of [-1,1,1.5,129])assert.ok(validateDraft({...valid,expectedParticipants}));
const roster={league:{points_win:3,points_draw:1,points_loss:0},teams:[{id:'a',name:'A',is_active:true},{id:'b',name:'B',is_active:false}],matches:[]};
assert.equal(standings(roster).length,1,'Withdrawn teams without results leave the standings');
assert.equal(standings({...roster,matches:[{status:'completed',home_team_id:'a',away_team_id:'b',home_score:2,away_score:1}]}).length,2,'Withdrawn teams keep completed results');
console.log('Incremental setup regressions passed');

const {validNewPassword} = require('../src/lib/platform/password.ts');
for (const value of ['Abcdefg!', 'Ábcdefg!', 'ABCDEFG!']) assert.ok(validNewPassword(value));
for (const value of ['Abcdef!', 'abcdefg!', 'Abcdef12', 'Abcdefg ']) assert.ok(!validNewPassword(value));

const {loginDestination}=require('../src/lib/platform/access.ts');
assert.equal(loginDestination(null),'/mis-ligas');
assert.equal(loginDestination('https://otro.example'),'/mis-ligas');
assert.equal(loginDestination('/crear-liga'),'/crear-liga');
