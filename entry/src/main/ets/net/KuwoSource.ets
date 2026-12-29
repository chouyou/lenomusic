import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult } from './HttpClient';
import { KuwoDes } from '../crypto/KuwoDes';
import { UrlUtil } from '../common/UrlUtil';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 酷我音乐音源 —— 迁移自源项目 kuwo_core.leno。
 *   搜索：GET www.kuwo.cn/search/searchMusicBykeyWord（多参数，rformat=json）
 *   直链：mobi.s?f=kuwo + q=DES 加密查询串（KuwoDes.encryptquery，已金标验证）
 * 说明：源项目直链还含 convert_url_with_sign 多通道 + Range 内容校验等增强，
 *       此处先落地 legacy(mobi.s) 主链路，其余增强标注 TODO，设备联调时补齐。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/148.0.0.0 Safari/537.36';
const SEARCH_BASE: string = 'http://www.kuwo.cn/search/searchMusicBykeyWord';
const OFFICIAL_UA: string = 'okhttp/3.10.0';

interface KuwoSong {
  MUSICRID?: string;
  SONGNAME?: string;
  ARTIST?: string;
  ALBUM?: string;
  DURATION?: number;
  MINFO?: string;
}

interface KuwoResp {
  abslist?: KuwoSong[];
}

interface KuwoLrcItem {
  time?: string;
  lineLyric?: string;
}

interface KuwoLrcData {
  lrclist?: KuwoLrcItem[];
}

interface KuwoLrcResp {
  data?: KuwoLrcData;
}

