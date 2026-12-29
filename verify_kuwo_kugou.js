// 验证酷我(MINFO 档位)/酷狗(sqhash 等)搜索是否返回 flac 档
const https = require('https');
function get(url, headers) {
  return new Promise((res) => {
    const req = https.get(url, { rejectUnauthorized: false, timeout: 15000, headers: headers || {} }, (r) => {
      let d = ''; r.on('data', c => d += c); r.on('end', () => res({ status: r.statusCode, body: d }));
    });
    req.on('timeout', () => { req.destroy(); res({ status: -1, body: 'TIMEOUT' }); });
    req.on('error', e => res({ status: -2, body: 'ERR:' + e.message }));
  });
}
(async () => {
  const enc = encodeURIComponent('此去半生');
  const ku = 'https://www.kuwo.cn/search/searchMusicBykeyWord?vipver=1&client=kt&ft=music&cluster=0&strategy=2012&encoding=utf8&rformat=json&mobi=1&issubtitle=1&show_copyright_off=1&pn=0&rn=10&all=' + enc;
  const r1 = await get(ku, { 'User-Agent': 'Mozilla/5.0', 'Referer': 'https://www.kuwo.cn/' });
  console.log('=== 酷我 status=' + r1.status + ' len=' + r1.body.length + ' ===');
  try {
    const j = JSON.parse(r1.body);
    const a = j.abslist || [];
    console.log('abslist=' + a.length);
    if (a[0]) { console.log('name=' + a[0].SONGNAME); console.log('MINFO=' + String(a[0].MINFO).slice(0, 300)); }
  } catch (e) { console.log('parse err ' + e.message + ' head=' + r1.body.slice(0, 150)); }

  const kg = 'https://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=' + enc + '&page=1&pagesize=10&showtype=1';
  const r2 = await get(kg, { 'User-Agent': 'Mozilla/5.0' });
  console.log('=== 酷狗 status=' + r2.status + ' len=' + r2.body.length + ' ===');
  try {
    const j = JSON.parse(r2.body);
    const info = (j.data && j.data.info) || [];
    console.log('info=' + info.length);
    if (info[0]) {
      const s = info[0];
      console.log('name=' + s.songname + ' hash=' + s.hash + ' filesize=' + s.filesize +
        ' sqhash=' + s.sqhash + ' sqfilesize=' + s.sqfilesize + ' size_320=' + s['320hash'] +
        ' pay_type_sq=' + s.pay_type_sq + ' privilege=' + s.privilege);
    }
  } catch (e) { console.log('parse err ' + e.message + ' head=' + r2.body.slice(0, 150)); }
})();