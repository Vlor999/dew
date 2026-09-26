// Action popup: reports what chrome.tabs.query({active, currentWindow}) returns (active-tab semantics).
(async function () {
  const cur = await chrome.tabs.query({active: true, currentWindow: true});
  let w = null;
  try { w = await chrome.windows.getCurrent(); } catch (e) {}
  const r = {
    t: Date.now(),
    cur: cur.map(function (t) { return {id: t.id, url: t.url, title: t.title}; }),
    currentWindow: w ? {id: w.id, type: w.type} : null,
    popupSize: {w: innerWidth, h: innerHeight}
  };
  document.getElementById('o').textContent = JSON.stringify(r, null, 1);
  await chrome.storage.local.set({popupResult: r});
  const s = await chrome.storage.local.get('fixtureOrigin');
  if (s.fixtureOrigin) {
    try { await fetch(s.fixtureOrigin + '/__report?key=ext.popup', {method: 'POST', body: JSON.stringify(r)}); } catch (e) {}
  }
})();
