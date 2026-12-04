import type {ReactNode} from "react";

export default function JuntaLegal({title,children}:{title:string;children:ReactNode}) {
  return <main style={{background:"#17191c",color:"#f3f0e8",minHeight:"100vh",padding:"clamp(24px,6vw,80px)"}}>
    <article className="mx-auto max-w-3xl space-y-6 leading-7">
      <a href="/" aria-label="Junta11, inicio"><strong>JUNTA<span style={{color:"#A83918"}}>11</span></strong></a>
      <h1 className="text-4xl font-bold">{title}</h1>
      <p>Actualizado el 4 de diciembre de 2026.</p>
      {children}
      <footer className="flex flex-wrap gap-4 pt-6"><small>© 2026 Junta11</small>
        <a href="/cookies">Cookies</a><a href="/privacidad">Privacidad</a><a href="/terminos">Condiciones de uso</a>
      </footer>
    </article>
  </main>;
}
