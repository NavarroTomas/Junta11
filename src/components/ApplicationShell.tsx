"use client";
import dynamic from "next/dynamic";
import { usePathname } from "next/navigation";
const LegacyLeagueShell = dynamic(() => import("./LegacyLeagueShell"), { ssr: false });
export default function ApplicationShell({children}: {children: React.ReactNode}) {
  const pathname = usePathname();
  if (["/cookies","/privacidad","/terminos","/condiciones"].includes(pathname)) return <>{children}</>;
  if (pathname === "/local" || pathname.startsWith("/local/") || pathname.startsWith("/mis-ligas/")) return <>{children}</>;
  return <LegacyLeagueShell>{children}</LegacyLeagueShell>;
}
