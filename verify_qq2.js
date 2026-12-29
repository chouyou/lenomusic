// 验证免 QIMEI 的 QQ 搜索接口 client_search_cp
const https = require('https');
function get(url) {
  return new Promise((res) => {
    const req = https.get(url, {
      rejectUnauthorized: false, timeout: 15000,
      headers: { 'User-Agent': 'Mozilla/5.0', 'Referer': 'https://y.qq.com/portal/player.html' }
    }, (r) => {
      let d = ''; r.on('data', c => d += c); r.on('end', () => res({ status: r.statusCode, body: d }));
    });
    req.on('timeout', () => { req.destroy(); res({ status: -1, body: 'TIMEOUT' }); });
    req.on('error', e => res({ status: -2, body: 'ERR:' + e.message }));
  });
}
(async () => {
  const kw = encodeURIComponent('此去半生');
  const url = 'https://c.y.qq.com/soso/fcgi-bin/client_search_cp?format=json&p=1&n=10&w=' + kw + '&t=0';
  const r = await get(url);
  console.log('status=' + r.status + ' len=' + r.body.length);
  let text = r.body.trim();
  // 可能被 callback(...) 包裹
  if (text.startsWith('callback(')) {
    text = text.substring('callback('.length);
    if (text.endsWith(')')) text = text.substring(0, text.length - 1);
  }
  try {
    const j = JSON.parse(text);
    const list = j.data && j.data.song && j.data.song.list;
    console.log('count=' + (list ? list.length : 'none') + ' totalnum=' + (j.data && j.data.song && j.data.song.totalnum));
    if (list && list[0]) {
      const s = list[0];
      console.log('songmid=' + s.songmid + ' name=' + s.songname + ' interval=' + s.interval +
        ' albummid=' + s.albummid + ' albumname=' + s.albumname +
        ' singer=' + (s.singer && s.singer[0] && s.singer[0].name));
    }
  } catch (e) {
    console.log('parse err ' + e.message + ' head=' + r.body.slice(0, 200));
  }
})();