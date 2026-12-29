// 诊断第三方无损接口连通性（网易 qinglvai/haitangw、QQ vkeys）
const https = require('https');
function get(url) {
  return new Promise((res) => {
    const req = https.get(url, { rejectUnauthorized: false, timeout: 12000 }, (r) => {
      let d = '';
      r.on('data', (c) => d += c);
      r.on('end', () => res({ status: r.statusCode, body: d }));
    });
    req.on('timeout', () => { req.destroy(); res({ status: -1, body: 'TIMEOUT' }); });
    req.on('error', (e) => res({ status: -2, body: 'ERR:' + e.message }));
  });
}
(async () => {
  const tests = [
    ['qinglvai-lossless', 'https://music.qinglvai.top/api/index.php?route=/music/url&id=186016&level=lossless&use=play&source=netease'],
    ['qinglvai-jymaster', 'https://music.qinglvai.top/api/index.php?route=/music/url&id=186016&level=jymaster&use=play&source=netease'],
    ['haitangw-wy', 'https://musicapi.haitangw.net/music/wy.php?id=186016&level=jymaster&type=json'],
    ['vkeys-qq', 'https://api.vkeys.cn/music/tencent/song/link?mid=0039MnYb0qxYhV&quality=10'],
  ];
  for (const [name, url] of tests) {
    const r = await get(url);
    console.log('=== ' + name + ' ===');
    console.log('status=' + r.status);
    console.log('body=' + String(r.body).slice(0, 300));
    console.log('');
  }
})();