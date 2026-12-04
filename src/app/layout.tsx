import type { Metadata } from "next";

import "./globals.css";
import "./typography-fixed.css";
import "./theme-worldcup-mural.css";
import "./admin-awards-fixes.css";
import ApplicationShell from "@/components/ApplicationShell";
import { Inter } from "next/font/google";

const inter = Inter({
  subsets: ["latin"],
  variable: "--font-inter",
  display: "swap",
});

const fontVariables = inter.variable;

export const metadata: Metadata = {
  title: {
    default: "Junta11",
    template: "%s | Junta11",
  },
  description:
    "Creá y administrá tu liga. Organizá partidos, equipos y estadísticas en un solo lugar.",
  openGraph: {
    type: "website",
    locale: "es_AR",
    siteName: "Junta11",
    title: "Junta11",
    description:
      "Fixture, resultados, estadísticas, clubes, jugadores y competiciones de Junta11.",
  },
  twitter: {
    card: "summary_large_image",
    title: "Junta11",
    description:
      "Fixture, resultados, estadísticas, clubes, jugadores y competiciones de Junta11.",
  },

};

export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html
      lang="es-AR"
      className={fontVariables}
      data-font-theme="data-first"
      suppressHydrationWarning
    >
      <body className="text-white overflow-x-hidden">
        <ApplicationShell>{children}</ApplicationShell>
      </body>
    </html>
  );
}
