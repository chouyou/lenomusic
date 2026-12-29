import { IMusicSource, SearchResult, PlayInfo, LyricLine } from './MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { HttpClient, HttpResult } from './HttpClient';
import { NeteaseCrypto } from '../crypto/NeteaseCrypto';
import { LyricParser } from '../common/LyricParser';
import { ThirdParty, FlacResult } from './ThirdParty';


/**
 * 网易云音乐音源 —— 忠实迁移自源项目 netease_core.leno / netease_lyric.leno。
 *
 * 请求全部走 weapi（加密见 NeteaseCrypto）：
 *   搜索   POST /weapi/search/get?csrf_token=
 *   直链   POST /weapi/song/enhance/player/url/v1?csrf_token=   （level=exhigh 即 320k mp3）
 *   歌词   POST /weapi/song/lyric?csrf_token=
 * 必带 Referer: https://music.163.com/ 与表单 Content-Type。
 */
const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const BASE: string = 'https://music.163.com';
const SEARCH_PATH: string = '/weapi/cloudsearch/pc?csrf_token=';
const URL_PATH: string = '/weapi/song/enhance/player/url/v1?csrf_token=';
const LYRIC_PATH: string = '/weapi/song/lyric/v1?csrf_token=';
const LEVEL: string = 'exhigh';

interface NeArtist {
  name: string;
}

interface NeAlbum {
  name: string;
  picUrl?: string;
}

interface NeSong {
  id: number;
  name: string;
  artists?: NeArtist[];
  ar?: NeArtist[];
  album?: NeAlbum;
  al?: NeAlbum;
  duration?: number;
  dt?: number;
}

interface NeSearchInner {
  songs?: NeSong[];
}

interface NeSearchResp {
  code?: number;
  result?: NeSearchInner;
}

interface NeUrlItem {
  id: number;
  url?: string;
  br?: number;
  size?: number;
}

interface NeUrlResp {
  code?: number;
  data?: NeUrlItem[];
}

interface NeLyricInner {
  lyric?: string;
}

interface NeLyricResp {
  code?: number;
  lrc?: NeLyricInner;
  tlyric?: NeLyricInner;
}

export class NeteaseSource implements IMusicSource {
  readonly sourceType: MusicSourceType = MusicSourceType.NETEASE;
  readonly displayName: string = '网易云音乐';

  private headers(): Record<string, string> {
    const h: Record<string, string> = {};
    h['Referer'] = BASE + '/';
    h['Content-Type'] = 'application/x-www-form-urlencoded';
    h['User-Agent'] = UA;
    return h;
  }

  private static joinArtists(d: NeSong): string {
    const arr: NeArtist[] | undefined = (d.artists !== undefined) ? d.artists : d.ar;
    if (arr === undefined) {
      return '';
    }
    let s: string = '';
    for (let i = 0; i < arr.length; i++) {
      if (i > 0) {
        s += '/';
      }
      s += arr[i].name;
    }
    return s;
  }

  private static albumName(d: NeSong): string {
    const al: NeAlbum | undefined = (d.album !== undefined) ? d.album : d.al;
    return al === undefined ? '' : al.name;
  }

  private static coverOf(d: NeSong): string {
    const al: NeAlbum | undefined = (d.album !== undefined) ? d.album : d.al;
    if (al === undefined || al.picUrl === undefined) {
      return '';
    }
    return al.picUrl;
  }