export class KuwoSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.KUWO;
  readonly displayName: string = '酷我音乐';

  private headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['User-Agent'] = UA;
    return h;
  }

  // "7.73Mb" / "999.06Kb" / "1.5Gb" → 字节；认不出 ⇒ -1
  private static parseCellSize(raw: string): number {
    let s: string = raw.trim().toLowerCase();
    if (s === '') {
      return -1;
    }
    let factor: number = 0;
    if (s.endsWith('kb')) {
      factor = 1024;
      s = s.substring(0, s.length - 2);
    } else if (s.endsWith('mb')) {
      factor = 1048576;
      s = s.substring(0, s.length - 2);
    } else if (s.endsWith('gb')) {
      factor = 1073741824;
      s = s.substring(0, s.length - 2);
    } else if (s.endsWith('b')) {
      factor = 1;
      s = s.substring(0, s.length - 1);
    } else {
      return -1;
    }
    const v: number = Number(s.trim());
    if (isNaN(v)) {
      return -1;
    }
    return Math.floor(v * factor);
  }

  private static fieldOf(text: string, key: string): string {
    const needle: string = key + ':';
    const pos: number = text.indexOf(needle);
    if (pos < 0) {
      return '';
    }
    const start: number = pos + needle.length;
    let endpos: number = text.length;
    const comma: number = text.indexOf(',', start);
    if (comma >= 0 && comma < endpos) {
      endpos = comma;
    }
    return text.substring(start, endpos).trim();
  }

  // 从 "level:..,format:flac,size:35.02Mb;..." 多档里取体积最大档的 key 值
  private static bestField(minfo: string, key: string): string {
    const levels: string[] = minfo.split(';');
    let best: number = -1;
    let bestValue: string = '';
    for (let i = 0; i < levels.length; i++) {
      const size: number = KuwoSource.parseCellSize(KuwoSource.fieldOf(levels[i], 'size'));
      if (size > best) {
        best = size;
        bestValue = KuwoSource.fieldOf(levels[i], key);
      }
    }
    return bestValue;
  }

  private static bestSizeBytes(minfo: string): number {
    const levels: string[] = minfo.split(';');
    let best: number = -1;
    for (let i = 0; i < levels.length; i++) {
      const size: number = KuwoSource.parseCellSize(KuwoSource.fieldOf(levels[i], 'size'));
      if (size > best) {
        best = size;
      }
    }
    return best < 0 ? 0 : best;
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = { source: MusicSourceType.KUWO, keyword: keyword, page: page, songs: [] };
    const pn: number = (page - 1) * limit;
    const url: string = SEARCH_BASE + '?vipver=1&client=kt&ft=music&cluster=0&strategy=2012' +
      '&encoding=utf8&rformat=json&mobi=1&issubtitle=1&show_copyright_off=1' +
      '&pn=' + pn + '&rn=' + limit + '&all=' + UrlUtil.encodeComponent(keyword);
    const resp: HttpResult = await HttpClient.get(url, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: KuwoResp;
    try {
      parsed = JSON.parse(resp.body) as KuwoResp;
    } catch (e) {
      return out;
    }
    const items: KuwoSong[] | undefined = parsed.abslist;
    if (items === undefined) {
      return out;
    }
    const list: Song[] = [];
    for (let i = 0; i < items.length; i++) {
      const d: KuwoSong = items[i];
      let rid: string = (d.MUSICRID === undefined) ? '' : d.MUSICRID;
      if (rid.startsWith('MUSIC_')) {
        rid = rid.substring(6);
      }
      if (rid === '') {
        continue;
      }
      const s: Song = new Song();
      s.id = rid;
      s.name = (d.SONGNAME === undefined) ? '' : d.SONGNAME;
      s.artist = (d.ARTIST === undefined) ? '' : d.ARTIST;
      s.album = (d.ALBUM === undefined) ? '' : d.ALBUM;
      s.source = MusicSourceType.KUWO;
      s.duration = (d.DURATION === undefined) ? 0 : d.DURATION;
      const minfo: string = (d.MINFO === undefined) ? '' : d.MINFO;
      s.format = KuwoSource.bestField(minfo, 'format').toLowerCase();
      s.sizeBytes = KuwoSource.bestSizeBytes(minfo);
      list.push(s);
    }
    out.songs = list;
    return out;
  }

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const query: string = 'user=0&corp=kuwo&source=kwplayer_ar_5.1.0.0_B_jiakong_vh.apk' +
      '&p2p=1&type=convert_url2&sig=0&format=mp3&rid=' + song.id;
    const enc: string = KuwoDes.encryptquery(query);
    const h: Record<string, string> = {};
    h['User-Agent'] = OFFICIAL_UA;
    const resp: HttpResult = await HttpClient.get('http://mobi.kuwo.cn/mobi.s?f=kuwo&q=' + enc, h);
    if (!resp.ok || resp.body === '') {
      return out;
    }
    const lines: string[] = resp.body.split('\n');
    let msg: string = '';
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.startsWith('msg=')) {
        msg = line.substring(4).trim();
        continue;
      }
      if (!line.startsWith('url=')) {
        continue;
      }
      let link: string = line.substring(4).trim();
      const dollar: number = link.indexOf('$');
      if (dollar >= 0) {
        link = link.substring(0, dollar);
      }
      if (link.startsWith('http')) {
        out.url = link;
      }
    }
    // 酷我对需登录/VIP/版权受限的歌曲会返回失败提示（如“酷我音乐已过期，请重新登录”），此时判为失败
    const lowMsg: string = msg.toLowerCase();
    const failed: boolean = msg.indexOf('过期') >= 0 || msg.indexOf('登录') >= 0 ||
      msg.indexOf('版权') >= 0 || lowMsg.indexOf('login') >= 0 || lowMsg.indexOf('vip') >= 0 ||
      lowMsg.indexOf('expire') >= 0 || lowMsg.indexOf('auth') >= 0;
    if (failed) {
      Logger.warn(AppConstants.TAG, 'kuwo getPlayInfo rejected msg=' + msg);
      out.url = '';
    }
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    if (song.id === '') {
      return empty;
    }
    const h: Record<string, string> = {};
    h['User-Agent'] = UA;
    h['Referer'] = 'https://m.kuwo.cn/';
    const url: string = 'https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=' + song.id + '&httpsStatus=1';
    const resp: HttpResult = await HttpClient.get(url, h);
    if (!resp.ok || resp.body === '') {
      return empty;
    }
    let p: KuwoLrcResp;
    try {
      p = JSON.parse(resp.body) as KuwoLrcResp;
    } catch (e) {
      return empty;
    }
    if (p.data === undefined || p.data.lrclist === undefined) {
      return empty;
    }
    const list: KuwoLrcItem[] = p.data.lrclist;
    const result: LyricLine[] = [];
    for (let i = 0; i < list.length; i++) {
      const it: KuwoLrcItem = list[i];
      const txt: string = (it.lineLyric === undefined) ? '' : it.lineLyric;
      if (txt === '') {
        continue;
      }
      const sec: number = parseFloat((it.time === undefined) ? '0' : it.time);
      result.push({ timeMs: Math.floor(sec * 1000), text: txt });
    }
    result.sort((a: LyricLine, b: LyricLine) => a.timeMs - b.timeMs);
    return result;
  }
}