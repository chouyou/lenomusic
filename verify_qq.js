// 验证 QQ 全链路：musicu.fcg 搜索(带 FALLBACK_Q36) → vkeys 取 flac
const https = require('https');
function post(url, body) {
  return new Promise((res) => {
    const u = new URL(url);
    const req = https.request({
      host: u.host, path: u.pathname + u.search, method: 'POST',
      headers: { 'Content-Type': 'application/json', 'User-Agent': 'Mozilla/5.0', 'Referer': 'https://y.qq.com/', 'Origin': 'https://y.qq.com' },
      rejectUnauthorized: false, timeout: 15000
    }, (r) => { let d = ''; r.on('data', c => d += c); r.on('end', () => res({ status: r.statusCode, body: d })); });
    req.on('timeout', () => { req.destroy(); res({ status: -1, body: 'TIMEOUT' }); });
    req.on('error', e => res({ status: -2, body: 'ERR:' + e.message }));
    req.write(body); req.end();
  });
}
function get(url) {
  return new Promise((res) => {
    const req = https.get(url, { rejectUnauthorized: false, timeout: 15000, headers: { 'User-Agent': 'Mozilla/5.0' } }, (r) => {
      let d = ''; r.on('data', c => d += c); r.on('end', () => res({ status: r.statusCode, body: d }));
    });
    req.on('timeout', () => { req.destroy(); res({ status: -1, body: 'TIMEOUT' }); });
    req.on('error', e => res({ status: -2, body: 'ERR:' + e.message }));
  });
}
const Q = '6c9d3cd110abca9b16311cee10001e717614';
function comm(ct) {
  return '{"ct":' + ct + ',"cv":13020508,"v":13020508,"QIMEI36":"' + Q + '","tmeAppID":"qqmusic","format":"json","inCharset":"-utf-8","outCharset":"-utf-8","uid":"3931641530"}';
}
(async () => {
  const mod = 'music.search.SearchCgiService';
  const meth = 'DoSearchForQQMusicMobile';
  const payload = '{"searchid":"12345678901234567890","query":"此去半生","search_type":0,"num_per_page":10,"page_num":1,"highlight":1,"grp":1}';
  const body = '{"comm":' + comm('11') + ',"' + mod + '.' + meth + '":{"module":"' + mod + '","method":"' + meth + '","param":' + payload + '}}';
  const r = await post('https://u.y.qq.com/cgi-bin/musicu.fcg?format=json', body);
  console.log('=== QQ 搜索 status=' + r.status + ' len=' + r.body.length + ' ===');
  let items = null;
  try {
    const j = JSON.parse(r.body);
    const k = mod + '.' + meth;
    items = j[k] && j[k].data && j[k].data.body && j[k].data.body.item_song;
    console.log('item_song count=' + (items ? items.length : 'none'));
  } catch (e) {
    console.log('parse err ' + e.message + ' head=' + r.body.slice(0, 200));
    return;
  }
  if (!items || items.length === 0) { console.log('搜索无结果'); return; }
  const m = items[0];
  console.log('first: mid=' + m.mid + ' name=' + m.name + ' size_flac=' + (m.file && m.file.size_flac) + ' size_320=' + (m.file && m.file.size_320mp3));
  const v = await get('https://api.vkeys.cn/music/tencent/song/link?mid=' + m.mid + '&quality=10');
  console.log('=== vkeys status=' + v.status + ' ===');
  try {
    const jv = JSON.parse(v.body);
    console.log('vkeys url=' + (jv.data && jv.data.url));
  } catch (e) { console.log('vkeys body head=' + v.body.slice(0, 200)); }
})();