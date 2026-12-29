import { util } from '@kit.ArkTS';

/**
 * URL 百分号编码（UTF-8）。用于各音源 GET/POST 表单参数拼接。
 */
export class UrlUtil {
  static encodeComponent(s: string): string {
    const bytes: Uint8Array = new util.TextEncoder().encodeInto(s);
    let out: string = '';
    for (let i = 0; i < bytes.length; i++) {
      const b: number = bytes[i];
      const unreserved: boolean =
        (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) ||
          b === 45 || b === 46 || b === 95 || b === 126;
      if (unreserved) {
        out += String.fromCharCode(b);
      } else {
        const h: string = b.toString(16).toUpperCase();
        out += '%' + (h.length === 1 ? '0' + h : h);
      }
    }
    return out;
  }
}