  async search(keyword: string, page: number, limit: number): Promise<SearchResult> {
    const out: SearchResult = {
      source: MusicSourceType.NETEASE,
      keyword: keyword,
      page: page,
      songs: []
    };
    const offset: number = (page - 1) * limit;
    const payload: string = '{"s":' + JSON.stringify(keyword) + ',"type":1,"limit":"' + limit +
      '","offset":"' + offset + '","total":true}';
    const body: string = await NeteaseCrypto.weapibody(payload);
    const resp: HttpResult = await HttpClient.post(BASE + SEARCH_PATH, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: NeSearchResp;
    try {
      parsed = JSON.parse(resp.body) as NeSearchResp;
    } catch (e) {
      return out;
    }
    const code: number = (parsed.code === undefined) ? -1 : parsed.code;
    if (code !== 200 || parsed.result === undefined || parsed.result.songs === undefined) {
      return out;
    }
    const songs: NeSong[] = parsed.result.songs;
    const list: Song[] = [];
    for (let i = 0; i < songs.length; i++) {
      const d: NeSong = songs[i];
      if (d.id === undefined || d.id === 0) {
        continue;
      }
      const s: Song = new Song();
      s.id = d.id.toString();
      s.name = d.name;
      s.artist = NeteaseSource.joinArtists(d);
      s.album = NeteaseSource.albumName(d);
      s.coverUrl = NeteaseSource.coverOf(d);
      s.source = MusicSourceType.NETEASE;
      let ms: number = (d.duration === undefined) ? 0 : d.duration;
      if (ms === 0) {
        ms = (d.dt === undefined) ? 0 : d.dt;
      }
      s.duration = Math.floor(ms / 1000);
      list.push(s);
    }
    await this.fillSizes(list);
    // 先探测网易第三方是否可用：失效则整体跳过，避免逐首空耗拖慢搜索
    if (await ThirdParty.probeNetease()) {
      await this.fillThirdParty(list);
    }
    out.songs = list;
    return out;
  }

  private async fillOneThirdParty(song: Song): Promise<void> {
    const r: FlacResult = await ThirdParty.neteaseFlac(song.id);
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

  // 批量取大小（源项目 batchsizes）：一次 url 请求把列表体积/可下性补齐；未登录恒 mp3
  private async fillSizes(list: Song[]): Promise<void> {
    if (list.length === 0) {
      return;
    }
    const ids: string[] = [];
    for (let i = 0; i < list.length; i++) {
      ids.push(list[i].id);
      list[i].format = 'mp3';
    }
    const payload: string = '{"ids":"[' + ids.join(',') + ']","level":"' + LEVEL + '","encodeType":"mp3"}';
    let body: string = '';
    try {
      body = await NeteaseCrypto.weapibody(payload);
    } catch (e) {
      return;
    }
    const resp: HttpResult = await HttpClient.post(BASE + URL_PATH, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return;
    }
    let parsed: NeUrlResp;
    try {
      parsed = JSON.parse(resp.body) as NeUrlResp;
    } catch (e) {
      return;
    }
    const data: NeUrlItem[] | undefined = parsed.data;
    if (data === undefined) {
      return;
    }
    const sizeMap: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < data.length; i++) {
      const it: NeUrlItem = data[i];
      if (it.id !== undefined && it.size !== undefined) {
        sizeMap.set(it.id.toString(), it.size);
      }
    }
    for (let i = 0; i < list.length; i++) {
      const sz: number | undefined = sizeMap.get(list[i].id);
      if (sz !== undefined) {
        list[i].sizeBytes = sz;
      }
    }
  }

  async getPlayInfo(song: Song): Promise<PlayInfo> {
    // 搜索阶段第三方补到的直链优先（避免二次取链、避免游客配额二次消耗）
    if (song.playUrl !== '') {
      const cached: PlayInfo = { url: song.playUrl, format: song.format === '' ? 'mp3' : song.format, bitrate: 0 };
      return cached;
    }
    const out: PlayInfo = { url: '', format: 'mp3', bitrate: 0 };
    const payload: string = '{"ids":"[' + song.id + ']","level":"' + LEVEL + '","encodeType":"mp3"}';
    const body: string = await NeteaseCrypto.weapibody(payload);
    const resp: HttpResult = await HttpClient.post(BASE + URL_PATH, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return out;
    }
    let parsed: NeUrlResp;
    try {
      parsed = JSON.parse(resp.body) as NeUrlResp;
    } catch (e) {
      return out;
    }
    const data: NeUrlItem[] | undefined = parsed.data;
    if (data === undefined) {
      return out;
    }
    for (let i = 0; i < data.length; i++) {
      if (data[i].id.toString() === song.id) {
        if (data[i].url !== undefined) {
          out.url = data[i].url as string;
        }
        if (data[i].br !== undefined) {
          out.bitrate = Math.floor((data[i].br as number) / 1000);
        }
        break;
      }
    }
    return out;
  }

  async getLyric(song: Song): Promise<LyricLine[]> {
    const empty: LyricLine[] = [];
    const payload: string = '{"id":"' + song.id +
      '","cp":false,"tv":0,"lv":0,"rv":0,"kv":0,"yv":0,"ytv":0,"yrv":0,"csrf_token":""}';
    const body: string = await NeteaseCrypto.weapibody(payload);
    const resp: HttpResult = await HttpClient.post(BASE + LYRIC_PATH, body, this.headers());
    if (!resp.ok || resp.body === '') {
      return empty;
    }
    let parsed: NeLyricResp;
    try {
      parsed = JSON.parse(resp.body) as NeLyricResp;
    } catch (e) {
      return empty;
    }
    if (parsed.lrc === undefined || parsed.lrc.lyric === undefined) {
      return empty;
    }
    // TODO(合并译文)：源项目会把 tlyric 按时间戳并进原文，此处先返回原文，M3 完善双语合并。
    return LyricParser.parseLrc(parsed.lrc.lyric);
  }
}