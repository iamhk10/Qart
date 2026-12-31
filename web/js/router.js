// Routes: /r/:restaurantSlug?table=&mode=&cat=   and   /o/:trackingCode
export function parseRoute(url = location) {
  const [, kind, id] = url.pathname.match(/^\/(r|o)\/([^/]+)\/?$/) || [];
  const params = new URLSearchParams(url.search);
  if (kind === 'r') {
    const slug = id.toLowerCase();
    if (!/^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$/.test(slug)) return { name: 'invalid' };
    const table = params.get('table');
    return {
      name: 'menu',
      slug,
      tableNo: table && /^[A-Za-z0-9-]{1,12}$/.test(table) ? table : null,
      badTable: Boolean(table) && !/^[A-Za-z0-9-]{1,12}$/.test(table),
      mode: params.get('mode') === 'takeaway' ? 'takeaway' : null,
      category: params.get('cat'),
    };
  }
  if (kind === 'o') {
    return /^[A-Za-z0-9_-]{24}$/.test(id) ? { name: 'track', trackingCode: id } : { name: 'invalid' };
  }
  return { name: 'home' };
}

export function menuUrl(slug, { tableNo, mode } = {}) {
  const query = tableNo ? `?table=${encodeURIComponent(tableNo)}` : mode === 'takeaway' ? '?mode=takeaway' : '';
  return `/r/${slug}${query}`;
}

export function navigate(path) {
  history.pushState(null, '', path);
  dispatchEvent(new PopStateEvent('popstate'));
}
