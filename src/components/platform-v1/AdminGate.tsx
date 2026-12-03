"use client";
import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";
import { platformClient, messageFor } from "@/lib/platform/client";
import { AuthLayout } from "./Presentation";
import { Loading, Notice } from "./ui";
import v from "./presentation.module.css";

type Stage = "checking" | "guest" | "enroll" | "challenge" | "allowed" | "error";
export default function AdminGate({ children }: { children: ReactNode }) {
  const db = platformClient();
  const [stage, setStage] = useState<Stage>("checking");
  const [factors, setFactors] = useState<{id:string; friendly_name?:string}[]>([]);
  const [factor, setFactor] = useState("");
  const [secret, setSecret] = useState("");
  const [code, setCode] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const generation = useRef(0);
  const submitLock = useRef(false);

  const check = useCallback(async () => {
    const run = ++generation.current;
    const current = () => run === generation.current;
    try {
      setStage("checking");
      setError("");
      const {data, error} = await db.auth.getSession();
      if (error) throw error;
      if (!current()) return;
      if (!data.session) { setStage("guest"); return; }
      const assurance = await db.auth.mfa.getAuthenticatorAssuranceLevel();
      if (assurance.error) throw assurance.error;
      if (assurance.data.currentLevel === "aal2") {
        const lease = await db.rpc("touch_admin_session");
        if (lease.error) throw lease.error;
        if (!current()) return;
        if (!lease.data) {
          await db.auth.signOut({scope:"local"});
          window.location.replace("/login");
          return;
        }
        setSecret(""); setCode(""); setStage("allowed"); return;
      }
      const list = await db.auth.mfa.listFactors();
      if (list.error) throw list.error;
      if (!current()) return;
      const verified = list.data.totp;
      setFactors(verified);
      setFactor(verified[0]?.id ?? "");
      setStage(verified.length ? "challenge" : "enroll");
    } catch (e) {
      if (current()) { setError(messageFor(e)); setStage("error"); }
    }
  }, [db]);

  useEffect(() => {
    let identity: string | null | undefined;
    let timer: number;
    const {data} = db.auth.onAuthStateChange((event, session) => {
      if (identity === session?.user.id && event !== "INITIAL_SESSION" && event !== "MFA_CHALLENGE_VERIFIED") return;
      identity = session?.user.id;
      // Run SDK requests after its auth callback releases the lock.
      window.clearTimeout(timer);
      timer = window.setTimeout(() => void check(), 0);
    });
    return () => { ++generation.current; window.clearTimeout(timer); data.subscription.unsubscribe(); };
  }, [db, check]);

  useEffect(() => {
    if (stage !== "allowed") return;
    let last = Date.now(), active = true;
    async function touch(event: Event) {
      if (!event.isTrusted || Date.now()-last < 30000) return;
      last = Date.now();
      try {
        const result = await db.rpc("touch_admin_session");
        if (result.error) throw result.error;
        if (!result.data && active) await check();
      } catch (e) {
        if (active) { setError(messageFor(e)); setStage("error"); }
      }
    }
    const events = ["pointerdown","keydown","wheel","touchstart"];
    events.forEach(name => window.addEventListener(name, touch, {passive:true}));
    return () => { active = false; events.forEach(name => window.removeEventListener(name, touch)); };
  }, [db, stage, check]);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    if (submitLock.current) return;
    submitLock.current = true; setBusy(true); setError("");
    try {
      if (stage === "enroll") {
        const enrolled = await db.auth.mfa.enroll({factorType:"totp", issuer:"Junta11"});
        if (enrolled.error) throw enrolled.error;
        setSecret(enrolled.data.totp.secret); setFactor(enrolled.data.id); setStage("challenge");
      } else {
        const result = await db.auth.mfa.challengeAndVerify({factorId:factor, code});
        setCode("");
        if (result.error) throw result.error;
        setSecret(""); await check();
      }
    } catch (e) { setError(messageFor(e)); }
    finally { submitLock.current = false; setBusy(false); }
  }
  if (stage === "allowed" || stage === "guest") return <>{children}</>;
  if (stage === "checking") return <Loading text="Verificando tu sesión…"/>;
  return <AuthLayout><h1 className={v.title}>Verificación en dos pasos</h1>
    {error && <div id="mfa-error"><Notice error>{error}</Notice></div>}
    {stage === "error" ? <button onClick={check}>Volver a intentar</button> :
      <form className={v.authForm} onSubmit={submit} aria-busy={busy}>
        {stage === "enroll" ? <p>Vinculá una aplicación autenticadora para administrar tus ligas.</p> : <>
          {secret && <p>Agregá Junta11 con esta clave de configuración en tu autenticador. <code>{secret}</code></p>}
          {factors.length > 1 && <label>Autenticador<select value={factor} onChange={e=>setFactor(e.target.value)}>{factors.map((f,i)=><option key={f.id} value={f.id}>{f.friendly_name || "Autenticador " + (i+1)}</option>)}</select></label>}
          <label className={v.field}>Código de 6 dígitos<input autoFocus required aria-invalid={!!error} aria-describedby={error ? "mfa-error" : undefined} inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6}" maxLength={6} value={code} onChange={e=>{setCode(e.target.value);setError("");}}/></label>
        </>}
        <button className={v.action} disabled={busy}>{stage === "enroll" ? "Configurar autenticador" : "Verificar código"}</button>
      </form>}
    <button className={v.secondary} disabled={busy} onClick={async()=>{
      const result = await db.auth.signOut({scope:"local"});
      if (result.error) setError(messageFor(result.error)); else window.location.replace("/login");
    }}>Cerrar sesión</button>
  </AuthLayout>;
}
