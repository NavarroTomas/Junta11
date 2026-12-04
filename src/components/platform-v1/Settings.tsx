"use client";
import OwnerAccess from "./OwnerAccess";
import LeagueImage from "./LeagueImage";
import { useEffect, useState } from "react";
import type { LeagueBundle } from "@/lib/platform/types";
import { platformClient, messageFor } from "@/lib/platform/client";
import { uploadImage } from "@/lib/platform/api";
import { inkFor } from "@/lib/platform/domain";
import { Monogram, Notice } from "./ui";
import s from "./platform.module.css";
function useImagePreview(file: File | null) {
    const [url, setUrl] = useState("");
    useEffect(() => {
        if (!file) return;
        const preview = URL.createObjectURL(file);
        setUrl(preview);
        return () => URL.revokeObjectURL(preview);
    }, [file]);
    return file ? url : "";
}

export default function Settings({ data, onChanged }: {
    data: LeagueBundle;
    onChanged: () => Promise<void>;
}) {
    const [league, setLeague] = useState(data.league), [image, setImage] = useState<File | null>(null), [busy, setBusy] = useState(false), [error, setError] = useState(""), [success, setSuccess] = useState("");
    const [banner, setBanner] = useState<File | null>(null);
    const logoPreview = useImagePreview(image) || league.logo_url;
    const bannerPreview = useImagePreview(banner) || league.banner_url;
    async function save(e: React.FormEvent) { e.preventDefault(); setBusy(true); setError(""); setSuccess(""); try {
        if ((banner || league.home_section !== data.league.home_section) && !("home_section" in data.league))
            throw new Error("La portada personalizada estará disponible cuando se actualice la base de datos.");
        let url = league.logo_url;
        if (image)
            url = await uploadImage(league.id, image);
        const bannerUrl = banner ? await uploadImage(league.id, banner) : league.banner_url;
        const { error } = await platformClient().from("leagues").update({ name: league.name.trim(), description: league.description.trim(), primary_color: league.primary_color, secondary_color: league.secondary_color, logo_url: url, ...(bannerUrl !== data.league.banner_url ? {banner_url:bannerUrl} : {}), ...(league.home_section !== data.league.home_section ? {home_section:league.home_section} : {}), points_win: league.points_win, points_draw: league.points_draw, points_loss: league.points_loss }).eq("id", league.id).select("id").single();
        if (error)
            throw error;
        await onChanged();
        setSuccess("Cambios guardados.");
        setImage(null);
        setBanner(null);
        setLeague({...league, logo_url:url, banner_url:bannerUrl});
    }
    catch (e) {
        setError(messageFor(e));
    }
    finally {
        setBusy(false);
    } }
    return <><section className={s.panel}><h2>Configuración</h2><div className={s.brandPreview}>{bannerPreview && <LeagueImage src={bannerPreview} className={s.leagueBanner} alt="Vista previa del banner"/>}<div className={s.settingsPreview} style={{ borderColor: league.primary_color }}><Monogram name={league.name} image={logoPreview} large/><div><strong>{league.name}</strong><span style={{ display: "inline-block", padding: "5px 10px", borderRadius: 4, background: league.primary_color, color: inkFor(league.primary_color), fontSize: 12 }}>Color principal</span></div><span style={{ background: league.secondary_color, width: 40, height: 40, borderRadius: 5, marginLeft: "auto" }}/></div></div>
    <form className={s.form} onSubmit={save}><h3>Identidad y colores</h3><label className={s.field}>Nombre de la liga<input required maxLength={80} value={league.name} onChange={e => setLeague({ ...league, name: e.target.value })}/></label><label className={s.field}>Descripción pública<textarea maxLength={1000} value={league.description} onChange={e => setLeague({ ...league, description: e.target.value })}/></label><div className={s.formRow}><label className={s.field}>Color principal<input type="color" value={league.primary_color} onChange={e => setLeague({ ...league, primary_color: e.target.value })}/></label><label className={s.field}>Color secundario<input type="color" value={league.secondary_color} onChange={e => setLeague({ ...league, secondary_color: e.target.value })}/></label></div><label className={s.field}>Logo (JPG, PNG o WebP, hasta 2 MB)<input type="file" accept="image/jpeg,image/png,image/webp" onChange={e => setImage(e.target.files?.[0] ?? null)}/></label>{logoPreview && <button type="button" className={s.textButton} onClick={()=>{setImage(null);setLeague({...league,logo_url:null});}}>Quitar logo</button>}
    <h3>Portada de la liga</h3><label className={s.field}>Banner horizontal (JPG, PNG o WebP, hasta 2 MB)<input type="file" accept="image/jpeg,image/png,image/webp" onChange={e=>setBanner(e.target.files?.[0] ?? null)}/></label>{bannerPreview && <button type="button" className={s.textButton} onClick={()=>{setBanner(null);setLeague({...league,banner_url:null});}}>Quitar banner</button>}<label className={s.field}>Sección al abrir la liga<select value={league.home_section ?? "Inicio"} onChange={e=>setLeague({...league,home_section:e.target.value as typeof league.home_section})}>{["Inicio","Partidos","Noticias"].map(x=><option key={x}>{x}</option>)}</select></label><p className={s.help}>El enlace público mantiene su dirección aunque cambies el nombre.</p><h3>Puntos por resultado</h3><p className={s.help}>Modificar esta regla recalcula las posiciones de todos los partidos registrados de la liga.</p><div className={s.formRow}>{(["points_win", "points_draw", "points_loss"] as const).map((key, i) => <label className={s.field} key={key}>{["Victoria", "Empate", "Derrota"][i]}<input type="number" required min={-100} max={100} value={league[key]} onChange={e => setLeague({ ...league, [key]: Number(e.target.value) })}/></label>)}</div><button className={s.buttonSmall} style={{ justifySelf: "start" }} disabled={busy}>{busy ? "Guardando…" : "Guardar configuración"}</button></form></section>
    <OwnerAccess league={data.league} refresh={onChanged}/>{error && <Notice error>{error}</Notice>}{success && <Notice>{success}</Notice>}</>;
}
