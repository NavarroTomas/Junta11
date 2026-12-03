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
    // The active credentials live in this document. Only an explicit same-tab
    // navigation may hand them to the next document, once.
    let credential: string | null = null;
    let userRecord: string | null = null;
    function times() {
        const [start, last] = (store.getItem(clockKey) || "").split(",").map(Number);
        return { start, last };
    }
    function clear() {
        credential = null;
        userRecord = null;
        for (const key of [sessionKey, sessionKey + "-user", sessionKey + "-code-verifier", clockKey]) store.removeItem(key);
    }
    function check() {
        if (!credential) return true;
        const { start, last } = times();
        if (!expired(start, last, Date.now())) return true;
        clear();
        return false;
    }
    // Browsers can restore sessionStorage after a restart. Consume the handoff once.
    const next = store.getItem(navigationKey);
    store.removeItem(navigationKey);
    const navigation = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined;
    if (navigation?.type === "navigate" && validHandoff(next, location.pathname + location.search, Date.now())) {
        credential = store.getItem(sessionKey);
        userRecord = store.getItem(sessionKey + "-user");
    } else if (store.getItem(sessionKey)) clear();
    store.removeItem(sessionKey);
    store.removeItem(sessionKey + "-user");
    check();
    window.addEventListener("click", event => {
        if (!event.isTrusted || event.defaultPrevented || event.button !== 0 || event.ctrlKey ||
            event.metaKey || event.shiftKey || event.altKey || !(event.target instanceof Element)) return;
        const link = event.target.closest<HTMLAnchorElement>("a[href]");
        if (link && (!link.target || link.target === "_self") && !link.hasAttribute("download")) allowTabNavigation(link.href);
    });
    window.addEventListener("pagehide", () => {
        const nextPage = store.getItem(navigationKey);
        if (nextPage && credential && check() && credential) {
            store.setItem(sessionKey, credential);
            if (userRecord) store.setItem(sessionKey + "-user", userRecord);
        } else clear();
        credential = null;
        userRecord = null;
    });
    window.addEventListener("pageshow", event => { if (event.persisted) window.location.reload(); });
    function observe(event?: Event) {
        if (!check()) {
            window.location.replace("/login");
            return;
        }
        if (event?.isTrusted && ["pointerdown", "keydown", "wheel", "touchstart"].includes(event.type) && credential) {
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
        getItem: (key: string) => { if (!check()) window.location.replace("/login"); return key === sessionKey ? credential : key === sessionKey + "-user" ? userRecord : store.getItem(key); },
        setItem: (key: string, value: string) => {
            if (!check()) { window.location.replace("/login"); return; }
            if (key === sessionKey && !credential) {
                const now = Date.now();
                store.setItem(clockKey, [now, now].join(","));
            }
            if (key === sessionKey) credential = value;
            else if (key === sessionKey + "-user") userRecord = value;
            else store.setItem(key, value);
        },
        removeItem: (key: string) => {
            store.removeItem(key);
            if (key === sessionKey) clear();
            if (key === sessionKey + "-user") userRecord = null;
        },
    };
}
