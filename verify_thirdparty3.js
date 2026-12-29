// 探测 baka meting（QQ/酷狗兜底）可用性
const https = require('https');
function req(url) {
  return new Promise((res) => {
    const r = https.get(url, { rejectUnauthorized: false, timeout: 12000 }, (resp) => {
      let d = '';
      resp.on('data', (c) => d += c);
      resp.on('end', () => res({ status: resp.statusCode, loc: resp.headers['location'] || '', body: d }));
    });
    r.on('timeout', () => { r.destroy(); res({ status: -1, loc: '', body: 'TIMEOUT' }); });
    r.on('error', (e) => res({ status: -2, loc: '', body: 'ERR:' + e.message }));
  });
}
(async () => {
  const tests = [
    ['baka-tencent', 'https://api.baka.plus/meting/?server=tencent&type=url&id=0039MnYb0qxYhV&br=999000'],
    ['baka-kugou', 'https://api.baka.plus/meting/?server=kugou&type=url&id=0039MnYb0qxYhV&br=2000'],
  ];
  for (const [name, url] of tests) {
    const x = await req(url);
    console.log('=== ' + name + ' ===');
    console.log('status=' + x.status);
    console.log('location=' + x.loc);
    console.log('body=' + String(x.body).slice(0, 200));
    console.log('');
  }
})();