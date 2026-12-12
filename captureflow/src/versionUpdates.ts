type Version = { core: number[]; pre: string[] };
function parse(value: string): Version | null {
  const match = /^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/.exec(value);
  return match ? { core: match.slice(1, 4).map(Number), pre: match[4]?.split(".") ?? [] } : null;
}
export function isNewerVersion(latest: string, current: string): boolean {
  const a = parse(latest), b = parse(current);
  if (!a || !b) return false;
  for (let i = 0; i < 3; i++) {
    if (a.core[i] !== b.core[i]) return a.core[i] > b.core[i];
  }
  if (!a.pre.length || !b.pre.length) return !a.pre.length && !!b.pre.length;
  for (let i = 0; i < Math.max(a.pre.length, b.pre.length); i++) {
    if (a.pre[i] === undefined) return false;
    if (b.pre[i] === undefined) return true;
    if (a.pre[i] === b.pre[i]) continue;
    const numericA = /^\d+$/.test(a.pre[i]), numericB = /^\d+$/.test(b.pre[i]);
    if (numericA && numericB) return Number(a.pre[i]) > Number(b.pre[i]);
    if (numericA !== numericB) return !numericA;
    return a.pre[i] > b.pre[i];
  }
  return false;
}
export function hasMacApplication(assets: unknown): boolean {
  return Array.isArray(assets) && assets.some((asset) => {
    const name = typeof asset?.name === "string" ? asset.name : "";
    return /\.dmg$/i.test(name) || (
      /(?:macos|mac[-_.]|darwin|apple[-_.]|\.app\.)/i.test(name)
      && /(?:\.zip|\.app\.tar\.gz)$/i.test(name)
    );
  });
}