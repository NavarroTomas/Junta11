"use client";
import {useEffect, useState} from "react";
import {platformClient} from "@/lib/platform/client";
import s from "./platform.module.css";

export default function AccountPlan() {
    const [plan,setPlan] = useState<{owned_leagues:number; league_limit:number}>();
    const [failed,setFailed] = useState(false);
    const [price,setPrice] = useState<number>();
    const [checkout,setCheckout] = useState(""), [feedback,setFeedback] = useState(""), [busy,setBusy] = useState(false);
    const [revision,setRevision] = useState(0);
    useEffect(() => {
        let active = true;
        async function refresh() {
            try {
                const {data,error} = await platformClient().rpc("my_account_plan");
                if (!active) return;
                if (error) throw error;
                setPlan(data);
                setFailed(false);
            } catch { if (active) setFailed(true); }
        }
        void refresh();
        void fetch("/api/plan-prueba",{cache:"no-store"}).then(r=>r.json()).then(data=>{
            if(active && data.enabled) setPrice(data.price);
        }).catch(()=>{});
        window.addEventListener("focus",refresh);
        return () => { active=false; window.removeEventListener("focus",refresh); };
    },[revision]);
    async function billing(action:"checkout"|"verify") {
        setBusy(true); setFeedback("");
        try {
            const {data}=await platformClient().auth.getSession();
            if(!data.session) throw Error("Ingresá nuevamente a la cuenta de prueba.");
            const r=await fetch("/api/plan-prueba?action="+action,{method:"POST",headers:{Authorization:"Bearer "+data.session.access_token}});
            const result=await r.json();
            if(!r.ok) throw Error(result.error);
            if(result.url) setCheckout(result.url);
            setFeedback(result.message ?? "");
            if(action==="verify") setRevision(n=>n+1);
        } catch(e) {setFeedback(e instanceof Error?e.message:"No se pudo consultar el pago.");}
        finally {setBusy(false);}
    }
    return <section className={s.panel} aria-label="Mi plan">
        <h2>Mi plan</h2>
        {failed ? <p>No se pudo consultar el plan de tu cuenta.</p> : plan ? <>
            <p><strong>{plan.league_limit === 5 ? "Junta11 Pro" : "Gratis"}</strong> · {plan.owned_leagues} de {plan.league_limit} ligas propias</p>
            {plan.owned_leagues >= plan.league_limit && <p>Alcanzaste el cupo de creación. Podés seguir administrando tus ligas.</p>}
        </> : <p>Consultando tu plan…</p>}
        {price && plan && <div>
            <p>Suscripción de prueba · ARS {price} por mes</p>
            {plan.league_limit===1 && (checkout ? <a className={s.outline} target="_blank" rel="noopener noreferrer" href={checkout}>Abrir Mercado Pago de prueba</a> :
                <button disabled={busy} className={s.outline} onClick={()=>billing("checkout")}>Preparar suscripción de prueba</button>)}
            <button disabled={busy} className={s.textButton} onClick={()=>billing("verify")}>Verificar pago</button>
            <p role="status">{feedback}</p>
        </div>}
    </section>;
}
