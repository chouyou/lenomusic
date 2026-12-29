import { avSession } from '@kit.AVSessionKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Song } from '../model/Song';
import { PlayStatus } from '../model/PlayState';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 媒体会话（AVSession）封装 —— 后台继续播放的关键。
 * 仅有长时任务（AUDIO_PLAYBACK）时，AVPlayer 切后台仍会被系统暂停；
 * 创建并激活 AVSession 后系统才会将其视为媒体应用放行后台音频，
 * 同时提供通知栏/锁屏/耳机按键的播放控制。
 */
export class AvSessionService {
  private session: avSession.AVSession | undefined = undefined;

  async init(context: common.UIAbilityContext): Promise<void> {
    try {
      this.session = await avSession.createAVSession(context, 'LenoMusicSession', 'audio');
      await this.session.activate();
      Logger.info(AppConstants.TAG, 'avsession activated');
    } catch (e) {
      const err = e as BusinessError;
      Logger.error(AppConstants.TAG, 'avsession init failed: ' + JSON.stringify(err));
    }
  }

  /** 设置当前播放歌曲元数据 */
  setMetadata(song: Song): void {
    if (this.session === undefined) {
      return;
    }
    const meta: avSession.AVMetadata = {
      assetId: song.id + '@' + song.source,
      title: song.name,
      artist: song.artist,
      album: song.album,
      duration: song.duration * 1000
    };
    this.session.setAVMetadata(meta).catch((e: BusinessError) => {
      Logger.warn(AppConstants.TAG, 'setAVMetadata failed');
    });
  }

  /** 同步播放状态到媒体会话（供通知栏/系统播放控制） */
  setPlaybackState(status: PlayStatus, positionMs: number, durationMs: number): void {
    if (this.session === undefined) {
      return;
    }
    let st: avSession.PlaybackState = avSession.PlaybackState.PLAYBACK_STATE_PAUSE;
    if (status === PlayStatus.PLAYING) {
      st = avSession.PlaybackState.PLAYBACK_STATE_PLAY;
    } else if (status === PlayStatus.PAUSED) {
      st = avSession.PlaybackState.PLAYBACK_STATE_PAUSE;
    } else if (status === PlayStatus.STOPPED) {
      st = avSession.PlaybackState.PLAYBACK_STATE_STOP;
    } else if (status === PlayStatus.COMPLETED) {
      st = avSession.PlaybackState.PLAYBACK_STATE_COMPLETED;
    } else if (status === PlayStatus.IDLE) {
      st = avSession.PlaybackState.PLAYBACK_STATE_IDLE;
    }
    const state: avSession.AVPlaybackState = {
      state: st,
      speed: 1,
      position: { elapsedTime: positionMs, updateTime: Date.now() },
      duration: durationMs
    };
    this.session.setAVPlaybackState(state).catch((e: BusinessError) => {
    });
  }

  /** 注册系统媒体控制命令回调 */
  registerController(onPlay: () => void, onPause: () => void, onStop: () => void,
    onNext: () => void, onPrev: () => void, onSeek: (ms: number) => void): void {
    if (this.session === undefined) {
      return;
    }
    this.session.on('play', onPlay);
    this.session.on('pause', onPause);
    this.session.on('stop', onStop);
    this.session.on('playNext', onNext);
    this.session.on('playPrevious', onPrev);
    this.session.on('seek', onSeek);
  }

  destroy(): void {
    if (this.session !== undefined) {
      this.session.destroy().catch((e: BusinessError) => {
      });
      this.session = undefined;
    }
  }
}