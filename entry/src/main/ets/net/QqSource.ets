import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult } from './HttpClient';
import { FALLBACK_Q36 } from '../crypto/QQCrypto';
import { ThirdParty, FlacResult } from './ThirdParty';
import { CryptoUtil } from '../crypto/CryptoUtil';
import { LyricParser } from '../common/LyricParser';
import { UrlUtil } from '../common/UrlUtil';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * QQ 音乐音源 —— 迁移自源项目 qq_core.leno。
 *   搜索：POST u.y.qq.com/cgi-bin/musicu.fcg  SearchCgiService.DoSearchForQQMusicMobile
 *   直链：POST 同上  vkey.GetVkey.UrlGetVkey（sip+purl），免登录逐级回落 mp3
 * 需 QIMEI36：源项目自行注册（当前服务端常鉴权失败）⇒ 此处直接用公开兜底 FALLBACK_Q36。
 * id 为复合串 `<songmid>#<前缀>`（F000/A000/M800/O600/M500）。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const API: string = 'https://u.y.qq.com/cgi-bin/musicu.fcg';
const MOD_SEARCH: string = 'music.search.SearchCgiService';
const METH_SEARCH: string = 'DoSearchForQQMusicMobile';
const MOD_VKEY: string = 'music.vkey.GetVkey';
const METH_VKEY: string = 'UrlGetVkey';
const CV: string = '13020508';
const V: string = '13020508';
const UID: string = '3931641530';
const GUID: string = '1000000000';

interface QqFile {
  size_flac?: number;
  size_ape?: number;
  size_320mp3?: number;
  size_192ogg?: number;
  size_128mp3?: number;
}

interface QqPay {
  pay_down?: number;
}

interface QqSinger {
  name?: string;
}

interface QqAlbum {
  name?: string;
  mid?: string;
}

interface QqItem {
  mid?: string;
  name?: string;
  file?: QqFile;
  pay?: QqPay;
  singer?: QqSinger[];
  album?: QqAlbum;
  interval?: number;
}

interface QqBody {
  item_song?: QqItem[];
}

interface QqMidUrlInfo {
  purl?: string;
}

interface QqData {
  body?: QqBody;
  sip?: string[];
  midurlinfo?: QqMidUrlInfo[];
}

interface QqModule {
  data?: QqData;
}

interface QqLyricResp {
  retcode?: number;
  lyric?: string;
}

interface QqCsSinger {
  name?: string;
}

interface QqCsSong {
  songmid?: string;
  songname?: string;
  singer?: QqCsSinger[];
  albumname?: string;
  albummid?: string;
  interval?: number;
}

interface QqCsSongList {
  list?: QqCsSong[];
}

interface QqCsSongData {
  song?: QqCsSongList;
}

interface QqCsResp {
  code?: number;
  data?: QqCsSongData;
}

interface QqTopItem {
  data?: QqCsSong;
}

interface QqTopResp {
  code?: number;
  songlist?: QqTopItem[];
}

