import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from './Constants';

/**
 * 统一日志封装（原项目 printf/日志逻辑的鸿蒙化替代）。
 */
export class Logger {
  static debug(tag: string, message: string): void {
    hilog.debug(AppConstants.LOG_DOMAIN, tag, '%{public}s', message);
  }

  static info(tag: string, message: string): void {
    hilog.info(AppConstants.LOG_DOMAIN, tag, '%{public}s', message);
  }

  static warn(tag: string, message: string): void {
    hilog.warn(AppConstants.LOG_DOMAIN, tag, '%{public}s', message);
  }

  static error(tag: string, message: string): void {
    hilog.error(AppConstants.LOG_DOMAIN, tag, '%{public}s', message);
  }
}