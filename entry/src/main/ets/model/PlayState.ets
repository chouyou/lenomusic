/**
 * 播放状态机，对应原 player / dl_engine 模块的播放内核状态。
 */
export enum PlayStatus {
  IDLE = 'idle',
  PLAYING = 'playing',
  PAUSED = 'paused',
  STOPPED = 'stopped',
  COMPLETED = 'completed'
}

export class PlayState {
  status: PlayStatus = PlayStatus.IDLE;
  /** 当前播放列表索引，-1 表示无 */
  currentIndex: number = -1;
  /** 当前播放进度，毫秒 */
  positionMs: number = 0;
  /** 当前歌曲总时长，毫秒 */
  durationMs: number = 0;
}