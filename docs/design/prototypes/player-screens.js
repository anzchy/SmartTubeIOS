/* PROTOTYPE — throwaway. The iPhone embed-player screens (issue #34), drawn once and used by both
   player-lock-prototype.html (interactive) and journey-b.html (static cards), so the two cannot drift apart.
   The player itself is always black; the More sheet follows light/dark via <html data-mode="light|dark">.
   PlayerScreens.portrait(state) / .landscape(state) return HTML for a .plp / .pll frame.
   state: { playing, time, locked, unlockHidden, clean, offer:'skip'|'undo'|null,
            menu:null|'root'|'speed'|'sleep', skipRow:null|'on'|'off', signedIn, like:null|'like'|'dislike',
            loop, speed, sleep } */
(function () {
const s = (body) => `<svg viewBox="0 0 24 24" aria-hidden="true">${body}</svg>`;
// Each icon names its SF Symbol / AppSymbol case.
const I = {
  back:    s('<path d="M15 5l-7 7 7 7"/>'),                                                                  // chevron.left (chevronLeft)
  more:    s('<circle class="f" cx="6" cy="12" r="1.8"/><circle class="f" cx="12" cy="12" r="1.8"/><circle class="f" cx="18" cy="12" r="1.8"/>'), // ellipsis (more)
  play:    s('<path class="f" d="M8 5l11 7-11 7z"/>'),                                                       // play.fill (play)
  pause:   s('<rect class="f" x="6" y="5" width="4" height="14" rx="1"/><rect class="f" x="14" y="5" width="4" height="14" rx="1"/>'), // pause.fill (pause)
  back10:  s('<path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 4v4h4"/><text x="12" y="15">10</text>'),         // gobackward.10 (seekBack)
  fwd30:   s('<path d="M20 12a8 8 0 1 1-2.4-5.7"/><path d="M20 4v4h-4"/><text x="12" y="15">30</text>'),      // goforward.30 (seekForward)
  lock:    s('<rect class="f" x="5" y="10.5" width="14" height="10.5" rx="2.5"/><path d="M8 11V7.5a4 4 0 0 1 8 0V11"/>'),   // lock.fill (touchLock)
  unlock:  s('<rect class="f" x="5" y="10.5" width="14" height="10.5" rx="2.5"/><path d="M8 11V7a4 4 0 0 1 7.6-1.7"/>'),    // lock.open.fill (touchUnlock)
  skip:    s('<path d="M6 5l7 7-7 7"/><path d="M18 5v14"/>'),                                                // chevron.forward.to.line (skipSegment, to change)
  undo:    s('<path d="M9 14l-5-5 5-5"/><path d="M4 9h10a6 6 0 0 1 0 12h-3"/>'),                             // arrow.uturn.backward (undoSkip)
  flag:    s('<path d="M5 21V4h11l-2 4 2 4H5"/>'),                                                           // flag (reportSegment)
  speed:   s('<path d="M4 17a9 9 0 1 1 16 0"/><path d="M12 14l4-5"/>'),                                      // speedometer (speed)
  prev:    s('<path class="f" d="M19 5L8 12l11 7z"/><path d="M5 5v14"/>'),                                   // backward.end.fill (previousTrack)
  next:    s('<path class="f" d="M5 5l11 7-11 7z"/><path d="M19 5v14"/>'),                                   // forward.end.fill (nextTrack)
  like:    s('<path d="M7 11v9H4v-9zM7 11l4-8a2 2 0 0 1 3 2l-1 5h6a2 2 0 0 1 2 2l-2 7a2 2 0 0 1-2 1H7"/>'),   // hand.thumbsup (thumbsUp)
  dislike: s('<path d="M17 13V4h3v9zM17 13l-4 8a2 2 0 0 1-3-2l1-5H5a2 2 0 0 1-2-2l2-7a2 2 0 0 1 2-1h10"/>'),  // hand.thumbsdown (thumbsDown)
  moon:    s('<path d="M20 14A8 8 0 1 1 10 4a6 6 0 0 0 10 10z"/>'),                                          // moon.zzz (sleepTimer)
  share:   s('<path d="M12 3v12M7 8l5-5 5 5M5 13v7h14v-7"/>'),                                               // square.and.arrow.up (share)
  chat:    s('<path d="M4 5h16v11H9l-5 4z"/>'),                                                              // bubble.left.and.bubble.right (comments)
  list:    s('<path d="M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01"/>'),                               // list.bullet.rectangle (chapters)
  loop:    s('<path d="M17 2l3 3-3 3M4 11V9a4 4 0 0 1 4-4h12M7 22l-3-3 3-3M20 13v2a4 4 0 0 1-4 4H4"/>'),      // repeat (loop, to add)
  check:   s('<path d="M5 12.5l4.5 4.5L19 7"/>'),                                                            // checkmark
  chev:    s('<path d="M9 5l7 7-7 7"/>'),                                                                    // chevron.right
};

const css = `
.plp,.pll{position:relative;overflow:hidden;background:#000;color:#f1f1f1;font:15px/1.35 -apple-system,"PingFang SC",system-ui,sans-serif;user-select:none;-webkit-user-select:none}
.plp{width:393px;height:852px}.pll{width:852px;height:393px}
.plp *,.pll *{box-sizing:border-box}
.plp svg,.pll svg{width:var(--ic,24px);height:var(--ic,24px);flex:none;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;pointer-events:none}
.plp svg .f,.pll svg .f{fill:currentColor;stroke:none}
.plp svg text,.pll svg text{fill:currentColor;stroke:none;font:700 7.5px system-ui;text-anchor:middle}
.pl-status{position:absolute;left:0;right:0;top:0;display:flex;justify-content:space-between;padding:18px 34px 0;font-weight:600}
.pl-home{position:absolute;left:50%;bottom:8px;width:134px;height:5px;border-radius:3px;background:#f1f1f1;opacity:.8;transform:translateX(-50%)}
.pl-title{position:absolute;left:20px;right:20px;top:62px}
.pl-title b{display:block;font-weight:600;font-size:17px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pl-title span{color:#aaa;font-size:14px}
.pl-embed{position:absolute;overflow:hidden;background:linear-gradient(135deg,#27405e 0%,#5a3a6b 55%,#b0573f 100%)}
.pl-embed .sun{position:absolute;left:62%;top:22%;width:18%;aspect-ratio:1;border-radius:50%;background:radial-gradient(#ffe9a8,#f5a84a 70%,transparent 72%)}
.pl-embed .hill{position:absolute;left:-10%;bottom:-30%;width:75%;height:70%;border-radius:50%;background:#1d2c3a}
.pl-embed .tag{position:absolute;left:8px;top:6px;font-size:10px;font-weight:600;background:#0008;padding:0 6px;border-radius:3px}
.pl-embed .bar{position:absolute;left:12px;right:12px;bottom:40px;height:3px;background:#fff6}
.pl-embed .bar i{display:block;height:100%;background:#f03}
/* controls: the <button> is the hit area (>= 44 pt), the inner span is what you see */
.pl-c{position:absolute;display:grid;place-items:center;padding:0;border:0;background:none;color:#f1f1f1;font:inherit;cursor:pointer}
.pl-c>span{display:flex;align-items:center;justify-content:center;gap:6px;border-radius:999px}
.pl-c.fill>span{background:rgba(255,255,255,.18)}
.pl-c.offer>span{background:#f1f1f1;color:#0f0f0f}
.pl-cap{height:44px;padding:0 14px;border-radius:22px;border:0;display:inline-flex;align-items:center;gap:6px;font:600 13px -apple-system,"PingFang SC",system-ui,sans-serif;white-space:nowrap;cursor:pointer;--ic:18px}
.pl-prompt{position:absolute;right:16px;display:flex;align-items:center;gap:8px}
.pl-prompt .pl-cap{background:rgba(255,255,255,.18);color:#fff}
.pl-prompt .flag{width:44px;height:44px;display:grid;place-items:center;padding:0;border:0;background:none;color:#fff;cursor:pointer}
.pl-prompt .flag span{width:32px;height:32px;border-radius:50%;background:rgba(255,255,255,.18);display:grid;place-items:center;--ic:16px}
.pl-unlock{transition:opacity .2s,visibility 0s}
.pl-unlock.pl-cap,.pl-unlock>span{background:rgba(255,255,255,.4);color:#fff}
.pl-unlock.gone{opacity:0;visibility:hidden;transition:opacity .2s,visibility 0s .2s}
/* "Show unlock": for keyboard and assistive input while Unlock is hidden; invisible until focused */
.pl-show{position:absolute;opacity:0;pointer-events:none;background:#fff;color:#0f0f0f}
.pl-show:focus{opacity:1;pointer-events:auto}
.plp button:focus-visible,.pll button:focus-visible{outline:2px solid #3ea6ff;outline-offset:2px}
/* More: system inset-grouped list, no custom background in Swift, so it follows the app theme */
.pl-sheet{--sg:#f2f2f7;--sc:#fff;--st:#0f0f0f;--st2:#606060;--ss:#e5e5e5;--sa:#065fd4;position:absolute;left:0;right:0;bottom:0;background:var(--sg);color:var(--st);display:flex;flex-direction:column;--ic:20px}
[data-mode=dark] .pl-sheet{--sg:#1c1c1e;--sc:#2c2c2e;--st:#f1f1f1;--st2:#aaa;--ss:#3f3f3f;--sa:#3ea6ff}
.plp .pl-sheet{border-radius:16px 16px 0 0}
.pll .pl-sheet{top:0;padding:0 59px}
.pl-grab{width:36px;height:5px;border-radius:3px;background:var(--st2);opacity:.5;margin:6px auto 0;flex:none}
.pl-head{display:flex;align-items:center;justify-content:space-between;padding:4px 12px 0;min-height:48px;flex:none}
.pl-head button{min-width:44px;min-height:44px;border:0;background:none;color:var(--sa);font:600 16px -apple-system,"PingFang SC",system-ui,sans-serif;cursor:pointer;display:grid;place-items:center}
.pl-list{overflow-y:auto;padding:4px 16px 28px;scrollbar-width:thin}
.pl-sec{background:var(--sc);border-radius:12px;overflow:hidden;margin-bottom:14px}
.pl-row{display:flex;align-items:center;gap:14px;width:100%;min-height:44px;padding:0 16px;border:0;background:none;color:var(--sa);font:16px -apple-system,"PingFang SC",system-ui,sans-serif;text-align:left;cursor:pointer}
.pl-row+.pl-row{border-top:1px solid var(--ss)}
.pl-row .end{margin-left:auto;color:var(--st2);display:flex;align-items:center;gap:6px;--ic:16px}
.pl-row .end.on{color:var(--sa)}
.pl-row:disabled{color:var(--st2);opacity:.55;cursor:default}
.pl-row.on svg:first-child path{fill:currentColor}
`;
document.head.insertAdjacentHTML('beforeend', `<style>${css}</style>`);

// Sizes in pt (issue #34 §1, §3, §4).
const D = { play:48, seek:48, seekOffset:90, gapVideo:24, gapPrompt:12, edgeInset:22, unlockH:44, railIcon:38, railGap:31, hit:44 };
const LENGTH = 1122;

const ctl = (cls, label, act, x, y, d, ic, icon) => {
  const hit = Math.max(D.hit, d);
  return `<button class="pl-c ${cls}" data-act="${act}" aria-label="${label}" style="left:${x-hit/2}px;top:${y-hit/2}px;width:${hit}px;height:${hit}px;--ic:${ic}px"><span style="width:${d}px;height:${d}px">${icon}</span></button>`;
};
const embed = (st, l, t, w, h) => `<div class="pl-embed" data-embed style="left:${l}px;top:${t}px;width:${w}px;height:${h}px"><div class="sun"></div><div class="hill"></div>
  <span class="tag">YouTube 嵌入（WKWebView）</span><div class="bar"><i style="width:${Math.max(1, (st.time ?? 45)/LENGTH*100)}%"></i></div></div>`;
const playPause = st => st.playing === false ? ['播放', I.play] : ['暂停', I.pause];

const SPEEDS = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2];
const SLEEP = [null, 15, 30, 45, 60];
function sheet(st, o, style) {
  const row = (act, icon, label, opt = {}) =>
    `<button class="pl-row ${opt.on ? 'on' : ''}" data-act="${act}" ${opt.off ? 'disabled' : ''}${opt.checked !== undefined ? ` aria-pressed="${opt.checked}"` : ''}>${icon}<span>${label}</span>${opt.end ? `<span class="end ${opt.checked ? 'on' : ''}">${opt.end}</span>` : ''}</button>`;
  const sec = rows => { const r = rows.filter(Boolean); return r.length ? `<div class="pl-sec">${r.join('')}</div>` : ''; };
  const speed = st.speed ?? 1, sleep = st.sleep ?? null;
  let body;
  if (st.menu === 'speed') body = sec(SPEEDS.map(v => row('speed:' + v, '', v === 1 ? '正常' : v + '×', { checked: v === speed, end: v === speed ? I.check : '' })));
  else if (st.menu === 'sleep') body = sec(SLEEP.map(v => row('sleep:' + v, '', v ? v + ' 分钟' : '关闭', { checked: v === sleep, end: v === sleep ? I.check : '' })));
  else body = [
    sec([o === 'p' && row('lock', I.lock, '锁定控制')]),
    sec([st.skipRow && row('skip', I.skip, '跳过赞助', { off: st.skipRow === 'off' })]),
    sec([row('page:speed', I.speed, '播放速度', { end: (speed === 1 ? '正常' : speed + '×') + I.chev }), row('visual:上一个视频', I.prev, '上一个视频', { off: true }), row('visual:下一个视频', I.next, '下一个视频')]),
    st.signedIn ? sec([row('like', I.like, '赞', { on: st.like === 'like', checked: st.like === 'like' }), row('dislike', I.dislike, '踩', { on: st.like === 'dislike', checked: st.like === 'dislike' })]) : '',
    sec([row('page:sleep', I.moon, '睡眠定时器', { end: (sleep ? sleep + ' 分钟' : '关闭') + I.chev }), row('visual:分享', I.share, '分享'), row('visual:评论', I.chat, '评论'), row('visual:章节', I.list, '章节'),
      row('loop', I.loop, '循环播放', { checked: !!st.loop, end: st.loop ? I.check : '' })]),
  ].join('');
  const sub = st.menu !== 'root';
  return `<div class="pl-sheet" role="dialog" aria-label="更多" style="${style}">${o === 'p' ? '<div class="pl-grab"></div>' : ''}
    <div class="pl-head">${sub ? `<button data-act="page:root" aria-label="返回">${I.back}</button>` : '<span></span>'}<button data-act="done">完成</button></div>
    <div class="pl-list">${body}</div></div>`;
}

function portrait(st) {
  const W = 393, vTop = 120, vH = Math.round(W*9/16), cx = W/2, rowY = vTop + vH + D.gapVideo + D.play/2;
  const [ppLabel, ppIcon] = playPause(st);
  const head = `<div class="pl-status"><span>9:41</span><span>●●● ◔</span></div><div class="pl-home"></div>`;
  if (st.locked) return head + embed(st, 0, vTop, W, vH) +
    `<button class="pl-cap pl-unlock ${st.unlockHidden ? 'gone' : ''}" data-act="unlock" style="position:absolute;left:${cx}px;top:${rowY-D.unlockH/2}px;transform:translateX(-50%)">${I.unlock}解锁控制</button>` +
    (st.unlockHidden ? `<button class="pl-cap pl-show" data-act="show" style="left:16px;top:${rowY+60}px">显示解锁按钮</button>` : '');
  const offer = st.offer && `<div class="pl-prompt" style="top:${rowY + D.play/2 + D.gapPrompt}px">
      <button class="flag" data-act="report" aria-label="报告片段有误"><span>${I.flag}</span></button>
      ${st.offer === 'skip' ? `<button class="pl-cap" data-act="skip">${I.skip}跳过赞助</button>` : `<button class="pl-cap" data-act="undo">${I.undo}已跳过赞助 — 撤销</button>`}</div>`;
  return head + `<div class="pl-title"><b>All Code Is Slop (Except Mine) — Lauren Tan</b><span>AI Engineer</span></div>` + embed(st, 0, vTop, W, vH) +
    ctl('', '返回', 'back', D.edgeInset, rowY, D.hit, 22, I.back) +
    ctl('fill', '后退 10 秒', 'seek:-10', cx - D.seekOffset, rowY, D.seek, 24, I.back10) +
    ctl('fill', ppLabel, 'play', cx, rowY, D.play, 26, ppIcon) +
    ctl('fill', '前进 30 秒', 'seek:30', cx + D.seekOffset, rowY, D.seek, 24, I.fwd30) +
    ctl('', '更多', 'more', W - D.edgeInset, rowY, D.hit, 24, I.more) +
    (offer || '') + (st.menu ? sheet(st, 'p', `top:${vTop + vH}px`) : '');
}

function landscape(st) {
  const x = 804, cy = 393/2, step = D.railIcon + D.railGap, y = i => cy + (i - 1.5)*step, end = 357;
  const [ppLabel, ppIcon] = playPause(st);
  const base = `<div class="pl-home"></div>` + embed(st, 56, 0, 699, 393);
  if (st.menu) return sheet(st, 'l', '');     // opaque full-screen cover: the embed is not visible underneath
  if (st.locked) return base + ctl('pl-unlock ' + (st.unlockHidden ? 'gone' : ''), '解锁控制', 'unlock', x, cy, D.railIcon, 22, I.unlock) +
    (st.unlockHidden ? `<button class="pl-cap pl-show" data-act="show" aria-label="显示解锁按钮" style="left:760px;top:${cy+60}px;padding:0 10px">显示解锁</button>` : '');
  const offer = st.offer && (st.offer === 'skip'
    ? ctl('offer', '跳过赞助', 'skip', x, end, D.railIcon, 20, I.skip)
    : ctl('offer', '已跳过赞助，撤销', 'undo', x, end, D.railIcon, 20, I.undo));
  if (st.clean) return base + (offer || '');
  return base +
    ctl('', '返回列表', 'back', x, 36, D.hit, 22, I.back) +
    ctl('fill', '后退 10 秒', 'seek:-10', x, y(0), D.railIcon, 24, I.back10) +
    ctl('fill', ppLabel, 'play', x, y(1), D.railIcon, 22, ppIcon) +
    ctl('fill', '前进 30 秒', 'seek:30', x, y(2), D.railIcon, 24, I.fwd30) +
    ctl('fill', '锁定控制', 'lock', x, y(3), D.railIcon, 20, I.lock) +
    (offer || ctl('', '更多', 'more', x, end, D.hit, 22, I.more));
}

window.PlayerScreens = { portrait, landscape, icons: I };
})();
