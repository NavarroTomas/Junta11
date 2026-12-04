import JuntaLegal from "@/components/JuntaLegal";

export const metadata = {title: "Privacidad"};

export default function Page() {
  return <JuntaLegal title="Privacidad">
    <p>Para ingresar se utiliza el correo de la cuenta. Supabase gestiona la autenticación, los permisos, la base de datos y las imágenes. Vercel aloja la web. Las pantallas que usan Google Fonts solicitan las tipografías a ese servicio.</p>
    <p>Quien administra una liga puede registrar equipos, nombres o alias, fotos, convocatorias, resultados y estadísticas, además de publicar noticias. La visibilidad de la liga determina quién puede consultar su contenido deportivo. Las noticias publicadas y las crónicas de resultados aparecen en la página de la liga.</p>
    <p>Si necesitás corregir una ficha deportiva, identificá la liga y el registro al comunicarte con su organizador.</p>
    <p>Consultá la guía de la AAIP sobre acceso, rectificación y supresión de datos personales. <a className="underline" href="https://www.argentina.gob.ar/aaip/datospersonales/derechos">Derechos sobre tus datos</a>.</p>
  </JuntaLegal>;
}
