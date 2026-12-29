import { request } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { IMusicSource } from '../net/MusicSource';
import { Song } from '../model/Song';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 下载服务 —— 基于 @kit.BasicServicesKit 的 request.downloadFile，重写源项目 dl_engine / dl_flow。
 * 流程：取直链(getPlayInfo) → request.downloadFile 下载到应用沙箱 filesDir。
 * TODO(断点续传/多任务队列/进度回调到 UI)：对齐源项目 dl_flow，M4 后完善。
 */
export class DownloadService {
  /** 下载到沙箱并返回落盘路径；失败抛错由调用方处理 */
  async downloadSong(context: common.UIAbilityContext, source: IMusicSource, song: Song): Promise<string> {
    const info = await source.getPlayInfo(song);
    if (info.url === '') {
      throw new Error('取直链失败: ' + song.name);
    }
    const safeName: string = DownloadService.safeFileName(song.name + ' - ' + song.artist) + '.' + info.format;
    const filePath: string = context.filesDir + '/' + safeName;
    const config: request.DownloadConfig = {
      url: info.url,
      filePath: filePath
    };
    const task: request.DownloadTask = await request.downloadFile(context, config);
    return new Promise<string>((resolve, reject) => {
      task.on('complete', () => {
        Logger.info(AppConstants.TAG, 'download complete: ' + filePath);
        resolve(filePath);
      });
      task.on('fail', (err: number) => {
        Logger.error(AppConstants.TAG, 'download fail code=' + err);
        reject(new Error('download fail: ' + err));
      });
    });
  }

  private static safeFileName(raw: string): string {
    const illegal: string = '\\/:*?"<>|';
    let out: string = '';
    for (let i = 0; i < raw.length; i++) {
      const c: string = raw.charAt(i);
      out += (illegal.indexOf(c) >= 0) ? '_' : c;
    }
    return out.trim();
  }
}