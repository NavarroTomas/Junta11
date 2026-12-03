import {matchLabel} from "./domain";
import type {LeagueBundle, News} from "./types";

export function resultNews(data: LeagueBundle): News[] {
    const recaps: News[] = [];
    for (const match of data.matches) {
        const {home_score: h, away_score: a} = match;
        if (match.status !== "completed" || h === null || a === null) continue;
        const home = matchLabel(match, "home", data), away = matchLabel(match, "away", data);
        const winner = h > a ? home : away, loser = h > a ? away : home;
        const title = h === a ? (h === 0 ? `${home} y ${away} empataron sin goles` : `${home} y ${away} empataron ${h} a ${a}`)
            : Math.abs(h - a) >= 3 ? `Goleada de ${winner} ante ${loser}` : `${winner} le ganó a ${loser}`;
        const tournament = data.competitions.find(c => c.id === match.competition_id);
        recaps.push({id: "resultado-" + match.id, league_id: match.league_id, title,
            body: `Fecha ${match.round}${tournament ? " de " + tournament.name : ""}. Resultado final: ${home} ${h} – ${a} ${away}.`,
            published: true, image_url: null, created_at: match.starts_at ?? match.created_at});
    }
    return recaps;
}

export function withResultNews(data: LeagueBundle): LeagueBundle {
    return {...data, news: [...data.news, ...resultNews(data)].sort((a,b) => Date.parse(a.created_at)-Date.parse(b.created_at) || a.id.localeCompare(b.id))};
}
