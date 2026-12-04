const assert = require("node:assert/strict");
const fs = require("node:fs");
const ts = require("typescript");
const Module = require("node:module");

// The integration is exercised without sending credentials or requests to a provider.
const filename = require.resolve("../src/app/api/plan-prueba/route.ts");
const compiled = new Module(filename);
let confirmed = 0;
const order = {reference:"test-reference",provider_id:"sub1",amount:1200,checkout_url:"https://www.mercadopago.com.ar/test"};
const db = {
    auth:{getUser:async token=>({data:{user:token==="signed-in"?{id:"account",email:"player@example.test"}:null}})},
    rpc:async(name,args)=>{
        if(name==="confirm_test_period") {
            assert.equal(args.payment,"123");
            confirmed++;
            return {data:null};
        }
        assert.equal(args.account,"account");
        return {data:order};
    }
};
compiled.require = id => id==="@supabase/supabase-js" ? {createClient:()=>db} :
    require("../src/platform/public-config.json");
compiled._compile(ts.transpileModule(fs.readFileSync(filename,"utf8"),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,esModuleInterop:true}
}).outputText,filename);
const {GET,POST} = compiled.exports;
async function test() {
    Object.assign(process.env,{MP_TEST_ACCESS_TOKEN:"TEST-fake",JUNTA11_TEST_SUPABASE_URL:"https://testproject.supabase.co",
        JUNTA11_TEST_SERVICE_ROLE_KEY:"fake",JUNTA11_TEST_PRICE_ARS:"1200",JUNTA11_TEST_CHECKOUT_ORIGIN:"https://preview.example.test",
        VERCEL_ENV:"production"});
    assert.equal((await GET().json()).enabled,false);
    process.env.VERCEL_ENV="preview";
    const call=(action,token="signed-in")=>POST(new Request("https://preview.example.test/api/plan-prueba?action="+action,
        {method:"POST",headers:{Authorization:"Bearer "+token}}));
    assert.equal((await call("verify","invalid")).status,401);
    assert.equal((await (await call("checkout")).json()).url,order.checkout_url);
    let payment={id:123,status:"approved",transaction_amount:1200,currency_id:"ARS",live_mode:true,transaction_amount_refunded:0,date_approved:"2026-12-04T14:00:00Z"};
    global.fetch=async url=>Response.json(url.includes("authorized_payments")?
        {results:[{preapproval_id:"sub1",payment:{id:123,status:"approved"}}]}:payment);
    await call("verify"); assert.equal(confirmed,0);
    payment.live_mode=false; payment.transaction_amount=10;
    await call("verify"); assert.equal(confirmed,0);
    payment.transaction_amount=1200;
    assert.equal((await call("verify")).status,200); assert.equal(confirmed,1);
    console.log("PASS sandbox checkout access, production guard, account binding, live payment rejection and verified test amount");
}
test().catch(error=>{console.error(error);process.exitCode=1;});
