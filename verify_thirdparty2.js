// 探测可用的网易无损第三方接口（node https.get 默认不跟随 302，可直接读 Location）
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
    ['baka-netease', 'https://api.baka.plus/meting/?server=netease&type=url&id=186016&br=350000'],
    ['injahow', 'https://api.injahow.cn/meting/?type=url&id=186016&server=netease'],
    ['imato', 'https://api.i-meto.com/meting/api?server=netease&type=url&id=186016'],
    ['haitangw-jymaster', 'https://musicapi.haitangw.net/music/wy.php?id=186016&level=jymaster&type=json'],
    ['haitangw-lossless', 'https://musicapi.haitangw.net/music/wy.php?id=186016&level=lossless&type=json'],
  ];
  for (const [name, url] of tests) {
    const x = await req(url);
    console.log('=== ' + name + ' ===');
    console.log('status=' + x.status);
    console.log('location=' + x.loc);
    console.log('body=' + String(x.body).slice(0, 250));
    console.log('');
  }
})();