import { http } from '@kit.NetworkKit';
import { HttpClient, HttpResult } from './HttpClient';

/**
 * 第三方无损聚合接口 —— 迁移自源项目 thirdparty.leno（musicdl 口径）。
 *  网易：music.qinglvai.top(route=/music/url) → musicapi.haitangw.net 兜底
 *  QQ  ：api.vkeys.cn(music/tencent/song/link) → api.baka.plus/meting(tencent) 兜底
 *  酷狗：api.baka.plus/meting(kugou，302 读 Location)
 *
 * 每个源都有 probeXxx() 连通性探测：可用才逐首补齐；不可用则整体跳过，
 * 避免失败接口拖慢搜索（这是响应速度的关键保障）。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/148.0.0.0 Safari/537.36';

const NETEASE_LEVELS: string[] = ['jymaster', 'hires', 'lossless', 'exhigh', 'standard'];
const QQ_QUALITIES: number[] = [10, 9];   // 10=SQ无损(flac) → 9=HQ 兜底
const KUGOU_BRS: string[] = ['2000', '999000'];

interface QlvSong {
  url?: string;
  size?: number;
}

interface QlvData {
  song?: QlvSong;
}

interface QlvResp {
  code?: number;
  data?: QlvData;
}

interface UrlData {
  url?: string;
}

interface UrlResp {
  data?: UrlData;
}

export class FlacResult {
  url: string = '';
  format: string = '';
  sizeBytes: number = 0;

  valid(): boolean {
    return this.url !== '';
  }
}

export class ThirdParty {
  // 探测结果缓存：仅缓存“可用=true”（不可用每次搜索重探一次，接口恢复能自动启用）
  private static neteaseOk: boolean = false;
  private static vkeysOk: boolean = false;
  private static kugouOk: boolean = false;

  private static headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['User-Agent'] = UA;
    return h;
  }

  static extFromUrl(link: string): string {
    const low: string = link.toLowerCase();
    let p: string = low;
    const q: number = p.indexOf('?');
    if (q >= 0) {
      p = p.substring(0, q);
    }
    if (p.endsWith('.flac')) {
      return 'flac';
    }
    if (p.endsWith('.mp3')) {
      return 'mp3';
    }
    if (p.endsWith('.m4a')) {
      return 'm4a';
    }
    if (p.endsWith('.ogg')) {
      return 'ogg';
    }
    if (p.endsWith('.ape')) {
      return 'ape';
    }
    return '';
  }

  private static async resolveRedirect(api: string): Promise<string> {
    const resp: HttpResult = await HttpClient.getNoRedirect(api, ThirdParty.headers());
    let loc: string = '';
    const l: string | undefined = resp.header['location'];
    if (l !== undefined) {
      loc = l;
    }
    if (loc === '' && resp.body.startsWith('{')) {
      try {
        const j: UrlResp = JSON.parse(resp.body) as UrlResp;
        if (j.data !== undefined && j.data.url !== undefined) {
          loc = j.data.url;
        }
      } catch (e) {
        loc = '';
      }
    }
    if (!loc.startsWith('http') || loc === api) {
      return '';
    }
    return loc;
  }

  // ==================== 连通性探测（门控） ====================
  static async probeNetease(): Promise<boolean> {
    if (ThirdParty.neteaseOk) {
      return true;
    }
    const resp: HttpResult = await HttpClient.get(
      'https://music.qinglvai.top/api/index.php?route=/music/url&id=1&level=lossless&use=play&source=netease',
      ThirdParty.headers());
    const ok: boolean = resp.status === 200 && resp.body.startsWith('{');
    if (ok) {
      ThirdParty.neteaseOk = true;
    }
    return ok;
  }

  static async probeVkeys(): Promise<boolean> {
    if (ThirdParty.vkeysOk) {
      return true;
    }
    const resp: HttpResult = await HttpClient.get(
      'https://api.vkeys.cn/music/tencent/song/link?mid=0039MnYb0qxYhV&quality=10', ThirdParty.headers());
    const ok: boolean = resp.status === 200 && resp.body.startsWith('{');
    if (ok) {
      ThirdParty.vkeysOk = true;
    }
    return ok;
  }

  static async probeKugou(): Promise<boolean> {
    if (ThirdParty.kugouOk) {
      return true;
    }
    const link: string = await ThirdParty.resolveRedirect(
      'https://api.baka.plus/meting/?server=kugou&type=url&id=X&br=2000');
    const ok: boolean = link !== '';
    if (ok) {
      ThirdParty.kugouOk = true;
    }
    return ok;
  }

  // ==================== 各源无损获取 ====================

  static async neteaseFlac(songid: string): Promise<FlacResult> {
    const r: FlacResult = new FlacResult();
    if (songid === '') {
      return r;
    }
    for (let i = 0; i < NETEASE_LEVELS.length; i++) {
      const url: string = 'https://music.qinglvai.top/api/index.php?route=/music/url&id=' + songid +
        '&level=' + NETEASE_LEVELS[i] + '&use=play&source=netease';
      const resp: HttpResult = await HttpClient.get(url, ThirdParty.headers());
      if (!resp.ok || resp.body === '') {
        continue;
      }
      let p: QlvResp;
      try {
        p = JSON.parse(resp.body) as QlvResp;
      } catch (e) {
        continue;
      }
      const code: number = (p.code === undefined) ? -1 : p.code;
      if (code === 42903) {
        break;
      }
      if (code !== 0) {
        continue;
      }
      if (p.data === undefined || p.data.song === undefined || p.data.song.url === undefined) {
        continue;
      }
      const link: string = p.data.song.url;
      if (!link.startsWith('http')) {
        continue;
      }
      r.url = link;
      r.format = ThirdParty.extFromUrl(link);
      if (r.format === '') {
        r.format = 'flac';
      }
      r.sizeBytes = (p.data.song.size === undefined) ? 0 : p.data.song.size;
      return r;
    }
    const hurl: string = 'https://musicapi.haitangw.net/music/wy.php?id=' + songid + '&level=jymaster&type=json';
    const h: HttpResult = await HttpClient.get(hurl, ThirdParty.headers());
    if (h.ok && h.body !== '') {
      let hp: UrlResp;
      try {
        hp = JSON.parse(h.body) as UrlResp;
      } catch (e) {
        return r;
      }
      if (hp.data !== undefined && hp.data.url !== undefined && hp.data.url.startsWith('http')) {
        r.url = hp.data.url;
        r.format = ThirdParty.extFromUrl(hp.data.url);
        if (r.format === '') {
          r.format = 'mp3';
        }
      }
    }
    return r;
  }

  static async qqFlac(mid: string): Promise<FlacResult> {
    const r: FlacResult = new FlacResult();
    if (mid === '') {
      return r;
    }
    for (let i = 0; i < QQ_QUALITIES.length; i++) {
      const url: string = 'https://api.vkeys.cn/music/tencent/song/link?mid=' + mid + '&quality=' + QQ_QUALITIES[i];
      const resp: HttpResult = await HttpClient.get(url, ThirdParty.headers());
      if (!resp.ok || resp.body === '') {
        continue;
      }
      let p: UrlResp;
      try {
        p = JSON.parse(resp.body) as UrlResp;
      } catch (e) {
        continue;
      }
      if (p.data === undefined || p.data.url === undefined) {
        continue;
      }
      const link: string = p.data.url;
      if (!link.startsWith('http')) {
        continue;
      }
      r.url = link;
      r.format = ThirdParty.extFromUrl(link);
      if (r.format === '') {
        r.format = 'flac';
      }
      return r;
    }
    const bk: string = await ThirdParty.resolveRedirect(
      'https://api.baka.plus/meting/?server=tencent&type=url&id=' + mid + '&br=999000');
    if (bk !== '') {
      r.url = bk;
      r.format = ThirdParty.extFromUrl(bk);
      if (r.format === '') {
        r.format = 'flac';
      }
    }
    return r;
  }

  static async kugouFlac(hash: string): Promise<FlacResult> {
    const r: FlacResult = new FlacResult();
    if (hash === '') {
      return r;
    }
    for (let i = 0; i < KUGOU_BRS.length; i++) {
      const api: string = 'https://api.baka.plus/meting/?server=kugou&type=url&id=' + hash + '&br=' + KUGOU_BRS[i];
      const link: string = await ThirdParty.resolveRedirect(api);
      if (link !== '') {
        r.url = link;
        r.format = ThirdParty.extFromUrl(link);
        if (r.format === '') {
          r.format = 'flac';
        }
        return r;
      }
    }
    return r;
  }
}