// Put into the exported page by release.ps1, which fills in the build number.
// The service worker serves its saved copy first and browsers are slow to replace it (Chrome doesn't get
// round to it at all while the game runs). So: compare our number with version.txt on the server, fetch
// what's new, and tell the game (main.gd), which says when a reload is fine.
window.pjUpdate = {
	build: '__BUILD__', ready: false, busy: false, found: null,
	check: async function () {
		if (this.busy || this.ready) return;
		this.busy = true;
		try {
			const r = await fetch('version.txt?' + Date.now(), { cache: 'no-store' });
			const v = r.ok ? (await r.text()).trim() : '';
			// a second try at the same version in one visit would only go round in circles
			if (/^\d+$/.test(v) && v !== this.build && sessionStorage.getItem('pj_update') !== v) {
				for (const k of await caches.keys())
					if (k.startsWith('PuzzleJar-sw-cache-')) await caches.delete(k);
				for (const f of ['index.html', 'index.js', 'index.pck', 'index.wasm']) {
					const got = await fetch(f, { cache: 'no-cache' });
					if (!got.ok) throw new Error(f);
					await got.arrayBuffer();
				}
				sessionStorage.setItem('pj_update', v);
				this.ready = true;
				if (this.found) this.found();
			}
		} catch (e) { /* offline or half deployed: next time */ }
		this.busy = false;
	}
};
