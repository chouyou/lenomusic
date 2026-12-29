import { common } from '@kit.AbilityKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Song } from '../model/Song';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

/**
 * 播放列表导入 / 导出服务。
 *  - 导出：调用系统文件保存选择器，让用户自选存储位置，写入以软件名称命名的 <AppName>.json。
 *  - 导入：调用系统文件选择器选择 json 文件，读取并解析为 Song 列表。
 * 文件读写均基于 @kit.CoreFileKit 的 fileIo，选择器基于 picker.DocumentViewPicker。
 * 说明：fileIo / TextDecoder 等 API 声明了可能抛异常，统一放入 try-catch 中显式处理，
 *       以满足 ArkTS 检查器的「Function may throw exceptions. Special handling is required.」要求。
 */
export class PlaylistIO {
  /** 导出播放列表为 JSON 文件；返回实际保存的 uri，用户取消时返回空串 */
  static async exportToFile(context: common.Context, songs: Song[]): Promise<string> {
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [AppConstants.APP_NAME + '.json'];
    options.fileSuffixChoices = ['.json'];
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    let uris: string[] = [];
    try {
      uris = await documentPicker.save(options);
    } catch (e) {
      // 用户取消保存或被关闭，视为无操作
      Logger.warn(AppConstants.TAG, 'export canceled: ' + JSON.stringify(e));
      return '';
    }
    if (uris === undefined || uris.length === 0) {
      return '';
    }
    const uri: string = uris[0];
    const json: string = JSON.stringify(songs);
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(uri,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, json);
      return uri;
    } catch (e) {
      Logger.error(AppConstants.TAG, 'write export file failed: ' + JSON.stringify(e));
      throw new Error('写入导出文件失败');
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (e2) {
          Logger.warn(AppConstants.TAG, 'close export file failed: ' + JSON.stringify(e2));
        }
      }
    }
  }

  /** 选择并导入 JSON 播放列表；用户取消或文件非法时返回空数组 */
  static async importFromFile(context: common.Context): Promise<Song[]> {
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['JSON|.json'];
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    let uris: string[] = [];
    try {
      uris = await documentPicker.select(options);
    } catch (e) {
      // 用户取消选择，视为无操作
      Logger.warn(AppConstants.TAG, 'import canceled: ' + JSON.stringify(e));
      return [];
    }
    if (uris === undefined || uris.length === 0) {
      return [];
    }
    const uri: string = uris[0];
    let text: string = '';
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(file.fd);
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      text = decoder.decodeToString(new Uint8Array(buf));
    } catch (e) {
      Logger.error(AppConstants.TAG, 'read import file failed: ' + JSON.stringify(e));
      return [];
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (e2) {
          Logger.warn(AppConstants.TAG, 'close import file failed: ' + JSON.stringify(e2));
        }
      }
    }
    return PlaylistIO.parseSongs(text);
  }

  /** 判断本地文件是否存在（对选择器 uri 用 openSync 探测；容错，异常按不存在处理） */
  private static localExists(path: string): boolean {
    let f: fileIo.File | undefined = undefined;
    try {
      f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      return true;
    } catch (e) {
      return false;
    } finally {
      if (f !== undefined) {
        try {
          fileIo.closeSync(f);
        } catch (e2) {
          Logger.warn(AppConstants.TAG, 'close probe file failed');
        }
      }
    }
  }

  /** 将 JSON 文本解析为 Song 列表（容错处理，跳过非法条目；本地歌曲文件不存在则跳过） */
  static parseSongs(text: string): Song[] {
    const list: Song[] = [];
    if (text === '') {
      return list;
    }
    try {
      const arr: Song[] = JSON.parse(text) as Song[];
      for (let i = 0; i < arr.length; i++) {
        const o: Song = arr[i];
        if (o === null || o === undefined || o.id === undefined || o.id === '') {
          continue;
        }
        const s: Song = new Song();
        s.id = o.id;
        s.name = o.name === undefined ? '' : o.name;
        s.artist = o.artist === undefined ? '' : o.artist;
        s.album = o.album === undefined ? '' : o.album;
        s.source = o.source;
        s.duration = o.duration === undefined ? 0 : o.duration;
        s.format = o.format === undefined ? '' : o.format;
        s.sizeBytes = o.sizeBytes === undefined ? 0 : o.sizeBytes;
        s.coverUrl = o.coverUrl === undefined ? '' : o.coverUrl;
        s.extra = o.extra === undefined ? '' : o.extra;
        s.localPath = o.localPath === undefined ? '' : o.localPath;
        // 本地歌曲：文件不存在则不导入这一首
        if (s.localPath !== '' && !PlaylistIO.localExists(s.localPath)) {
          continue;
        }
        s.selected = o.selected === true;
        list.push(s);
      }
    } catch (e) {
      Logger.warn(AppConstants.TAG, 'parse imported playlist failed');
    }
    return list;
  }
}
