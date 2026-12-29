import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult } from './HttpClient';
import { UrlUtil } from '../common/UrlUtil';
import { LyricParser } from '../common/LyricParser';

/**
 * 悦库（yinyueku.cn 聚合站）音源 —— 迁移自源项目 yinyueku_core.leno。
 *   搜索：POST api.php  types=search&count=N&pages=1&name=关键词  → 顶层数组
 *   直链：POST api.php  types=url&id=<id>&source=<source>&sign=<sign>
 * id 为复合串 `<source>#<id>#<sign>#<lyric_id>[#<pic_id>]`（源项目同款手法）。
 * 注意站点是 http（https 连不上）。接口不给时长/体积 ⇒ duration=0。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const API: string = 'http://yinyueku.cn/api.php';

interface YykItem {
  id?: string;
  name?: string;
  artist?: string[];
  album?: string;
  pic_id?: string;
  lyric_id?: string;
  source?: string;
  sign?: string;
}

interface YykUrlResp {
  url?: string;
}

interface YykLyricResp {
  lyric?: string;
  tlyric?: string;
}

export class YinyuekuSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.YINYUEKU;
  readonly displayName: string = '悦库';

  private headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['User-Agent'] = UA;
    h['Content-Type'] = 'application/x-www-form-urlencoded';
    return h;
  }

  private static makeId(usrc: string, sid: string, sign: string, lyricid: string, picid: string): string {
    let base: string = usrc + '#' + sid + '#' + sign + '#' + lyricid;
    if (picid !== '') {
      base = base + '#' + picid;
    }
    return base;
  }

  private static parseId(songid: string): string[] {
    const parts: string[] = songid.split('#');
    while (parts.length < 5) {
      parts.push('');
    }
    return parts;
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = { source: MusicSourceType.YINYUEKU, keyword: keyword, page: page, songs: [] };
    const body: string = 'types=search&count=' + limit + '&pages=' + page +
      '&name=' + UrlUtil.encodeComponent(keyword);
    const resp: HttpResult = await HttpClient.post(API, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let arr: YykItem[];
    try {
      arr = JSON.parse(resp.body) as YykItem[];
    } catch (e) {
      return out;
    }
    const list: Song[] = [];
    for (let i = 0; i < arr.length; i++) {
      const d: YykItem = arr[i];
      const sid: string = (d.id === undefined) ? '' : d.id;
      const usrc: string = (d.source === undefined) ? '' : d.source;
      if (sid === '' || usrc === '') {
        continue;
      }
      const sign: string = (d.sign === undefined) ? '' : d.sign;
      let lyricid: string = (d.lyric_id === undefined) ? '' : d.lyric_id;
      if (lyricid === '') {
        lyricid = sid;
      }
      const picid: string = (d.pic_id === undefined) ? '' : d.pic_id;
      let artist: string = '';
      if (d.artist !== undefined) {
        for (let j = 0; j < d.artist.length; j++) {
          const one: string = d.artist[j];
          if (one === '') {
            continue;
          }
          if (artist !== '') {
            artist += '/';
          }
          artist += one;
        }
      }
      const s: Song = new Song();
      s.id = YinyuekuSource.makeId(usrc, sid, sign, lyricid, picid);
      s.name = (d.name === undefined) ? '' : d.name;
      s.artist = artist;
      s.album = (d.album === undefined) ? '' : d.album;
      s.source = MusicSourceType.YINYUEKU;
      s.duration = 0;
      list.push(s);
    }
    out.songs = list;
    return out;
  }

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const parts: string[] = YinyuekuSource.parseId(song.id);
    const usrc: string = parts[0];
    const sid: string = parts[1];
    const sign: string = parts[2];
    if (usrc === '' || sid === '') {
      return out;
    }
    const body: string = 'types=url&id=' + UrlUtil.encodeComponent(sid) +
      '&source=' + UrlUtil.encodeComponent(usrc) + '&sign=' + UrlUtil.encodeComponent(sign);
    const resp: HttpResult = await HttpClient.post(API, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: YykUrlResp;
    try {
      parsed = JSON.parse(resp.body) as YykUrlResp;
    } catch (e) {
      return out;
    }
    const link: string = (parsed.url === undefined) ? '' : parsed.url.trim();
    if (link.startsWith('http')) {
      out.url = link;
    }
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    const parts: string[] = song.id.split('#');
    const usrc: string = (parts.length > 0) ? parts[0] : '';
    const sid: string = (parts.length > 1) ? parts[1] : '';
    const sign: string = (parts.length > 2) ? parts[2] : '';
    let lyricid: string = (parts.length > 3) ? parts[3] : '';
    if (lyricid === '') {
      lyricid = sid;
    }
    if (usrc === '' || lyricid === '') {
      return empty;
    }
    const body: string = 'types=lyric&id=' + UrlUtil.encodeComponent(lyricid) +
      '&source=' + UrlUtil.encodeComponent(usrc) + '&song=' + UrlUtil.encodeComponent(sid) +
      '&sign=' + UrlUtil.encodeComponent(sign);
    const resp: HttpResult = await HttpClient.post(API, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return empty;
    }
    let p: YykLyricResp;
    try {
      p = JSON.parse(resp.body) as YykLyricResp;
    } catch (e) {
      return empty;
    }
    const lrc: string = (p.lyric === undefined) ? '' : p.lyric;
    if (lrc === '') {
      return empty;
    }
    return LyricParser.parseLrc(lrc);
  }
}