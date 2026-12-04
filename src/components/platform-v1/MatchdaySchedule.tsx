"use client";
import {useState} from "react";
import type {LeagueBundle} from "@/lib/platform/types";
import {argentinaDateTimeIso} from "@/lib/platform/calendar";
import {matchLabel} from "@/lib/platform/domain";
import {platformClient,messageFor} from "@/lib/platform/client";
import {dateLabel} from "./LeagueViews";
import s from "./platform.module.css";

export default function MatchdaySchedule({data,onChanged}:{data:LeagueBundle;onChanged:()=>Promise<void>}) {
    const pending = data.matches.filter(m=>m.status==="scheduled" && !m.starts_at);
    const rounds = [...new Set(pending.map(m=>m.round))].sort((a,b)=>a-b);
    const [selected,setRound] = useState(0), [start,setStart] = useState(""), [minutes,setMinutes] = useState(60);
    const [venue,setVenue] = useState(""), [busy,setBusy] = useState(false), [message,setMessage] = useState("");
    const round = rounds.includes(selected) ? selected : rounds[0];
    const matches = pending.filter(m=>m.round===round).sort((a,b)=>a.id.localeCompare(b.id));
    const iso = start && argentinaDateTimeIso(start);
    return <details className={s.panel}><summary>Programar una jornada · Pro</summary>
        <p>Asigná turnos consecutivos en una cancha a los partidos que todavía no tienen horario.</p>
        {matches.length ? <form className={s.form} onSubmit={async event=>{
            event.preventDefault();
            if (!iso || busy) return;
            setBusy(true); setMessage("");
            try {
                const {error} = await platformClient().rpc("schedule_matchday",{
                    p_competition:data.competitions[0].id,p_round:round,p_matches:matches.map(m=>m.id),
                    p_start:iso,p_minutes:minutes,p_venue:venue.trim()
                });
                if(error) throw error;
                setMessage("Jornada guardada."); await onChanged();
            } catch(e) {setMessage(messageFor(e));} finally {setBusy(false);}
        }}>
            <label className={s.field}>Jornada<select value={round} onChange={e=>setRound(Number(e.target.value))}>{rounds.map(r=><option key={r} value={r}>Fecha {r}</option>)}</select></label>
            <label className={s.field}>Primer turno (hora argentina)<input type="datetime-local" required value={start} onChange={e=>setStart(e.target.value)}/></label>
            <label className={s.field}>Minutos entre turnos<input type="number" min={1} max={480} required value={minutes || ""} onChange={e=>setMinutes(Number(e.target.value))}/></label>
            <label className={s.field}>Cancha<input maxLength={160} required value={venue} onChange={e=>setVenue(e.target.value)}/></label>
            {iso && minutes>0 && <ol>{matches.map((m,i)=><li key={m.id}>{dateLabel(new Date(Date.parse(iso)+i*minutes*60000).toISOString())} · {matchLabel(m,"home",data)} vs. {matchLabel(m,"away",data)}</li>)}</ol>}
            <button className={s.buttonSmall} disabled={busy || !venue.trim()}>Confirmar {matches.length} turnos</button>
        </form> : <p>No hay partidos pendientes de horario en esta competencia.</p>}
        <p role="status">{message}</p>
    </details>;
}
