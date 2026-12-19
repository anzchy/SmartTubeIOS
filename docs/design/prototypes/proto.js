// PROTOTYPE switcher — throwaway. ?variant=A|B|C|all  ?mode=dark|light  keys: ← → d
(function () {
  const q = new URLSearchParams(location.search), V = window.VARIANTS;
  const keys = Object.keys(V).concat(['all']);
  let v = q.get('variant') || 'A', mode = q.get('mode') || 'dark';
  if (!keys.includes(v)) v = 'A';
  const stage = document.getElementById('stage');
  window.tabbar = function (on) {
    return '<div class="tabbar">' + [['Home', '⌂'], ['Search', '⌕'], ['Library', '▤'], ['Settings', '⚙']]
      .map(t => '<div class="tab ' + (t[0] === on ? 'on' : '') + '"><i>' + t[1] + '</i>' + t[0] + '</div>').join('') + '</div>';
  };
  function render() {
    document.documentElement.dataset.mode = mode; document.body.dataset.mode = mode;
    stage.innerHTML = '';
    (v === 'all' ? Object.keys(V) : [v]).forEach(k => {
      const c = document.createElement('div'); c.className = 'col';
      c.innerHTML = '<div class="cap">' + k + ' · ' + V[k].name + '</div><div class="phone"><div class="status"><span>9:41</span><span>●●● ▮</span></div><div class="scroll">' + V[k].html + '</div>' + window.tabbar(V[k].tab) + '</div>';
      stage.appendChild(c);
    });
    document.getElementById('lbl').textContent = v === 'all' ? 'ALL (side by side)' : v + ' — ' + V[v].name;
    document.getElementById('md').textContent = mode === 'dark' ? '☾ Dark' : '☀ Light';
    const u = new URL(location); u.searchParams.set('variant', v); u.searchParams.set('mode', mode); history.replaceState(null, '', u);
  }
  function step(d) { v = keys[(keys.indexOf(v) + d + keys.length) % keys.length]; render(); }
  function flip() { mode = mode === 'dark' ? 'light' : 'dark'; render(); }
  document.body.insertAdjacentHTML('beforeend', '<div id="sw"><button id="pv">◀</button><span id="lbl"></span><button id="nx">▶</button><button id="md"></button><a href="index.html">index</a></div>');
  document.getElementById('pv').onclick = () => step(-1);
  document.getElementById('nx').onclick = () => step(1);
  document.getElementById('md').onclick = flip;
  addEventListener('keydown', e => {
    if (/INPUT|TEXTAREA/.test(e.target.tagName)) return;
    if (e.key === 'ArrowLeft') step(-1); if (e.key === 'ArrowRight') step(1); if (e.key === 'd') flip();
  });
  render();
})();
