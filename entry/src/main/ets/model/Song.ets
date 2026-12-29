/**
 * 音源类型枚举。
 * 对应原 LenoMusic (LenoLang+SDL3) 中各 *_core 模块。
 */
export enum MusicSourceType {
  NETEASE = 'netease',
  QQ = 'qq',
  KUWO = 'kuwo',
  KUGOU = 'kugou',
  YINYUEKU = 'yinyueku'
}

/**
 * 统一歌曲模型。
 */
export class Song {
  id: string = '';
  name: string = '';
  artist: string = '';
  album: string = '';
  source: MusicSourceType = MusicSourceType.NETEASE;
  /** 时长，单位秒（0 表示未知，显示 --:--） */
  duration: number = 0;
  /** 格式，如 flac / mp3 / ogg / ape；空表示未知 */
  format: string = '';
  /** 文件大小，字节；0 表示未知 */
  sizeBytes: number = 0;
  /** UI 勾选（批量下载用） */
  selected: boolean = false;
  coverUrl: string = '';
  playUrl: string = '';
  extra: string = '';
}