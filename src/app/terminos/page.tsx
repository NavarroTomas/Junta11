import JuntaLegal from "@/components/JuntaLegal";

export const metadata = {title: "Condiciones de uso"};

export default function Page() {
  return <JuntaLegal title="Condiciones de uso">
    <p>Junta11 permite organizar partidos entre amigos y competiciones de fútbol. La administración de cada liga configura sus reglas de puntuación, programa los partidos y registra o corrige los resultados.</p>
    <p>Usá tu propia cuenta y protegé tu contraseña y el código de tu autenticador. Modificá únicamente ligas para las que tengas permisos.</p>
    <p>Antes de publicar nombres, fotos, escudos o noticias, comprobá que tenés autorización para utilizarlos y revisá la visibilidad de la liga. Las tablas y crónicas automáticas se calculan a partir de los resultados cargados.</p>
  </JuntaLegal>;
}
