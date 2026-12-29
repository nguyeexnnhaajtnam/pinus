/* <pinus-map-night> — the Shared World basemap re-graded for the night direction.
   Two departures from <pinus-map>: a Pin's body carries the colour of the person who made it
   (the type is the glyph, not the hue), and the weave is a single thread that passes back and
   forth between the two people instead of tracing a route. Plain web component. */
(function () {
  const PERSON = { mai: '#E0715C', nam: '#8FAE7F' };
  const GOLD = '#E6B455';
  const CREAM = '#F2E7D8';

  // Colour carries the Pin TYPE (product spec); the author shows as an initial chip.
  const TYPE_COLOR = { memory: '#E0715C', plan: '#6E93C8', secret: '#9B7EC8', capsule: '#E6B455' };

  const TYPE_LABEL = { memory: 'K\u00fd \u1ee9c', plan: 'D\u1ef1 \u0111\u1ecbnh', secret: 'B\u00ed m\u1eadt', capsule: 'H\u1ed9p th\u1eddi gian' };

  const GLYPH = {
    memory: '<path d="M2.6 3.8h12.8v10.4H2.6zm1.6 1.6v7.2h9.6V5.4zm.9 6.6 2.6-3.1 1.9 2.1 1.8-2.2 1.9 3.2z"/>',
    plan: '<path d="M5 2.6h1.5v12.8H5zM7.4 3.4h7L12.7 6l1.7 2.6h-7z"/>',
    secret: '<path d="M6.1 8V6.5a2.9 2.9 0 0 1 5.8 0V8h1v6.4H5.1V8zm1.6 0h2.6V6.5a1.3 1.3 0 0 0-2.6 0z"/>',
    capsule: '<path d="M9 2.2a6.8 6.8 0 1 0 0 13.6A6.8 6.8 0 0 0 9 2.2zm.8 3.3v3.9l2.7 1.6-.8 1.3-3.4-2V5.5z"/>'
  };

  const CSS = `
  .pmn-root{position:absolute;inset:0;background:#14100E}
  .pmn-root .leaflet-container{background:#14100E;font-family:Archivo,system-ui,sans-serif;outline:none}
  /* The dark basemap is graded to candlelight: desaturated toward brown, lifted just enough
     that geography reads as ground under the content, never as navigation. */
  .pmn-root .leaflet-tile-pane{filter:sepia(.42) saturate(.62) brightness(1.02) contrast(.92);opacity:.62}
  .pmn-root .leaflet-control-zoom{display:none}
  .pmn-root .leaflet-control-attribution{background:rgba(20,16,14,.6);color:#8A7A6B;
    font:400 8px/1.4 Archivo,system-ui,sans-serif;padding:2px 6px;border-radius:8px;backdrop-filter:blur(6px)}
  .pmn-root .leaflet-control-attribution a{color:#B7A695}
  .pmn-cue{position:absolute;inset:0;pointer-events:none;z-index:398;box-shadow:inset 0 0 0 2px rgba(230,180,85,.5)}

  .pmn{position:relative;width:46px;height:46px;display:grid;place-items:center;cursor:pointer;
    -webkit-tap-highlight-color:transparent}
  .pmn-glow{position:absolute;width:58px;height:58px;border-radius:50%;
    background:radial-gradient(circle,var(--pc) 0%,rgba(0,0,0,0) 68%);opacity:.34;
    transition:opacity .3s ease,transform .3s cubic-bezier(.2,.8,.3,1)}
  .pmn-body{position:relative;width:32px;height:32px;border-radius:50%;background:var(--pc);
    display:grid;place-items:center;box-shadow:0 0 0 2px rgba(242,231,216,.9),0 4px 14px rgba(0,0,0,.5);
    transition:transform .32s cubic-bezier(.2,.9,.25,1)}
  .pmn-body svg{width:15px;height:15px;fill:#1B1512}
  .pmn-tail{position:absolute;bottom:3px;left:50%;width:5px;height:5px;margin-left:-2.5px;border-radius:50%;
    background:var(--pc);box-shadow:0 0 0 1.5px rgba(242,231,216,.8)}
  .pmn.is-locked .pmn-body{background:rgba(20,16,14,.82);box-shadow:0 0 0 2px var(--pc),0 4px 14px rgba(0,0,0,.5)}
  .pmn.is-locked .pmn-body svg{fill:var(--pc)}
  .pmn:hover .pmn-body{transform:scale(1.1)}
  .pmn.is-sel .pmn-body{transform:scale(1.26)}
  .pmn.is-sel .pmn-glow{opacity:.6;transform:scale(1.18)}
  .pmn.is-ready::before{content:'';position:absolute;width:34px;height:34px;border-radius:50%;
    border:1.5px solid ${GOLD};pointer-events:none;animation:pmnready 2.4s ease-out infinite}
  @keyframes pmnready{0%{transform:scale(.7);opacity:.7}72%{transform:scale(1.8);opacity:0}100%{opacity:0}}
  .pmn.is-new{animation:pmnbloom .7s cubic-bezier(.18,.9,.24,1)}
  @keyframes pmnbloom{0%{transform:scale(.2);opacity:0}56%{transform:scale(1.18);opacity:1}100%{transform:none}}
  .pmn-label{position:absolute;top:40px;left:50%;transform:translateX(-50%);white-space:nowrap;
    font:600 10px/1 Archivo,system-ui,sans-serif;color:${CREAM};background:rgba(20,16,14,.74);
    padding:4px 8px;border-radius:999px;opacity:0;transition:opacity .22s ease;pointer-events:none;
    backdrop-filter:blur(8px);box-shadow:0 0 0 1px rgba(242,231,216,.14)}
  .pmn.is-sel .pmn-label{opacity:1}
  @media (prefers-reduced-motion: reduce){.pmn,.pmn.is-ready::before{animation:none!important}}
  /* CARD PIN — a pin is a small stacked card of its own content: photo, title, date.
     The stack behind it says "there is more of this in the sheet"; the stem keeps the
     card tied to an exact place, so the card never stops being a map marker. */
  .pmn-c{position:relative;width:94px;height:112px;cursor:pointer;-webkit-tap-highlight-color:transparent}
  .pmn-c-b{position:absolute;left:8px;top:0;width:78px;height:98px;border-radius:11px;
    background:#241C17;box-shadow:inset 0 0 0 1px rgba(242,231,216,.12);transition:transform .3s cubic-bezier(.2,.9,.25,1)}
  .pmn-c-b2{transform:rotate(-5deg) translateY(3px)}
  .pmn-c-b1{transform:rotate(3.5deg) translateY(1px)}
  .pmn-c-f{position:absolute;left:8px;top:0;width:78px;height:98px;border-radius:11px;overflow:hidden;
    background:#1A1411;
    box-shadow:inset 0 0 0 1px rgba(242,231,216,.18),0 10px 22px rgba(0,0,0,.55);
    transition:transform .3s cubic-bezier(.2,.9,.25,1),box-shadow .3s ease}
  .pmn-c-img{position:absolute;inset:0;background:#100C0A;
    background-image:linear-gradient(rgba(242,231,216,.06) 1px,transparent 1px),linear-gradient(90deg,rgba(242,231,216,.06) 1px,transparent 1px);
    background-size:14px 14px;display:grid;place-items:center;overflow:hidden}
  .pmn-c-ph{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;display:block}
  .pmn-c-img svg{width:18px;height:18px;fill:var(--pc);opacity:.92}
  .pmn-c-scrim{position:absolute;inset:0;background:linear-gradient(180deg,rgba(20,16,14,.1) 30%,rgba(16,12,10,.9))}
  .pmn-c-txt{position:absolute;left:0;right:0;bottom:0;z-index:2;display:flex;flex-direction:column;gap:2px;
    padding:16px 7px 6px;
    background:linear-gradient(180deg,rgba(16,12,10,0),rgba(16,12,10,.82) 46%,rgba(16,12,10,.94))}
  .pmn-c-ty{display:none}
  .pmn-c-t{font:600 10.5px/12px Archivo,system-ui,sans-serif;color:${CREAM};
    display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}
  .pmn-c-m{display:flex;align-items:center;gap:4px;font:500 9px/11px Archivo,system-ui,sans-serif;color:#A2917F;
    white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .pmn-c-m::before{content:'';width:4px;height:4px;border-radius:50%;background:var(--pc);flex:none}
  .pmn-c-au{position:absolute;right:5px;top:5px;z-index:3;font:700 8.5px/1 Archivo,system-ui,sans-serif;color:#1B1512;
    background:#C9B9A6;width:15px;height:15px;border-radius:50%;display:grid;place-items:center;
    box-shadow:0 0 0 1.5px rgba(16,12,10,.7)}
  .pmn-c-stem{position:absolute;left:50%;top:98px;width:1.5px;height:14px;margin-left:-.75px;
    background:linear-gradient(180deg,rgba(242,231,216,.5),rgba(242,231,216,.14))}
  .pmn-c-dot{position:absolute;left:50%;top:110px;width:8px;height:8px;margin-left:-4px;border-radius:50%;
    background:var(--pc);box-shadow:0 0 0 2px rgba(20,16,14,.8)}
  .pmn-c:hover .pmn-c-f{transform:translateY(-3px)}
  .pmn-c.is-sel .pmn-c-f{transform:translateY(-5px) scale(1.04);box-shadow:inset 0 0 0 1.5px ${GOLD},0 14px 30px rgba(0,0,0,.6)}
  .pmn-c.is-sel .pmn-c-b2{transform:rotate(-8deg) translateY(4px)}
  .pmn-c.is-sel .pmn-c-b1{transform:rotate(6deg) translateY(2px)}
  .pmn-c.is-new{animation:pmnbloom .7s cubic-bezier(.18,.9,.24,1)}
  .pmn-c.is-ready .pmn-c-dot{animation:pmnpulse 2.2s ease-in-out infinite}
  @keyframes pmnpulse{0%,100%{box-shadow:0 0 0 2px rgba(20,16,14,.8)}50%{box-shadow:0 0 0 2px rgba(20,16,14,.8),0 0 0 7px rgba(230,180,85,.22)}}
  @media (prefers-reduced-motion: reduce){.pmn-c,.pmn-c-dot{animation:none!important}}

  .pmn-cl{width:56px;height:56px;display:grid;place-items:center;cursor:pointer}
  .pmn-cl-b{position:relative;min-width:40px;height:30px;padding:0 10px;border-radius:9px;background:#1A1411;
    color:${CREAM};font:700 12.5px/1 Archivo,system-ui,sans-serif;display:flex;align-items:center;gap:5px;
    box-shadow:inset 0 0 0 1px rgba(242,231,216,.2),0 8px 18px rgba(0,0,0,.5);
    transition:transform .22s cubic-bezier(.2,.8,.3,1)}
  .pmn-cl-b::before{content:'';position:absolute;inset:0;border-radius:9px;background:#241C17;
    box-shadow:inset 0 0 0 1px rgba(242,231,216,.12);transform:rotate(-6deg) translateY(2px);z-index:-1}
  .pmn-cl:hover .pmn-cl-b{transform:scale(1.08)}
  .pmn-cl-b i{width:6px;height:6px;border-radius:50%;display:block}
  `;

  class PinusMapNight extends HTMLElement {
    static get observedAttributes() { return ['data-pins', 'data-selected', 'data-placing', 'data-focus', 'data-thread', 'data-style']; }

    connectedCallback() {
      if (this._init) return;
      this._init = true;
      if (!document.getElementById('pinus-map-night-css')) {
        const s = document.createElement('style'); s.id = 'pinus-map-night-css'; s.textContent = CSS;
        document.head.appendChild(s);
      }
      this.style.cssText = 'display:block;position:absolute;inset:0';
      this._root = document.createElement('div'); this._root.className = 'pmn-root';
      this._canvas = document.createElement('div');
      this._canvas.style.cssText = 'position:absolute;inset:0';
      this._root.appendChild(this._canvas);
      this._cue = document.createElement('div'); this._cue.className = 'pmn-cue';
      this._cue.style.display = 'none'; this._root.appendChild(this._cue);
      this.appendChild(this._root);
      this._whenLeaflet(() => this._build());
    }

    _whenLeaflet(cb) {
      if (window.L && window.L.map) return cb();
      const t = setInterval(() => { if (window.L && window.L.map) { clearInterval(t); cb(); } }, 60);
      setTimeout(() => clearInterval(t), 15000);
    }

    _build() {
      const L = window.L;
      this._map = L.map(this._canvas, {
        center: [10.7784, 106.7009], zoom: 15, minZoom: 12, maxZoom: 18,
        zoomControl: false, attributionControl: true, fadeAnimation: false, zoomSnap: 0.25
      });
      L.tileLayer('https://basemaps.cartocdn.com/rastertiles/dark_nolabels/{z}/{x}/{y}{r}.png', {
        attribution: '© OpenStreetMap © CARTO', subdomains: 'abcd', maxZoom: 19, crossOrigin: 'anonymous'
      }).addTo(this._map);

      this._weave = L.layerGroup().addTo(this._map);
      this._markers = L.layerGroup().addTo(this._map);
      this._map.on('click', (e) => {
        if (this.getAttribute('data-placing') === '1') {
          this._emit({ kind: 'place', lat: +e.latlng.lat.toFixed(5), lng: +e.latlng.lng.toFixed(5) });
        } else { this._emit({ kind: 'deselect' }); }
      });
      this._map.on('zoomend moveend', () => this._render());
      this._map.on('movestart zoomstart', () => this._emit({ kind: 'mapmove' }));
      setTimeout(() => this._map.invalidateSize(), 60);
      this._ro = new ResizeObserver(() => this._map && this._map.invalidateSize());
      this._ro.observe(this);
      this._render();
      this._emit({ kind: 'ready' });
    }

    attributeChangedCallback(name, oldV, newV) {
      if (!this._map) return;
      if (name === 'data-placing') this._cue.style.display = newV === '1' ? 'block' : 'none';
      if (name === 'data-focus' && newV) {
        const p = this._pins().find(x => x.id === newV);
        if (p) this._map.flyTo([p.lat, p.lng], Math.max(this._map.getZoom(), 16), { duration: .9, paddingBottomRight: [0, 300] });
      }
      this._render();
    }

    disconnectedCallback() { this._ro && this._ro.disconnect(); }
    _emit(d) { if (typeof window.pinusMapEvent === 'function') window.pinusMapEvent(d); }
    _pins() { try { return JSON.parse(this.getAttribute('data-pins') || '[]'); } catch (e) { return []; } }

    _render() {
      if (!this._map) return;
      const L = window.L, pins = this._pins(), sel = this.getAttribute('data-selected');
      this._markers.clearLayers(); this._weave.clearLayers();
      if (!pins.length) return;
      if (this.getAttribute('data-thread') !== '0') this._drawWeave(pins);

      const z = this._map.getZoom(), threshold = z >= 15 ? 0 : 88, groups = [];
      pins.forEach(p => {
        const pt = this._map.latLngToContainerPoint([p.lat, p.lng]);
        const g = threshold && groups.find(gr => Math.hypot(gr.pt.x - pt.x, gr.pt.y - pt.y) < threshold);
        if (g) g.items.push(p); else groups.push({ pt, items: [p] });
      });

      groups.sort((a, b) => {
        const pa = a.items[0], pb = b.items[0];
        const sa = sel && pa.id === sel ? 1 : 0, sb = sel && pb.id === sel ? 1 : 0;
        return (sb - sa) || ((pb.order || 0) - (pa.order || 0));
      });
      // Cards are 78×98, so two nearby pins would occlude each other. Each card is placed once,
      // lifting it further up its own stem until its box is clear of the cards already placed.
      const placed = [];
      // App chrome and the attribution corner are pre-occupied; cards must also stay inside the viewport.
      const box = this.getBoundingClientRect();
      placed.push({ x: 0, y: 0, w: box.width, h: 150 });
      placed.push({ x: 0, y: box.height - 34, w: 200, h: 34 });
      const inside = (r) => r.x >= 4 && r.y >= 4 && r.x + r.w <= box.width - 4 && r.y + r.h <= box.height - 4;
      const clear = (r) => !placed.some(q => r.x < q.x + q.w && q.x < r.x + r.w && r.y < q.y + q.h && q.y < r.y + r.h);

      groups.forEach(g => {
        if (g.items.length > 1) {
          const lat = g.items.reduce((a, p) => a + p.lat, 0) / g.items.length;
          const lng = g.items.reduce((a, p) => a + p.lng, 0) / g.items.length;
          const dots = [...new Set(g.items.map(p => p.by))]
            .map(b => `<i style="background:${PERSON[b] || GOLD}"></i>`).join('');
          const icon = L.divIcon({
            className: '', iconSize: [56, 56], iconAnchor: [28, 28],
            html: `<div class="pmn-cl"><div class="pmn-cl-b">${dots}<span>${g.items.length}</span></div></div>`
          });
          L.marker([lat, lng], { icon, keyboard: false })
            .on('click', (e) => { L.DomEvent.stop(e); this._map.flyTo([lat, lng], Math.min(z + 2, 17), { duration: .6 }); })
            .addTo(this._markers);
          return;
        }
        const p = g.items[0];
        const locked = p.state === 'locked';
        const pc = TYPE_COLOR[p.type] || GOLD;
        const per = (p.by || '').slice(0, 1).toUpperCase();
        const esc = (s) => String(s || '').replace(/[<>&"]/g, '');
        const glyph = `<svg viewBox="0 0 18 18">${GLYPH[p.type] || GLYPH.memory}</svg>`;
        const pt = g.pt;
        let stemH = -1;
        for (const cand of [12, 130]) {
          const r = { x: pt.x - 39, y: pt.y - (98 + cand + 4), w: 78, h: 98 };
          if (inside(r) && clear(r)) { stemH = cand; placed.push(r); break; }
        }
        const asCard = stemH >= 0;
        const totalH = 98 + Math.max(stemH, 0) + 8;
        let icon;
        if (asCard) {
          const cls = ['pmn-c', sel === p.id ? 'is-sel' : '', locked ? 'is-locked' : '', p.state === 'ready' ? 'is-ready' : '',
            p.isNew ? 'is-new' : ''].filter(Boolean).join(' ');
          const photo = (typeof window.imageSlotSrc === 'function' && window.imageSlotSrc('pn-night-' + p.id)) || '';
          const art = locked
            ? `${glyph}<div class="pmn-c-scrim"></div>`
            : (photo ? `<img class="pmn-c-ph" src="${photo}" alt="">` : glyph);
          const meta = locked ? (p.state === 'ready' ? 'M\u1edf \u0111\u01b0\u1ee3c b\u00e2y gi\u1edd' : 'Ch\u01b0a m\u1edf') : (p.when || '');
          icon = L.divIcon({
            className: '', iconSize: [94, totalH], iconAnchor: [47, totalH - 4],
            html: `<div class="${cls}" style="--pc:${pc};height:${totalH}px">
                     <div class="pmn-c-b pmn-c-b2"></div>
                     <div class="pmn-c-b pmn-c-b1"></div>
                     <div class="pmn-c-f">
                       <div class="pmn-c-img">${art}</div>
                       <span class="pmn-c-au">${esc(p.byInitial || per)}</span>
                       <div class="pmn-c-txt">
                         <span class="pmn-c-ty"><i></i><span>${esc(TYPE_LABEL[p.type] || '')}</span></span>
                         <span class="pmn-c-t">${esc(p.title)}</span>
                         <span class="pmn-c-m">${esc(meta)}</span>
                       </div>
                     </div>
                     <div class="pmn-c-stem" style="height:${stemH}px"></div>
                     <div class="pmn-c-dot" style="top:${98 + stemH}px"></div>
                   </div>`
          });
        } else {
          placed.push({ x: pt.x - 23, y: pt.y - 34, w: 46, h: 46 });
          const cls = ['pmn', sel === p.id ? 'is-sel' : '', locked ? 'is-locked' : '',
            p.state === 'ready' ? 'is-ready' : '', p.isNew ? 'is-new' : ''].filter(Boolean).join(' ');
          icon = L.divIcon({
            className: '', iconSize: [46, 46], iconAnchor: [23, 34],
            html: `<div class="${cls}" style="--pc:${pc}">
                     <div class="pmn-glow"></div>
                     <div class="pmn-body">${glyph}</div>
                     <div class="pmn-tail"></div>
                     <div class="pmn-label">${esc(p.title)}</div>
                   </div>`
          });
        }
        L.marker([p.lat, p.lng], { icon, keyboard: false, zIndexOffset: sel === p.id ? 600 : 0 })
          .on('click', (e) => { L.DomEvent.stop(e); this._emit({ kind: 'select', id: p.id }); })
          .addTo(this._markers);
      });
    }

    /* THREAD — not a route. Pins are read in the order they were made; every consecutive pair is
       one length of thread. Where the pair crosses between the two people the thread is solid and
       lit; where the same person added twice in a row it runs thin and dashed. The thread is what
       passes between them, so its weight is a record of turn-taking, not of travel. */
    _drawWeave(pins) {
      const style = this.getAttribute('data-style') || 'path';
      if (style === 'orbit') return this._drawOrbit(pins);
      if (style === 'bloom') return this._drawBloom(pins);
      return this._drawThread(pins);
    }

    _centre(pins) {
      const la = pins.reduce((n, p) => n + p.lat, 0) / pins.length;
      const ln = pins.reduce((n, p) => n + p.lng, 0) / pins.length;
      return [la, ln];
    }

    /* ORBIT — the same pins read as distance from a shared centre: one ring per turn taken,
       pins sitting on the ring they were added in. */
    _drawOrbit(pins) {
      const L = window.L, W = this._weave, c = this._centre(pins);
      const o = [...pins].sort((a, b) => (a.order || 0) - (b.order || 0));
      const far = Math.max(...o.map(p => Math.hypot(p.lat - c[0], (p.lng - c[1]) * .55))) || .01;
      o.forEach((p, i) => {
        const r = far * (0.34 + 0.66 * ((i + 1) / o.length));
        const ring = [];
        for (let a = 0; a <= 64; a++) {
          const t = a / 64 * Math.PI * 2;
          ring.push([c[0] + Math.sin(t) * r, c[1] + Math.cos(t) * r / .55]);
        }
        L.polyline(ring, { color: GOLD, weight: 1, opacity: p.by === o[0].by ? .2 : .3, dashArray: '3 7', interactive: false }).addTo(W);
        L.polyline([[c[0], c[1]], [p.lat, p.lng]], { color: GOLD, weight: 1, opacity: .16, interactive: false }).addTo(W);
      });
      L.circleMarker(c, { radius: 3.4, color: GOLD, weight: 1, fillColor: GOLD, fillOpacity: .5, interactive: false }).addTo(W);
    }

    /* BLOOM — the same pins read as growth from one root: each pin a petal stem off the centre,
       thicker where the turn passed between the two people. */
    _drawBloom(pins) {
      const L = window.L, W = this._weave, c = this._centre(pins);
      const o = [...pins].sort((a, b) => (a.order || 0) - (b.order || 0));
      o.forEach((p, i) => {
        const a = [c[0], c[1]], b = [p.lat, p.lng];
        const cross = i > 0 && o[i - 1].by !== p.by;
        const sag = (i % 2 ? 1 : -1) * .18;
        const ctrl = [(a[0] + b[0]) / 2 + (b[1] - a[1]) * sag, (a[1] + b[1]) / 2 - (b[0] - a[0]) * sag];
        const curve = [];
        for (let k = 0; k <= 22; k++) {
          const t = k / 22, u = 1 - t;
          curve.push([u * u * a[0] + 2 * u * t * ctrl[0] + t * t * b[0], u * u * a[1] + 2 * u * t * ctrl[1] + t * t * b[1]]);
        }
        L.polyline(curve, { color: GOLD, weight: cross ? 6 : 4, opacity: .07, lineCap: 'round', interactive: false }).addTo(W);
        L.polyline(curve, { color: GOLD, weight: cross ? 1.6 : 1, opacity: cross ? .5 : .28, lineCap: 'round', interactive: false }).addTo(W);
      });
      L.circleMarker(c, { radius: 4.6, color: GOLD, weight: 0, fillColor: GOLD, fillOpacity: .22, interactive: false }).addTo(W);
      L.circleMarker(c, { radius: 2, color: GOLD, weight: 0, fillColor: GOLD, fillOpacity: .7, interactive: false }).addTo(W);
    }

    _drawThread(pins) {
      const L = window.L, W = this._weave;
      const o = [...pins].sort((a, b) => (a.order || 0) - (b.order || 0));
      if (o.length < 2) return;
      const quad = (a, b, c, n) => {
        const out = [];
        for (let i = 0; i <= n; i++) {
          const t = i / n, u = 1 - t;
          out.push([u * u * a[0] + 2 * u * t * b[0] + t * t * c[0], u * u * a[1] + 2 * u * t * b[1] + t * t * c[1]]);
        }
        return out;
      };
      for (let i = 0; i < o.length - 1; i++) {
        const a = [o[i].lat, o[i].lng], b = [o[i + 1].lat, o[i + 1].lng];
        const cross = o[i].by !== o[i + 1].by;
        const sag = (i % 2 ? 1 : -1) * (cross ? .22 : .13);
        const ctrl = [(a[0] + b[0]) / 2 + (b[1] - a[1]) * sag, (a[1] + b[1]) / 2 - (b[0] - a[0]) * sag];
        const curve = quad(a, ctrl, b, 22);
        if (cross) {
          L.polyline(curve, { color: GOLD, weight: 9, opacity: .07, lineCap: 'round', interactive: false }).addTo(W);
          L.polyline(curve, { color: GOLD, weight: 1.7, opacity: .58, lineCap: 'round', smoothFactor: .3, interactive: false }).addTo(W);
          L.circleMarker(curve[11], { radius: 1.9, color: GOLD, weight: 0, fillColor: GOLD, fillOpacity: .7, interactive: false }).addTo(W);
        } else {
          L.polyline(curve, { color: GOLD, weight: 1.1, opacity: .26, dashArray: '2 6', lineCap: 'round', interactive: false }).addTo(W);
        }
      }
    }
  }

  if (!customElements.get('pinus-map-night')) customElements.define('pinus-map-night', PinusMapNight);
})();
