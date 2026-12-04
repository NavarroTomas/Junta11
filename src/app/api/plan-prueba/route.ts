import {createClient} from "@supabase/supabase-js";
import production from "@/platform/public-config.json";

function configuration() {
    const token=process.env.MP_TEST_ACCESS_TOKEN;
    const url=process.env.JUNTA11_TEST_SUPABASE_URL;
    const key=process.env.JUNTA11_TEST_SERVICE_ROLE_KEY;
    const origin=process.env.JUNTA11_TEST_CHECKOUT_ORIGIN;
    const price=Number(process.env.JUNTA11_TEST_PRICE_ARS);
    if (process.env.VERCEL_ENV==="production" || process.env.JUNTA11_ENV==="production" ||
        !token?.startsWith("TEST-") || !url || url===production.NEXT_PUBLIC_SUPABASE_URL ||
        !/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(url) || !key || !origin ||
        !/^https:\/\/[a-z0-9.-]+$/i.test(origin) || !Number.isSafeInteger(price) || price<=0) return null;
    return {token,url,key,origin,price};
}

const reply=(body:object,status=200)=>Response.json(body,{status,headers:{"Cache-Control":"private, no-store"}});
export function GET() {
    const config=configuration();
    return reply({enabled:!!config,price:config?.price});
}

type Subscription={id:string; external_reference:string; init_point:string; auto_recurring:{currency_id:string;transaction_amount:number}};
type Invoice={preapproval_id:string; payment?:{id:number;status:string}};
class ProviderError extends Error {
    constructor(readonly status:number) {super("provider");}
}
type Payment={id:number;live_mode:boolean;status:string;currency_id:string;transaction_amount:number;date_approved:string;transaction_amount_refunded:number};
export async function POST(request:Request) {
    const config=configuration();
    if (!config) return reply({error:"El cobro de prueba está deshabilitado."},503);
    const bearer=request.headers.get("authorization")?.match(/^Bearer (.+)$/i)?.[1];
    if (!bearer) return reply({error:"Ingresá a tu cuenta de prueba."},401);
    const db=createClient(config.url,config.key,{auth:{persistSession:false,autoRefreshToken:false}});
    const {data:{user},error:authError}=await db.auth.getUser(bearer);
    if (authError || !user?.email) return reply({error:"La sesión de prueba venció."},401);
    const action=new URL(request.url).searchParams.get("action");
    if (action!=="checkout" && action!=="verify") return reply({error:"Acción desconocida."},400);
    async function mp<T>(path:string,body?:object):Promise<T> {
        const r=await fetch("https://api.mercadopago.com"+path,{method:body?"POST":"GET",cache:"no-store",
            headers:{Authorization:"Bearer "+config!.token,"Content-Type":"application/json"},
            signal:AbortSignal.timeout(12000),body:body?JSON.stringify(body):undefined});
        if(!r.ok) throw new ProviderError(r.status);
        return r.json();
    }
    try {
        const result=action==="checkout" ? await db.rpc("reserve_test_checkout",{account:user.id,price:config.price})
            : await db.rpc("get_test_checkout",{account:user.id});
        if(result.error) throw result.error;
        const order=result.data;
        if(!order) return reply({message:"Todavía no iniciaste una suscripción de prueba."});
        let id=order.provider_id, link=order.checkout_url;
        if(!id) {
            let subscription:Subscription|undefined;
            if(order.fresh) {
                try { subscription=await mp<Subscription>("/preapproval",{reason:"Junta11 Pro (prueba)",external_reference:order.reference,
                    payer_email:user.email,auto_recurring:{frequency:1,frequency_type:"months",transaction_amount:Number(order.amount),currency_id:"ARS"},
                    back_url:config.origin+"/mis-ligas",status:"pending"}); }
                catch(e) {
                    if(e instanceof ProviderError && [400,401,403,422].includes(e.status))
                        await db.rpc("release_rejected_test_checkout",{ref:order.reference});
                    throw e;
                }
            } else {
                const matches=await mp<{results:Subscription[]}>("/preapproval/search?external_reference="+encodeURIComponent(order.reference));
                subscription=matches.results.find(s=>s.external_reference===order.reference);
            }
            if(!subscription) return reply({message:"Todavía no se confirmó la creación del enlace. Volvé a consultar."},202);
            const target=new URL(subscription.init_point);
            if(subscription.external_reference!==order.reference || target.protocol!=="https:" ||
                !/(^|\.)mercadopago\.com(\.ar)?$/.test(target.hostname)) throw Error("checkout");
            id=subscription.id; link=target.href;
            const saved=await db.rpc("link_test_checkout",{ref:order.reference,subscription:id,checkout:link});
            if(saved.error) throw saved.error;
        }
        if(action==="checkout") return reply({url:link});
        const invoices=await mp<{results:Invoice[]}>("/authorized_payments/search?preapproval_id="+encodeURIComponent(id)+"&sort=date_created:desc&limit=50");
        for(const invoice of invoices.results) {
            if(invoice.preapproval_id!==id || !invoice.payment?.id) continue;
            const p=await mp<Payment>("/v1/payments/"+encodeURIComponent(invoice.payment.id));
            if(String(p.id)!==String(invoice.payment.id) || p.live_mode!==false || p.currency_id!=="ARS" ||
                Number(p.transaction_amount)!==Number(order.amount)) continue;
            if(p.transaction_amount_refunded>0 || ["refunded","charged_back","cancelled"].includes(p.status)) {
                const revoked=await db.rpc("revoke_test_period",{ref:order.reference,payment:String(p.id)});
                if(revoked.error) throw revoked.error;
                continue;
            }
            if(p.status!=="approved" || !p.date_approved || p.transaction_amount_refunded!==0) continue;
            const recorded=await db.rpc("confirm_test_period",{ref:order.reference,subscription:id,payment:String(p.id),
                paid_at:p.date_approved,paid_amount:p.transaction_amount});
            if(recorded.error) throw recorded.error;
        }
        return reply({message:"Estado consultado en Mercado Pago. El plan refleja los períodos aprobados."});
    } catch {return reply({error:"No se pudo confirmar la operación de prueba. Volvé a consultar antes de iniciar otra suscripción."},502);}
}