export class QqSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.QQ;
  readonly displayName: string = 'QQ音乐';

  private headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['Referer'] = 'https://y.qq.com/';
    h['Origin'] = 'https://y.qq.com';
    h['Content-Type'] = 'application/json';
    h['User-Agent'] = UA;
    return h;
  }

  private static comm(ct: string): string {
    return '{"ct":' + ct + ',"cv":' + CV + ',"v":' + V + ',"QIMEI36":"' + FALLBACK_Q36 +
      '","tmeAppID":"qqmusic","format":"json","inCharset":"-utf-8","outCharset":"-utf-8","uid":"' + UID + '"}';
  }

  private static searchId(): string {
    const t: number = Math.floor(Math.random() * 20) * 18014398509481984;
    const n: number = Math.floor(Math.random() * 4194304) * 4294967296;
    const r: number = Math.floor(Date.now() / 1000) % 86400;
    return (t + n + r).toFixed(0);
  }

  private static extFromPrefix(prefix: string): string {
    if (prefix === 'F000') {
      return 'flac';
    }
    if (prefix === 'A000') {
      return 'ape';
    }
    if (prefix === 'O600') {
      return 'ogg';
    }
    return 'mp3';
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = { source: MusicSourceType.QQ, keyword: keyword, page: page, songs: [] };
    try {
      const h: Record<string, string> = {};
      h['Referer'] = 'https://y.qq.com/portal/player.html';
      h['User-Agent'] = UA;
      const url: string = 'https://c.y.qq.com/soso/fcgi-bin/client_search_cp?format=json&p=' + page +
        '&n=' + limit + '&w=' + UrlUtil.encodeComponent(keyword) + '&t=0';
      const resp: HttpResult = await HttpClient.getInsecure(url, h);
      Logger.info(AppConstants.TAG, '[qq] status=' + resp.status + ' ok=' + resp.ok + ' len=' + resp.body.length);
      if (!resp.ok || resp.body === '') {
        return out;
      }
      let text: string = resp.body.trim();
      if (text.startsWith('callback(')) {
        text = text.substring(9);
        if (text.endsWith(')')) {
          text = text.substring(0, text.length - 1);
        }
      }
      let j: QqCsResp;
      try {
        j = JSON.parse(text) as QqCsResp;
      } catch (e) {
        Logger.error(AppConstants.TAG, '[qq] parse fail head=' + text.substring(0, 150));
        return out;
      }
      if (j === null || j.data === undefined || j.data.song === undefined || j.data.song.list === undefined) {
        return out;
      }
      const items: QqCsSong[] = j.data.song.list;
      const list: Song[] = [];
      for (let i = 0; i < items.length; i++) {
        const d: QqCsSong = items[i];
        const mid: string = (d.songmid === undefined) ? '' : d.songmid;
        if (mid === '') {
          continue;
        }
        let artist: string = '';
        if (d.singer !== undefined) {
          for (let k = 0; k < d.singer.length; k++) {
            const nm: string = (d.singer[k].name === undefined) ? '' : d.singer[k].name as string;
            if (nm === '') {
              continue;
            }
            if (artist !== '') {
              artist += '/';
            }
            artist += nm;
          }
        }
        const s: Song = new Song();
        s.id = mid + '#M800';
        s.name = (d.songname === undefined) ? '' : d.songname;
        s.artist = artist;
        s.album = (d.albumname === undefined) ? '' : d.albumname;
        s.coverUrl = (d.albummid === undefined || d.albummid === '') ? '' :
          ('https://y.gtimg.cn/music/photo_new/T002R300x300M000' + d.albummid + '.jpg');
        s.source = MusicSourceType.QQ;
        s.duration = (d.interval === undefined) ? 0 : d.interval;
        s.format = 'mp3';
        s.sizeBytes = 0;
        list.push(s);
      }
      out.songs = list;
    } catch (e) {
      Logger.error(AppConstants.TAG, '[qq] exception: ' + (e as Error).message);
    }
    return out;
  }

  // 逐首并行尝试第三方无损（vkeys），把 flac 直链/格式补进行里；mid = 复合 id 前半段
  private async fillOneThirdParty(song: Song): Promise<void> {
    const parts: string[] = song.id.split('#');
    const mid: string = parts[0];
    const r: FlacResult = await ThirdParty.qqFlac(mid);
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

  private async vkey(mid: string, prefix: string): Promise<string> {
    const ext: string = QqSource.extFromPrefix(prefix);
    const filename: string = prefix + mid + '.' + ext;
    const param: string = '{"guid":"' + GUID + '","songmid":["' + mid + '"],"songtype":[0],"uin":"0"' +
      ',"loginflag":1,"platform":"20","filename":["' + filename + '"]}';
    const modKey: string = MOD_VKEY + '.' + METH_VKEY;
    const body: string = '{"comm":' + QqSource.comm('19') + ',"' + modKey + '":{"module":"' + MOD_VKEY +
      '","method":"' + METH_VKEY + '","param":' + param + '}}';
    const resp: HttpResult = await HttpClient.post(API, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return '';
    }
    let root: Record<string, Object>;
    try {
      root = JSON.parse(resp.body) as Record<string, Object>;
    } catch (e) {
      return '';
    }
    const mod: QqModule = root[modKey] as QqModule;
    if (mod === undefined || mod.data === undefined) {
      return '';
    }
    const d: QqData = mod.data;
    let sip: string = '';
    if (d.sip !== undefined) {
      for (let i = 0; i < d.sip.length; i++) {
        if (sip === '') {
          sip = d.sip[i];
        }
      }
    }
    let purl: string = '';
    if (d.midurlinfo !== undefined) {
      for (let i = 0; i < d.midurlinfo.length; i++) {
        if (purl !== '') {
          continue;
        }
        const pi: QqMidUrlInfo = d.midurlinfo[i];
        if (pi.purl !== undefined) {
          purl = pi.purl;
        }
      }
    }
    if (purl === '' || sip === '') {
      return '';
    }
    return sip + purl;
  }

  /** 排行榜（旧接口 fcg_v8_toplist_cp，免登录）：topId 26=热歌榜、4=飙升榜、27=新歌榜 */
  async getRank(topId: number, limit: number): Promise<Song[]> {
    const out: Song[] = [];
    const h: Record<string, string> = {};
    h['Referer'] = 'https://y.qq.com/';
    h['User-Agent'] = UA;
    const url: string = 'https://c.y.qq.com/v8/fcg-bin/fcg_v8_toplist_cp.fcg?topid=' + topId +
      '&format=json&page=detail&tpl=3&type=top&song_begin=0&song_num=' + limit;
    const resp: HttpResult = await HttpClient.get(url, h);
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let j: QqTopResp;
    try {
      j = JSON.parse(resp.body) as QqTopResp;
    } catch (e) {
      return out;
    }
    if (j.songlist === undefined) {
      return out;
    }
    const items: QqTopItem[] = j.songlist;
    for (let i = 0; i < items.length && out.length < limit; i++) {
      const item: QqTopItem = items[i];
      const d: QqCsSong | undefined = item.data;
      if (d === undefined) {
        continue;
      }
      const mid: string = (d.songmid === undefined) ? '' : d.songmid;
      if (mid === '') {
        continue;
      }
      let artist: string = '';
      if (d.singer !== undefined) {
        for (let k = 0; k < d.singer.length; k++) {
          const sg: QqCsSinger | undefined = d.singer[k];
          if (sg === undefined) {
            continue;
          }
          const nm: string = (sg.name === undefined) ? '' : sg.name;
          if (nm === '') {
            continue;
          }
          if (artist !== '') {
            artist += '/';
          }
          artist += nm;
        }
      }
      const s: Song = new Song();
      s.id = mid + '#M800';
      s.name = (d.songname === undefined) ? '' : d.songname;
      s.artist = artist;
      s.album = (d.albumname === undefined) ? '' : d.albumname;
      s.coverUrl = (d.albummid === undefined || d.albummid === '') ? '' :
        ('https://y.gtimg.cn/music/photo_new/T002R300x300M000' + d.albummid + '.jpg');
      s.source = MusicSourceType.QQ;
      s.duration = (d.interval === undefined) ? 0 : d.interval;
      s.format = 'mp3';
      out.push(s);
    }
    return out;
  }

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    // 搜索阶段第三方(vkeys)补到的无损直链优先
    if (song.playUrl !== '') {
      const cached: PlayInfo = { url: song.playUrl, format: song.format === '' ? 'mp3' : song.format, bitrate: 0 };
      return cached;
    }
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const parts: string[] = song.id.split('#');
    const mid: string = parts[0];
    const want: string = (parts.length > 1 && parts[1] !== '') ? parts[1] : 'M500';
    let link: string = await this.vkey(mid, want);
    if (link === '') {
      const lowers: string[] = ['M800', 'M500'];
      for (let i = 0; i < lowers.length; i++) {
        if (lowers[i] === want) {
          continue;
        }
        link = await this.vkey(mid, lowers[i]);
        if (link !== '') {
          break;
        }
      }
    }
    out.url = link;
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    const mid: string = song.id.split('#')[0];
    if (mid === '') {
      return empty;
    }
    const h: Record<string, string> = {};
    h['Referer'] = 'https://y.qq.com/portal/player.html';
    h['User-Agent'] = UA;
    const url: string = 'https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=' + mid +
      '&format=json&g_tk=5381&loginUin=0&hostUin=0&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq&needNewCode=0';
    const resp: HttpResult = await HttpClient.get(url, h);
    if (!resp.ok || resp.body === '') {
      return empty;
    }
    let p: QqLyricResp;
    try {
      p = JSON.parse(resp.body) as QqLyricResp;
    } catch (e) {
      return empty;
    }
    if (p.retcode !== 0 || p.lyric === undefined || p.lyric === '') {
      return empty;
    }
    const lrc: string = CryptoUtil.decodeUtf8(CryptoUtil.base64Decode(p.lyric));
    return LyricParser.parseLrc(lrc);
  }
}