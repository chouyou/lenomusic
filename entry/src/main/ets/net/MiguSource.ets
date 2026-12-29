import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult, BinaryResult } from './HttpClient';
import { LyricParser } from '../common/LyricParser';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

const SECURE: string = 'Jk8qzuePiJ1qE3mDYhLQ3T73DtDoAhLP';
const AW: number = 171;
const IW: number = 205;
const OW: number = 1;

const HOST_C: string = 'https://app.c.nf.migu.cn';
const HOST_U: string = 'https://app.u.nf.migu.cn';
const UA_ANDROID: string = 'Android_migu';

interface MiguSinger {
  name?: string;
}

interface MiguSongItem {
  contentId?: string;
  copyrightId?: string;
  songName?: string;
  album?: string;
  img1?: string;
  duration?: number;
  singerList?: MiguSinger[];
}

interface MiguSearchItem {
  song?: MiguSongItem;
}

interface MiguSearchData {
  items?: MiguSearchItem[];
}

interface MiguSearchRoot {
  code?: string;
  info?: string;
  data?: MiguSearchData;
}

interface MiguUrlData {
  url?: string;
  formatType?: string;
}

interface MiguUrlRoot {
  code?: string;
  info?: string;
  data?: MiguUrlData;
}

interface MiguResource {
  lrcUrl?: string;
}

interface MiguResourceRoot {
  code?: string;
  resource?: MiguResource[];
}

interface MiguSongData {
  contentId?: string;
  copyrightId?: string;
  duration?: number;
}

interface MiguRankItem {
  txt?: string;
  txt2?: string;
  txt3?: string;
  img?: string;
  copyrightId?: string;
  songData?: string;
}

interface MiguRankData {
  contents?: MiguRankItem[];
}

interface MiguRankRoot {
  code?: string;
  data?: MiguRankData;
}

/**
 * 咪咕音乐音源（纯客户端移植，参考 miguMusic-api-enhanced）。
 *   搜索：GET app.c.nf.migu.cn/bmw/search/song/v1.0
 *   直链：GET app.c.nf.migu.cn/strategy/pc/listen/v2.0（需 headers，响应为加密二进制，需本地解密）
 *   歌词：GET app.u.nf.migu.cn/MIGUM2.0/v1.0/content/resourceinfo.do → lrcUrl
 * id 为复合串 `<contentId>|<copyrightId>`。
 */
