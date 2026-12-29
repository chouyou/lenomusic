import { LyricLine } from '../net/MusicSource';

/**
 * LRC 歌词解析器 —— 复用原项目各 *_lyric 模块的解析逻辑，统一为结构化 LyricLine[]。
 * 支持 [mm:ss.xx] / [mm:ss.xxx] 时间标签，忽略空行与无标签行。
 */
export class LyricParser {
  static parseLrc(lrc: string): LyricLine[] {
    const result: LyricLine[] = [];
    if (lrc === '') {
      return result;
    }
    const lineArr: string[] = lrc.split('\n');
    for (let i = 0; i < lineArr.length; i++) {
      const raw: string = lineArr[i].trim();
      if (raw.length === 0 || raw.charAt(0) !== '[') {
        continue;
      }
      const close: number = raw.indexOf(']');
      if (close < 0) {
        continue;
      }
      const tag: string = raw.substring(1, close);       // 形如 mm:ss.xx
      const text: string = raw.substring(close + 1).trim();
      if (text.length === 0) {
        continue;
      }
      const parts: string[] = tag.split(':');
      if (parts.length < 2) {
        continue;
      }
      const minute: number = Number(parts[0]);
      const secParts: string[] = parts[1].split('.');
      const second: number = Number(secParts[0]);
      let millis: number = 0;
      if (secParts.length > 1) {
        let frac: string = secParts[1];
        if (frac.length === 1) {
          frac = frac + '00';
        } else if (frac.length === 2) {
          frac = frac + '0';
        }
        millis = Number(frac.substring(0, 3));
      }
      if (isNaN(minute) || isNaN(second)) {
        continue;
      }
      const line: LyricLine = {
        timeMs: minute * 60000 + second * 1000 + millis,
        text: text
      };
      result.push(line);
    }
    result.sort((a: LyricLine, b: LyricLine) => a.timeMs - b.timeMs);
    return result;
  }
}