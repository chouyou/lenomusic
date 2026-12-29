import { common } from '@kit.AbilityKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { IMusicSource } from '../net/MusicSource';
import { Song, MusicSourceType } from '../model/Song';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

const DL_UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) ' +
  'Chrome/148.0.0.0 Safari/537.36';

/**
 * 下载服务 —— 让用户在系统"另存为"对话框里选择保存目录/文件名，直接流式下载到所选文件。
 * 流程：取直链(getPlayInfo) → DocumentViewPicker.save 选保存位置 → http.requestInStream 边下边写入 uri。
 * 不做缓存中转、不二次拷贝。返回保存的 uri；用户取消返回空串；失败抛错由调用方处理。
 */
export class DownloadService {
  async downloadSong(context: common.UIAbilityContext, source: IMusicSource, song: Song): Promise<string> {
    const info = await source.getPlayInfo(song);
    if (info.url === '') {
      throw new Error('取直链失败: ' + song.name);
    }
    const fmt: string = info.format === '' ? 'mp3' : info.format;
    const safeName: string = DownloadService.safeFileName(song.name + ' - ' + song.artist) + '.' + fmt;

    // 选择保存目录 / 文件名（系统"另存为"对话框，可浏览切换目标目录）
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [safeName];
    options.fileSuffixChoices = ['.' + fmt];
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    let uris: string[] = [];
    try {
      uris = await documentPicker.save(options);
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'download choose dir canceled: ' + JSON.stringify(e));
      return '';
    }
    if (uris === undefined || uris.length === 0) {
      return '';
    }
    const uri: string = uris[0];

    // 直接流式下载到所选文件
    await DownloadService.streamToUri(info.url, uri, DownloadService.referer(song.source));
    Logger.info(AppConstants.TAG, 'download complete: ' + uri);
    return uri;
  }

  /** 边下载边写入目标 uri；失败时清理不完整文件 */
  private static async streamToUri(url: string, uri: string, referer: string): Promise<void> {
    const header: Record<string, string> = {};
    header['User-Agent'] = DL_UA;
    if (referer !== '') {
      header['Referer'] = referer;
    }
    const httpRequest: http.HttpRequest = http.createHttp();
    const file: fileIo.File = fileIo.openSync(uri,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    let ok: boolean = false;
    try {
      await new Promise<void>((resolve, reject) => {
        httpRequest.on('dataReceive', (data: ArrayBuffer) => {
          try {
            fileIo.writeSync(file.fd, data);
          } catch (e) {
            reject(new Error('write file failed: ' + JSON.stringify(e)));
          }
        });
        httpRequest.on('dataEnd', () => {
          resolve();
        });
        httpRequest.requestInStream(url, {
          method: http.RequestMethod.GET,
          header: header,
          connectTimeout: 15000,
          readTimeout: 300000
        }).then((code: number) => {
          if (code !== 200) {
            reject(new Error('HTTP ' + code));
          }
        }).catch((err: Error) => {
          reject(err);
        });
      });
      ok = true;
    } finally {
      try {
        httpRequest.off('dataReceive');
        httpRequest.off('dataEnd');
      } catch (e) {
        Logger.warn(AppConstants.TAG, 'off http events failed: ' + JSON.stringify(e));
      }
      httpRequest.destroy();
      try {
        fileIo.closeSync(file);
      } catch (e) {
        Logger.warn(AppConstants.TAG, 'close download file failed: ' + JSON.stringify(e));
      }
      if (!ok) {
        try {
          fileIo.unlinkSync(uri);
        } catch (e) {
          Logger.warn(AppConstants.TAG, 'remove partial file failed: ' + JSON.stringify(e));
        }
      }
    }
  }

  private static referer(type: MusicSourceType): string {
    if (type === MusicSourceType.NETEASE) {
      return 'https://music.163.com/';
    }
    if (type === MusicSourceType.QQ) {
      return 'https://y.qq.com/';
    }
    if (type === MusicSourceType.KUWO) {
      return 'https://www.kuwo.cn/';
    }
    if (type === MusicSourceType.KUGOU) {
      return 'https://www.kugou.com/';
    }
    if (type === MusicSourceType.YINYUEKU) {
      return 'http://yinyueku.cn/';
    }
    return '';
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
