import { Song, MusicSourceType } from '../model/Song';

/** 搜索结果 */
export interface SearchResult {
  source: MusicSourceType;
  keyword: string;
  page: number;
  songs: Song[];
}

/** 歌词行（LRC 解析后的结构化结果） */
export interface LyricLine {
  timeMs: number;
  text: string;
}

/** 播放直链信息 */
export interface PlayInfo {
  url: string;
  /** 音频格式，如 mp3 / flac / m4a */
  format: string;
  /** 码率 kbps */
  bitrate: number;
}

/**
 * 所有音源统一接口。
 * 原项目各 *_core 模块（netease/qq/kuwo/kugou/yinyueku）在鸿蒙侧各实现一个
 * NeteaseSource / QqSource / KuwoSource / KugouSource / YinyuekuSource。
 */
export interface IMusicSource {
  readonly sourceType: MusicSourceType;
  readonly displayName: string;

  search(keyword: string, page: number, limit: number): Promise<SearchResult>;

  getPlayInfo(song: Song): Promise<PlayInfo>;

  getLyric(song: Song): Promise<LyricLine[]>;
}