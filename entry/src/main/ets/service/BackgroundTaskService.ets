import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 后台播放长时任务封装 —— 基于 @kit.BackgroundTasksKit。
 * 音频播放时启动 AUDIO_PLAYBACK 长时任务，使应用切到后台后仍可继续播放。
 * 需在 module.json5 声明 KEEP_BACKGROUND_RUNNING 权限与 backgroundModes: ["audioPlayback"]。
 */
export class BackgroundTaskService {
  private context: common.UIAbilityContext | undefined = undefined;
  private running: boolean = false;

  init(context: common.UIAbilityContext): void {
    this.context = context;
  }

  /** 启动后台长时任务（幂等：已启动则忽略） */
  async start(): Promise<void> {
    if (this.running || this.context === undefined) {
      return;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, agent);
      this.running = true;
      Logger.info(AppConstants.TAG, 'background running started');
    } catch (e) {
      const err = e as BusinessError;
      Logger.error(AppConstants.TAG, 'startBackgroundRunning failed: ' + JSON.stringify(err));
    }
  }

  /** 停止后台长时任务 */
  async stop(): Promise<void> {
    if (!this.running || this.context === undefined) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
      this.running = false;
      Logger.info(AppConstants.TAG, 'background running stopped');
    } catch (e) {
      const err = e as BusinessError;
      Logger.error(AppConstants.TAG, 'stopBackgroundRunning failed: ' + JSON.stringify(err));
    }
  }
}