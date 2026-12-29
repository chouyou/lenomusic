import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PlayState, PlayStatus } from '../model/PlayState';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 播放服务 —— 基于 @kit.MediaKit 的 AVPlayer 重写源项目 player / dl_engine 播放内核。
 * 状态机见 PlayState；通过 setListener 把状态回推给 UI。
 * 播放流程：url 赋值 → initialized → prepare() → prepared → play()。
 */
export class PlayerService {
  private avPlayer: media.AVPlayer | undefined = undefined;
  private state: PlayState = new PlayState();
  private listener: ((s: PlayState) => void) | undefined = undefined;
  private errorListener: ((code: number, msg: string) => void) | undefined = undefined;

  getState(): PlayState {
    return this.state;
  }

  setListener(cb: ((s: PlayState) => void) | undefined): void {
    this.listener = cb;
  }

  setErrorListener(cb: ((code: number, msg: string) => void) | undefined): void {
    this.errorListener = cb;
  }

  private notify(): void {
    if (this.listener !== undefined) {
      this.listener(this.state);
    }
  }

  private mapStatus(state: media.AVPlayerState): PlayStatus {
    if (state === 'playing') {
      return PlayStatus.PLAYING;
    }
    if (state === 'paused') {
      return PlayStatus.PAUSED;
    }
    if (state === 'completed') {
      return PlayStatus.COMPLETED;
    }
    if (state === 'stopped') {
      return PlayStatus.STOPPED;
    }
    return this.state.status;
  }

  private async doPrepare(p: media.AVPlayer): Promise<void> {
    try {
      await p.prepare();
    } catch (e) {
      Logger.error(AppConstants.TAG, 'AVPlayer prepare failed: ' + JSON.stringify(e));
    }
  }

  private async doPlay(p: media.AVPlayer): Promise<void> {
    try {
      await p.play();
    } catch (e) {
      Logger.error(AppConstants.TAG, 'AVPlayer play failed: ' + JSON.stringify(e));
    }
  }

  private async ensure(): Promise<media.AVPlayer> {
    if (this.avPlayer !== undefined) {
      return this.avPlayer;
    }
    const p: media.AVPlayer = await media.createAVPlayer();
    p.on('stateChange', (state: media.AVPlayerState) => {
      this.state.status = this.mapStatus(state);
      this.notify();
      if (state === 'initialized') {
        // 关键：声明音频流类型为音乐，系统才会在后台放行本应用的音频播放
        try {
          p.audioRendererInfo = {
            usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
            rendererFlags: 0
          };
        } catch (e) {
          Logger.warn(AppConstants.TAG, 'set audioRendererInfo failed');
        }
        this.doPrepare(p);
      } else if (state === 'prepared') {
        this.doPlay(p);
      }
    });
    p.on('timeUpdate', (time: number) => {
      this.state.positionMs = time;
      this.notify();
    });
    p.on('error', (err: BusinessError) => {
      Logger.error(AppConstants.TAG, 'AVPlayer error: ' + JSON.stringify(err));
      this.state.status = PlayStatus.STOPPED;
      this.notify();
      if (this.errorListener !== undefined) {
        this.errorListener(err.code, err.message);
      }
    });
    this.avPlayer = p;
    return p;
  }

  /** 播放一个直链（先 reset 回 idle 再设置 url → 支持播放中切歌） */
  async playUrl(url: string, durationMs: number): Promise<void> {
    const p: media.AVPlayer = await this.ensure();
    try {
      await p.reset();
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'AVPlayer reset skipped (maybe idle)');
    }
    this.state.status = PlayStatus.IDLE;
    this.state.positionMs = 0;
    this.state.durationMs = durationMs;
    this.notify();
    p.url = url;
  }

  async pause(): Promise<void> {
    if (this.avPlayer !== undefined) {
      await this.avPlayer.pause();
    }
  }

  async resume(): Promise<void> {
    if (this.avPlayer !== undefined) {
      await this.avPlayer.play();
    }
  }

  seek(positionMs: number): void {
    if (this.avPlayer !== undefined) {
      this.avPlayer.seek(positionMs);
    }
  }

  setVolume(volume: number): void {
    if (this.avPlayer !== undefined) {
      this.avPlayer.setVolume(volume);
    }
  }

  async stop(): Promise<void> {
    if (this.avPlayer !== undefined) {
      await this.avPlayer.stop();
    }
  }

  async release(): Promise<void> {
    if (this.avPlayer !== undefined) {
      await this.avPlayer.release();
      this.avPlayer = undefined;
    }
  }
}