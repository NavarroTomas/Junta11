import JuntaLegal from "@/components/JuntaLegal";

export const metadata = {title: "Cookies y almacenamiento del navegador"};

export default function Page() {
  return <JuntaLegal title="Cookies y almacenamiento del navegador">
    <p>La web guarda la preferencia de tema y el borrador de creación de la liga en el almacenamiento local del navegador. Esto permite retomar la configuración en el mismo dispositivo.</p>
    <p>Para mantener la sesión durante la navegación, Junta11 utiliza memoria y almacenamiento de la pestaña. Supabase comprueba la sesión y el segundo factor para las acciones administrativas.</p>
    <p>Podés cerrar sesión desde Mis ligas y borrar los datos del sitio desde tu navegador. Borrarlos también elimina las preferencias y borradores guardados en ese dispositivo.</p>
  </JuntaLegal>;
}
