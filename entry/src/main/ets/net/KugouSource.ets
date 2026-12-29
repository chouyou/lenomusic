import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult } from './HttpClient';
import { CryptoUtil } from '../crypto/CryptoUtil';
import { UrlUtil } from '../common/UrlUtil';
import { ThirdParty, FlacResult } from './ThirdParty';
import { LyricParser } from '../common/LyricParser';

/**
 * 酷狗音乐音源 —— 迁移自源项目 kugou_core.leno。
 *   搜索：GET mobilecdn.kugou.com/api/v3/search/song（免签名/免登录）
 *   直链：GET trackercdn.kugou.com/i/v2/?...&key=md5(hash+"kgcloudv2")
 * id 即音频 hash（大小写敏感）。简化：档位取 sq(flac) / hash(128 mp3)，略去 320 与母带档（TODO）。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const SEARCH_API: string = 'https://mobilecdn.kugou.com/api/v3/search/song?';
const CDN_API: string = 'https://trackercdn.kugou.com/i/v2/';

interface KugouSong {
  hash?: string;
  filesize?: number;
  sqhash?: string;
  sqfilesize?: number;
  pay_type?: number;
  price?: number;
  privilege?: number;
  pay_type_sq?: number;
  price_sq?: number;
  sqprivilege?: number;
  songname?: string;
  singername?: string;
  album_name?: string;
  duration?: number;
  authors?: KugouAuthor[];
}

interface KugouAuthor {
  author_name?: string;
}

interface KugouData {
  info?: KugouSong[];
}

interface KugouResp {
  data?: KugouData;
}

interface KugouCdnResp {
  status?: number;
  mp3Url?: string[];
}

interface KugouCand {
  id?: number;
  accesskey?: string;
}

interface KugouCandResp {
  candidates?: KugouCand[];
}

interface KugouLrcResp {
  status?: number;
  content?: string;
}

export class KugouSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.KUGOU;
  readonly displayName: string = '酷狗音乐';

  private headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['User-Agent'] = UA;
    return h;
  }

  private static sizeOf(v: number | undefined): number {
    return (v === undefined) ? 0 : v;
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = { source: MusicSourceType.KUGOU, keyword: keyword, page: page, songs: [] };
    const url: string = SEARCH_API + 'format=json&keyword=' + UrlUtil.encodeComponent(keyword) +
      '&page=' + page + '&pagesize=' + limit + '&showtype=1';
    const resp: HttpResult = await HttpClient.getInsecure(url, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: KugouResp;
    try {
      parsed = JSON.parse(resp.body) as KugouResp;
    } catch (e) {
      return out;
    }
    if (parsed.data === undefined || parsed.data.info === undefined) {
      return out;
    }
    const items: KugouSong[] = parsed.data.info;
    const list: Song[] = [];
    for (let i = 0; i < items.length; i++) {
      const d: KugouSong = items[i];
      const h128: string = (d.hash === undefined) ? '' : d.hash;
      if (h128 === '') {
        continue;
      }
      // 档位：优先 sq(flac)，否则 128 mp3（320 档字段名含数字，ArkTS 不便，暂略）
      let id: string = h128;
      let ext: string = '';
      const sqFree: boolean = KugouSource.sizeOf(d.sqfilesize) > 0 &&
        KugouSource.sizeOf(d.pay_type_sq) === 0 && KugouSource.sizeOf(d.price_sq) === 0 &&
        KugouSource.sizeOf(d.sqprivilege) === 0;
      const hFree: boolean = KugouSource.sizeOf(d.filesize) > 0 &&
        KugouSource.sizeOf(d.pay_type) === 0 && KugouSource.sizeOf(d.price) === 0 &&
        KugouSource.sizeOf(d.privilege) === 0;
      let sizeb: number = 0;
      if (sqFree && d.sqhash !== undefined && d.sqhash !== '') {
        id = d.sqhash;
        ext = 'flac';
        sizeb = KugouSource.sizeOf(d.sqfilesize);
      } else if (hFree) {
        id = h128;
        ext = 'mp3';
        sizeb = KugouSource.sizeOf(d.filesize);
      }
      const s: Song = new Song();
      s.id = id;
      s.name = (d.songname === undefined) ? '' : d.songname;
      s.artist = (d.singername === undefined) ? '' : d.singername;
      s.album = (d.album_name === undefined) ? '' : d.album_name;
      s.source = MusicSourceType.KUGOU;
      s.duration = KugouSource.sizeOf(d.duration);
      s.format = ext;
      s.sizeBytes = sizeb;
      list.push(s);
    }
    // 先探测 baka(酷狗) 是否可用：不可用则整体跳过，避免逐首空耗拖慢搜索
    if (await ThirdParty.probeKugou()) {
      await this.fillThirdParty(list);
    }
    out.songs = list;
    return out;
  }

  private async fillOneThirdParty(song: Song): Promise<void> {
    const r: FlacResult = await ThirdParty.kugouFlac(song.id);
    if (r.valid()) {
      song.playUrl = r.url;
      if (r.format !== '') {
        song.format = r.format;
      }
      if (r.sizeBytes > 0) {
        song.sizeBytes = r.sizeBytes;
      }
    }
  }

  private async fillThirdParty(list: Song[]): Promise<void> {
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < list.length; i++) {
      tasks.push(this.fillOneThirdParty(list[i]));
    }
    await Promise.all(tasks);
  }

  /** 排行榜：rankid 8888=TOP500、6666=飙升榜（mobilecdn，免登录） */
  async getRank(rankId: number, limit: number): Promise<Song[]> {
    const out: Song[] = [];
    const url: string = 'https://mobilecdn.kugou.com/api/v3/rank/song?rankid=' + rankId +
      '&page=1&pagesize=' + limit + '&version=9000';
    const resp: HttpResult = await HttpClient.getInsecure(url, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: KugouResp;
    try {
      parsed = JSON.parse(resp.body) as KugouResp;
    } catch (e) {
      return out;
    }
    if (parsed.data === undefined || parsed.data.info === undefined) {
      return out;
    }
    const items: KugouSong[] = parsed.data.info;
    for (let i = 0; i < items.length && out.length < limit; i++) {
      const d: KugouSong = items[i];
      const h128: string = (d.hash === undefined) ? '' : d.hash;
      if (h128 === '') {
        continue;
      }
      let id: string = h128;
      let ext: string = 'mp3';
      if (d.sqhash !== undefined && d.sqhash !== '') {
        id = d.sqhash;
        ext = 'flac';
      }
      const s: Song = new Song();
      s.id = id;
      s.name = (d.songname === undefined) ? '' : d.songname;
      s.artist = KugouSource.artistOf(d);
      s.album = (d.album_name === undefined) ? '' : d.album_name;
      s.source = MusicSourceType.KUGOU;
      s.duration = KugouSource.sizeOf(d.duration);
      s.format = ext;
      out.push(s);
    }
    return out;
  }

  private static artistOf(d: KugouSong): string {
    if (d.singername !== undefined && d.singername !== '') {
      return d.singername;
    }
    const arr: KugouAuthor[] | undefined = d.authors;
    if (arr === undefined) {
      return '';
    }
    let s: string = '';
    for (let i = 0; i < arr.length; i++) {
      const item: KugouAuthor | undefined = arr[i];
      if (item === undefined) {
        continue;
      }
      const nm: string = (item.author_name === undefined) ? '' : item.author_name;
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

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    if (song.playUrl !== '') {
      const cached: PlayInfo = { url: song.playUrl, format: song.format === '' ? 'mp3' : song.format, bitrate: 0 };
      return cached;
    }
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const key: string = await CryptoUtil.md5Hex(CryptoUtil.encodeUtf8(song.id + 'kgcloudv2'));
    const url: string = CDN_API + '?cdnBackup=1&behavior=download&pid=1&cmd=21&appid=1001' +
      '&hash=' + song.id + '&key=' + key;
    const resp: HttpResult = await HttpClient.getInsecure(url, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: KugouCdnResp;
    try {
      parsed = JSON.parse(resp.body) as KugouCdnResp;
    } catch (e) {
      return out;
    }
    if (parsed.status !== 1) {
      return out;
    }
    const urls: string[] | undefined = parsed.mp3Url;
    if (urls === undefined) {
      return out;
    }
    for (let i = 0; i < urls.length; i++) {
      if (urls[i] !== '') {
        out.url = urls[i];
        break;
      }
    }
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    const hash: string = song.id;
    if (hash === '') {
      return empty;
    }
    const q: string = 'ver=1&man=yes&client=mobi&keyword=' +
      UrlUtil.encodeComponent(song.name + ' - ' + song.artist) + '&duration=' + song.duration + '&hash=' + hash;
    const r1: HttpResult = await HttpClient.get('https://krcs.kugou.com/search?' + q, this.headers());
    if (!r1.ok || r1.body === '') {
      return empty;
    }
    let j1: KugouCandResp;
    try {
      j1 = JSON.parse(r1.body) as KugouCandResp;
    } catch (e) {
      return empty;
    }
    const cands: KugouCand[] | undefined = j1.candidates;
    if (cands === undefined || cands.length === 0) {
      return empty;
    }
    const c0: KugouCand = cands[0];
    const lid: string = (c0.id === undefined) ? '' : c0.id.toString();
    const akey: string = (c0.accesskey === undefined) ? '' : c0.accesskey;
    if (lid === '' || akey === '') {
      return empty;
    }
    const r2: HttpResult = await HttpClient.get('https://lyrics.kugou.com/download?ver=1&client=pc&id=' +
      lid + '&accesskey=' + akey + '&fmt=lrc&charset=utf8', this.headers());
    if (!r2.ok || r2.body === '') {
      return empty;
    }
    let j2: KugouLrcResp;
    try {
      j2 = JSON.parse(r2.body) as KugouLrcResp;
    } catch (e) {
      return empty;
    }
    if (j2.status !== 200 || j2.content === undefined || j2.content === '') {
      return empty;
    }
    const lrc: string = CryptoUtil.decodeUtf8(CryptoUtil.base64Decode(j2.content));
    return LyricParser.parseLrc(lrc);
  }
}