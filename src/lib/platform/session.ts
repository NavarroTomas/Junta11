// Supabase persists across same-tab page navigations. Keep credentials out of localStorage.
const namespace = "gtl:auth:v2";
const clockKey = "gtl:session-clock:v1";
export const idleLimit = 15 * 60_000;
export const absoluteLimit = 4 * 60 * 60_000;

export function expired(start: number, last: number, now: number) {
    return !Number.isFinite(start) || !Number.isFinite(last) || start <= 0 ||
        last < start || last > now || now - last >= idleLimit || now - start >= absoluteLimit;
}

const navigationKey = namespace + ":next";
export function allowTabNavigation(path: string) {
    const dest = new URL(path, window.location.href);
    if (dest.origin !== location.origin) return;
    if (dest.pathname === location.pathname && dest.search === location.search && dest.hash) return;
    sessionStorage.setItem(navigationKey, JSON.stringify([dest.pathname + dest.search, Date.now()]));
}

export function validHandoff(raw: string | null, target: string, now: number) {
    if (!raw) return false;
    try {
        const [path, issued] = JSON.parse(raw);
        return path === target && Number.isFinite(issued) && now >= issued && now - issued < 8000;
    } catch { return false; }
}

export function tabSession() {
    const store = window.sessionStorage;
    const tabId = store.getItem(namespace + ":tab") || crypto.randomUUID();
    store.setItem(namespace + ":tab", tabId);
    const sessionKey = namespace + ":" + tabId;
    // Never migrate long-lived credentials. Preserve the user's league draft.
    for (const key of ["gtl:auth:v1", "gtl:auth:v1-user", "gtl:auth:v1-code-verifier"]) {
        window.localStorage.removeItem(key);
    }
    function times() {
        const [start, last] = (store.getItem(clockKey) || "").split(",").map(Number);
        return { start, last };
    }
    function clear() {
        for (const key of [sessionKey, sessionKey + "-user", sessionKey + "-code-verifier", clockKey]) store.removeItem(key);
    }
    function check() {
        if (!store.getItem(sessionKey)) return true;
        const { start, last } = times();
        if (!expired(start, last, Date.now())) return true;
        clear();
        return false;
    }
    // Browsers can restore sessionStorage after a restart. Consume the handoff once.
    const next = store.getItem(navigationKey);
    store.removeItem(navigationKey);
    if (store.getItem(sessionKey) && !validHandoff(next, location.pathname + location.search, Date.now())) clear();
    check();
    window.addEventListener("click", event => {
        if (!event.isTrusted || event.defaultPrevented || event.button !== 0 || event.ctrlKey ||
            event.metaKey || event.shiftKey || event.altKey || !(event.target instanceof Element)) return;
        const link = event.target.closest<HTMLAnchorElement>("a[href]");
        if (link && (!link.target || link.target === "_self") && !link.hasAttribute("download")) allowTabNavigation(link.href);
    });
    window.addEventListener("pagehide", () => { if (!store.getItem(navigationKey)) clear(); });
    window.addEventListener("pageshow", event => { if (event.persisted) window.location.reload(); });
    function observe(event?: Event) {
        if (!check()) {
            window.location.replace("/login");
            return;
        }
        if (event?.isTrusted && ["pointerdown", "keydown", "wheel", "touchstart"].includes(event.type) && store.getItem(sessionKey)) {
            const {start, last} = times();
            const now = Date.now();
            if (now > last + 1000) store.setItem(clockKey, [start, now].join(","));
        }
    }
    for (const event of ["pointerdown","keydown","wheel","touchstart","pageshow","focus"])
        window.addEventListener(event, observe, {capture:true, passive:true});
    document.addEventListener("visibilitychange", observe);
    window.setInterval(observe, 5000);
    return {
        sessionKey,
        getItem: (key: string) => { if (!check()) window.location.replace("/login"); return store.getItem(key); },
        setItem: (key: string, value: string) => {
            if (!check()) { window.location.replace("/login"); return; }
            if (key === sessionKey && !store.getItem(sessionKey)) {
                const now = Date.now();
                store.setItem(clockKey, [now, now].join(","));
            }
            store.setItem(key, value);
        },
        removeItem: (key: string) => {
            store.removeItem(key);
            if (key === sessionKey) store.removeItem(clockKey);
        },
    };
}
