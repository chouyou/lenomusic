import { Song } from '../model/Song';
import { NeteaseSource } from '../net/NeteaseSource';
import { KugouSource } from '../net/KugouSource';
import { MiguSource } from '../net/MiguSource';
import { QqSource } from '../net/QqSource';

/**
 * 首页推荐聚合 —— 采用各站真实排行榜：
 *   网易云·热歌榜 + 酷狗·飙升榜 + 咪咕·全网热歌榜 + QQ·热歌榜，
 * 合并后按「歌名 + 主歌手」去重（同名同歌手保留体积更大的版本）。
 */
export class RecommendService {
  private netease: NeteaseSource = new NeteaseSource();
  private kugou: KugouSource = new KugouSource();
  private migu: MiguSource = new MiguSource();
  private qq: QqSource = new QqSource();

  async load(limitPerRank: number): Promise<Song[]> {
    const all: Song[] = [];
    const ne: Song[] = await RecommendService.safe(() => this.netease.getRank(limitPerRank));
    const kgRise: Song[] = await RecommendService.safe(() => this.kugou.getRank(6666, limitPerRank));
    const miguHot: Song[] = await RecommendService.safe(() => this.migu.getRank('83048887', limitPerRank));
    const qqHot: Song[] = await RecommendService.safe(() => this.qq.getRank(26, limitPerRank));
    RecommendService.append(all, ne);
    RecommendService.append(all, kgRise);
    RecommendService.append(all, miguHot);
    RecommendService.append(all, qqHot);
    return RecommendService.dedupe(all);
  }

  private static append(dst: Song[], src: Song[]): void {
    for (let i = 0; i < src.length; i++) {
      dst.push(src[i]);
    }
  }

  private static async safe(fn: () => Promise<Song[]>): Promise<Song[]> {
    try {
      return await fn();
    } catch (e) {
      return [];
    }
  }

  private static norm(s: string): string {
    let out: string = '';
    const low: string = s.toLowerCase();
    for (let i = 0; i < low.length; i++) {
      const c: string = low.charAt(i);
      if (c !== ' ' && c !== '\t' && c !== '(' && c !== ')' && c !== '（' && c !== '）' &&
        c !== '-' && c !== '·' && c !== '.') {
        out += c;
      }
    }
    return out;
  }

  private static primaryArtist(artist: string): string {
    const parts: string[] = artist.split('/');
    if (parts.length > 0) {
      const first: string | undefined = parts[0];
      if (first !== undefined) {
        return first;
      }
    }
    return artist;
  }

  private static dedupe(list: Song[]): Song[] {
    const map: Map<string, Song> = new Map<string, Song>();
    for (let i = 0; i < list.length; i++) {
      const s: Song = list[i];
      const key: string = RecommendService.norm(s.name) + '|' +
        RecommendService.norm(RecommendService.primaryArtist(s.artist));
      const exist: Song | undefined = map.get(key);
      if (exist === undefined || s.sizeBytes > exist.sizeBytes) {
        map.set(key, s);
      }
    }
    const out: Song[] = [];
    map.forEach((v: Song) => {
      out.push(v);
    });
    return out;
  }
}
