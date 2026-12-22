export const STAR_RAIL_ORIGIN = 'https://sr.mihoyo.com'
export const GENSHIN_ORIGIN = 'https://ys.mihoyo.com'

export function gameUrl(gameId: string): string {
  return (gameId === 'genshin' ? GENSHIN_ORIGIN : STAR_RAIL_ORIGIN) + '/cloud'
}
