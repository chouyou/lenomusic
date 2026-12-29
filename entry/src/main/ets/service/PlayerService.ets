import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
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
  /** 单曲结束（真实 completed 或看门狗兜底）时回调一次，用于自动播放下一首 */
  private completedListener: (() => void) | undefined = undefined;
  /** 当前曲目的"结束"是否已处理，防止 completed 与看门狗重复触发切歌 */
  private endingHandled: boolean = false;
  /** 结尾看门狗定时器 id：部分网络流播到末尾会卡在 playing 不发 completed，需兜底检测 */
  private watchdogId: number = -1;
  private lastPos: number = -1;
  private lastPosTs: number = 0;
  /** 本地播放时打开的文件句柄（fdSrc 播放）；切歌/释放时关闭 */
  private localFile: fileIo.File | undefined = undefined;

  getState(): PlayState {
    return this.state;
  }

  setListener(cb: ((s: PlayState) => void) | undefined): void {
    this.listener = cb;
  }

  setErrorListener(cb: ((code: number, msg: string) => void) | undefined): void {
    this.errorListener = cb;
  }

  setCompletedListener(cb: (() => void) | undefined): void {
    this.completedListener = cb;
  }

  private notify(): void {
    if (this.listener !== undefined) {
      this.listener(this.state);
    }
  }

  private mapStatus(state: media.AVPlayerState): PlayStatus {
    if (state === 'idle') {
      return PlayStatus.IDLE;
    }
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

  /** 统一"本曲结束"处理：真实 completed 或看门狗兜底，均只触发一次 */
  private handleEnding(source: string): void {
    if (this.endingHandled) {
      return;
    }
    this.endingHandled = true;
    Logger.info(AppConstants.TAG, '[player] track end (' + source + ')');
    if (this.completedListener !== undefined) {
      this.completedListener();
    }
  }

  private startWatchdog(): void {
    if (this.watchdogId !== -1) {
      return;
    }
    this.watchdogId = setInterval(() => {
      this.watchdogTick();
    }, 500);
  }

  private stopWatchdog(): void {
    if (this.watchdogId !== -1) {
      clearInterval(this.watchdogId);
      this.watchdogId = -1;
    }
  }

  /**
   * 结尾看门狗：部分网络音频播到末尾时 AVPlayer 停在 playing、不发 completed。
   * 当进度已接近总时长（≤2s）且连续 2.5s 不再前进时，判定本曲结束并触发切歌。
   */
  private watchdogTick(): void {
    if (this.avPlayer === undefined) {
      return;
    }
    if (this.state.status !== PlayStatus.PLAYING) {
      this.lastPosTs = Date.now();
      return;
    }
    const dur: number = this.state.durationMs;
    const pos: number = this.state.positionMs;
    const now: number = Date.now();
    if (pos !== this.lastPos) {
      this.lastPos = pos;
      this.lastPosTs = now;
    }
    if (dur > 0 && pos >= dur - 2000 && (now - this.lastPosTs) > 2500) {
      Logger.info(AppConstants.TAG, '[watchdog] stuck at end pos=' + pos + ' dur=' + dur + ' -> next');
      this.lastPosTs = now;
      this.handleEnding('watchdog');
    }
  }

  private async ensure(): Promise<media.AVPlayer> {
    if (this.avPlayer !== undefined) {
      return this.avPlayer;
    }
    const p: media.AVPlayer = await media.createAVPlayer();
    p.on('stateChange', (state: media.AVPlayerState) => {
      this.state.status = this.mapStatus(state);
      Logger.info(AppConstants.TAG, '[player] stateChange=' + state + ' status=' + this.state.status);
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
      } else if (state === 'completed') {
        // 单曲自然播放结束（正常 completed 事件）
        this.handleEnding('completed');
      }
    });
    p.on('timeUpdate', (time: number) => {
      this.state.positionMs = time;
      this.notify();
    });
    p.on('durationUpdate', (duration: number) => {
      // 用播放器解析出的真实时长校正，供结尾看门狗判断使用
      if (duration > 0) {
        this.state.durationMs = duration;
      }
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

  /** 播放一个直链（先 stop+reset 回 idle 再设置 url → 支持播放中/播放结束后切歌） */
  async playUrl(url: string, durationMs: number): Promise<void> {
    // 新曲开始：重置"结束已处理"与看门狗状态
    this.endingHandled = false;
    this.lastPos = -1;
    const p: media.AVPlayer = await this.ensure();
    try {
      // 若处于 completed/playing 等状态，先 stop 再 reset，确保可靠回到 idle 后重新设置 url
      await p.stop();
    } catch (e) {
      // 已处于 idle/stopped 时 stop 可能抛错，忽略
    }
    try {
      await p.reset();
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'AVPlayer reset skipped (maybe idle)');
    }
    this.closeLocalFile();
    this.state.positionMs = 0;
    this.state.durationMs = durationMs;
    this.state.status = PlayStatus.IDLE;
    this.notify();
    p.url = url;
  }

  /** 播放本地文件（fdSrc），用于已下载/导入的本地歌曲，避免联网节省流量 */
  async playLocal(path: string, durationMs: number): Promise<void> {
    this.endingHandled = false;
    this.lastPos = -1;
    const p: media.AVPlayer = await this.ensure();
    try {
      await p.stop();
    } catch (e) {
      // 已处于 idle/stopped 时 stop 可能抛错，忽略
    }
    try {
      await p.reset();
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'AVPlayer reset skipped (maybe idle)');
    }
    this.closeLocalFile();
    this.state.positionMs = 0;
    this.state.durationMs = durationMs;
    this.state.status = PlayStatus.IDLE;
    this.notify();
    let opened: fileIo.File | undefined = undefined;
    try {
      opened = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    } catch (e) {
      Logger.error(AppConstants.TAG, 'open local file failed: ' + JSON.stringify(e));
    }
    if (opened === undefined) {
      throw new Error('打开本地文件失败');
    }
    this.localFile = opened;
    p.fdSrc = { fd: opened.fd };
  }

  private closeLocalFile(): void {
    if (this.localFile !== undefined) {
      try {
        fileIo.closeSync(this.localFile);
      } catch (e) {
        Logger.warn(AppConstants.TAG, 'close local file failed');
      }
      this.localFile = undefined;
    }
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
    this.stopWatchdog();
    this.closeLocalFile();
    if (this.avPlayer !== undefined) {
      await this.avPlayer.release();
      this.avPlayer = undefined;
    }
  }
}