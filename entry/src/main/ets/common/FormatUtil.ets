/**
 * 展示用格式化工具（对齐源项目 fmtsize / formatduration 口径）。
 */
export class FormatUtil {
  /** 字节数 → "35.02 MB" / "999 KB" / "1.02 GB"；<=0 返回空串 */
  static formatSize(bytes: number): string {
    if (bytes <= 0) {
      return '';
    }
    if (bytes >= 1073741824) {
      return FormatUtil.fixed2(bytes, 1073741824) + ' GB';
    }
    if (bytes >= 1048576) {
      return FormatUtil.fixed2(bytes, 1048576) + ' MB';
    }
    return Math.floor(bytes / 1024) + ' KB';
  }

  private static fixed2(nbytes: number, unit: number): string {
    const hundredths: number = Math.floor(nbytes * 100 / unit);
    const frac: number = hundredths % 100;
    return Math.floor(hundredths / 100) + '.' + (frac < 10 ? '0' + frac : frac.toString());
  }

  /** 秒 → "3:00" / "--:--" */
  static formatDuration(sec: number): string {
    if (sec <= 0) {
      return '--:--';
    }
    const m: number = Math.floor(sec / 60);
    const s: number = sec % 60;
    return m + ':' + (s < 10 ? '0' + s : s.toString());
  }
}