export class MiguSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.MIGU;
  readonly displayName: string = '咪咕音乐';

  /** 生成随机 UUID 作为 deviceId（对齐 device.ts） */
  private static deviceId(): string {
    const chars: string = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
    const e: string[] = [];
    for (let c = 0; c < 36; c++) {
      if (c === 8 || c === 13 || c === 18 || c === 23) {
        e.push('-');
      } else if (c === 14) {
        e.push('4');
      } else {
        const f: number = Math.floor(16 * Math.random());
        const idx: number = (c === 19) ? ((3 & f) | 8) : f;
        e.push(chars.charAt(idx));
      }
    }
    return e.join('');
  }

  /** 安全取 id 复合串的分段 */
  private static part(parts: string[], idx: number): string {
    if (idx < 0 || idx >= parts.length) {
      return '';
    }
    const v: string | undefined = parts[idx];
    return v === undefined ? '' : v;
  }

  private static asciiBytes(s: string): number[] {
    const out: number[] = [];
    for (let i = 0; i < s.length; i++) {
      out.push(s.charCodeAt(i) & 0xFF);
    }
    return out;
  }

  private static utf8Decode(bytes: Uint8Array): string {
    let out: string = '';
    let i: number = 0;
    const n: number = bytes.length;
    while (i < n) {
      const b: number = bytes[i];
      i++;
      if (b < 0x80) {
        out += String.fromCharCode(b);
      } else if (b >= 0xC0 && b < 0xE0 && i < n) {
        const b2: number = bytes[i];
        i++;
        out += String.fromCharCode(((b & 0x1F) << 6) | (b2 & 0x3F));
      } else if (b >= 0xE0 && b < 0xF0 && i + 1 < n) {
        const b2: number = bytes[i];
        const b3: number = bytes[i + 1];
        i += 2;
        out += String.fromCharCode(((b & 0x0F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F));
      } else if (b >= 0xF0 && i + 2 < n) {
        const b2: number = bytes[i];
        const b3: number = bytes[i + 1];
        const b4: number = bytes[i + 2];
        i += 3;
        let cp: number = ((b & 0x07) << 18) | ((b2 & 0x3F) << 12) | ((b3 & 0x3F) << 6) | (b4 & 0x3F);
        cp -= 0x10000;
        out += String.fromCharCode(0xD800 + (cp >> 10));
        out += String.fromCharCode(0xDC00 + (cp & 0x3FF));
      }
    }
    return out;
  }

  /** 解密咪咕 listen 响应：头部 [171,205,1] + 第4字节偏移 t，逐字节减去 SECURE 循环密钥 */
  private static decrypt(buf: ArrayBuffer): string {
    try {
      const bytes: Uint8Array = new Uint8Array(buf);
      const n: number = bytes.length;
      if (n < 4 || bytes[0] !== AW || bytes[1] !== IW || bytes[2] !== OW) {
        return '';
      }
      const t: number = bytes[3];
      const key: number[] = MiguSource.asciiBytes(SECURE);
      const klen: number = key.length;
      const out: Uint8Array = new Uint8Array(n - 4);
      let s: number = 0;
      for (let c = 4; c < n; c++) {
        out[s] = (bytes[c] + t - key[s % klen]) & 0xFF;
        s++;
      }
      return MiguSource.utf8Decode(out);
    } catch (e) {
      Logger.error(AppConstants.TAG, 'migu decrypt error: ' + JSON.stringify(e));
      return '';
    }
  }

  private headers(needDevice: boolean): Record<string, string> {
    const h: Record<string, string> = {};
    h['channel'] = '014X031';
    h['subchannel'] = '014X031';
    h['ua'] = UA_ANDROID;
    h['version'] = '6.8.8';
    h['activityId'] = 'MUSIC-WWW';
    h['birth'] = 'h5page';
    h['signature'] = '1';
    h['timestamp'] = Date.now().toString();
    h['referer'] = 'https://music.migu.cn/';
    if (needDevice) {
      h['deviceId'] = MiguSource.deviceId();
    }
    return h;
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = { source: MusicSourceType.MIGU, keyword: keyword, page: page, songs: [] };
    const url: string = HOST_C + '/bmw/search/song/v1.0?pageNo=' + page.toString() +
      '&text=' + encodeURIComponent(keyword);
    const resp: HttpResult = await HttpClient.get(url, this.headers(false));
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let root: MiguSearchRoot;
    try {
      root = JSON.parse(resp.body) as MiguSearchRoot;
    } catch (e) {
      return out;
    }
    if (root.data === undefined || root.data.items === undefined) {
      return out;
    }
    const items: MiguSearchItem[] = root.data.items;
    const list: Song[] = [];
    for (let i = 0; i < items.length; i++) {
      const so: MiguSongItem | undefined = items[i].song;
      if (so === undefined) {
        continue;
      }
      const contentId: string = so.contentId === undefined ? '' : so.contentId;
      const copyrightId: string = so.copyrightId === undefined ? '' : so.copyrightId;
      if (contentId === '') {
        continue;
      }
      const s: Song = new Song();
      s.id = contentId + '|' + copyrightId;
      s.name = so.songName === undefined ? '' : so.songName;
      s.artist = MiguSource.joinSingers(so.singerList);
      s.album = so.album === undefined ? '' : so.album;
      s.coverUrl = so.img1 === undefined ? '' : so.img1;
      s.source = MusicSourceType.MIGU;
      const rawDur: number = so.duration === undefined ? 0 : so.duration;
      s.duration = rawDur > 10000 ? Math.floor(rawDur / 1000) : rawDur;
      s.format = 'mp3';
      list.push(s);
    }
    out.songs = list;
    return out;
  }

  /** 推荐（咪咕官方推荐接口不稳定/未移植，暂用“新歌”搜索聚合作为推荐） */
  async getRecommend(limit: number): Promise<Song[]> {
    const res: SearchResult = await this.search('新歌', 1, limit);
    return res.songs;
  }

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const parts: string[] = song.id.split('|');
    const contentId: string = MiguSource.part(parts, 0);
    const copyrightId: string = MiguSource.part(parts, 1);
    if (contentId === '') {
      return out;
    }
    const url: string = HOST_C + '/strategy/pc/listen/v2.0?contentId=' + encodeURIComponent(contentId) +
      '&copyrightId=' + encodeURIComponent(copyrightId) +
      '&scene=&netType=01&resourceType=2&toneFlag=PQ';
    const binResp: BinaryResult = await HttpClient.getBinary(url, this.headers(true));
    if (!binResp.ok || binResp.data === undefined) {
      return out;
    }
    const text: string = MiguSource.decrypt(binResp.data);
    if (text === '') {
      return out;
    }
    let root: MiguUrlRoot;
    try {
      root = JSON.parse(text) as MiguUrlRoot;
    } catch (e) {
      return out;
    }
    if (root.data === undefined) {
      return out;
    }
    const link: string = root.data.url === undefined ? '' : root.data.url;
    if (link.indexOf('http') === 0) {
      out.url = link;
      if (root.data.formatType !== undefined && root.data.formatType !== '') {
        out.format = root.data.formatType.toLowerCase();
      }
    }
    return out;
  }

  /** 咪咕排行榜歌曲（rank-info）：如全网热歌榜 rankId=83048887、抖音热歌榜 83049014 */
  async getRank(rankId: string, limit: number): Promise<Song[]> {
    const out: Song[] = [];
    const url: string = HOST_C + '/bmw/rank/rank-info/v1.0?pageNo=1&rankId=' + encodeURIComponent(rankId);
    const resp: HttpResult = await HttpClient.get(url, this.headers(false));
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let root: MiguRankRoot;
    try {
      root = JSON.parse(resp.body) as MiguRankRoot;
    } catch (e) {
      return out;
    }
    if (root.data === undefined || root.data.contents === undefined) {
      return out;
    }
    const items: MiguRankItem[] = root.data.contents;
    for (let i = 0; i < items.length && out.length < limit; i++) {
      const item: MiguRankItem = items[i];
      const sdStr: string = item.songData === undefined ? '' : item.songData;
      if (sdStr === '') {
        continue;
      }
      let sd: MiguSongData;
      try {
        sd = JSON.parse(sdStr) as MiguSongData;
      } catch (e) {
        continue;
      }
      const contentId: string = sd.contentId === undefined ? '' : sd.contentId;
      if (contentId === '') {
        continue;
      }
      let copyrightId: string = sd.copyrightId === undefined ? '' : sd.copyrightId;
      if (copyrightId === '' && item.copyrightId !== undefined) {
        copyrightId = item.copyrightId;
      }
      const s: Song = new Song();
      s.id = contentId + '|' + copyrightId;
      s.name = item.txt === undefined ? '' : item.txt;
      s.artist = item.txt2 === undefined ? '' : item.txt2;
      s.album = item.txt3 === undefined ? '' : item.txt3;
      s.coverUrl = item.img === undefined ? '' : item.img;
      s.source = MusicSourceType.MIGU;
      s.duration = sd.duration === undefined ? 0 : sd.duration;
      s.format = 'mp3';
      out.push(s);
    }
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    const parts: string[] = song.id.split('|');
    const contentId: string = MiguSource.part(parts, 0);
    if (contentId === '') {
      return empty;
    }
    const infoUrl: string = HOST_U + '/MIGUM2.0/v1.0/content/resourceinfo.do?resourceId=' +
      encodeURIComponent(contentId) + '&resourceType=2';
    const infoResp: HttpResult = await HttpClient.get(infoUrl, this.headers(false));
    if (!infoResp.ok || infoResp.body === '') {
      return empty;
    }
    let infoRoot: MiguResourceRoot;
    try {
      infoRoot = JSON.parse(infoResp.body) as MiguResourceRoot;
    } catch (e) {
      return empty;
    }
    if (infoRoot.resource === undefined || infoRoot.resource.length === 0) {
      return empty;
    }
    const first: MiguResource | undefined = infoRoot.resource[0];
    if (first === undefined) {
      return empty;
    }
    const lrcUrl: string = first.lrcUrl === undefined ? '' : first.lrcUrl;
    if (lrcUrl === '') {
      return empty;
    }
    const lrcResp: HttpResult = await HttpClient.get(lrcUrl, this.headers(false));
    if (!lrcResp.ok || lrcResp.body === '') {
      return empty;
    }
    return LyricParser.parseLrc(lrcResp.body);
  }

  private static joinSingers(arr: MiguSinger[] | undefined): string {
    if (arr === undefined || arr.length === 0) {
      return '';
    }
    let s: string = '';
    for (let i = 0; i < arr.length; i++) {
      const item: MiguSinger | undefined = arr[i];
      if (item === undefined) {
        continue;
      }
      const nm: string = item.name === undefined ? '' : item.name;
      if (nm === '') {
        continue;
      }
      if (s !== '') {
        s += '/';
      }
      s += nm;
    }
    return s;
  }
}
