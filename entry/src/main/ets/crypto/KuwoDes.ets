import { CryptoUtil } from './CryptoUtil';

/**
 * 酷我 DES 变体（encryptquery）—— 忠实迁移自源项目 kuwo_des.leno。
 *
 * 与标准 DES 的差异（源注释）：
 *   ① 密钥按小端解释，位序整体镜像；
 *   ② E / PC2 的 -1 位恰在每字节高 2 位 ⇒ 中间值每字节 ≤ 0x3F，sbox 可直接用字节值作下标。
 * 主体：encryptquery(query) = base64( crypt(utf8(query), mode=0) )。
 *
 * 金标（来自 kuwo_des.leno 末尾注释）：
 *   "A"                -> lRB6F4cFq24=
 *   "ABCDEFG"          -> c728gu5BkTk=
 *   "ABCDEFGH"         -> oPA67H8m9vRqY0iIU+Qd0Q==
 *   "ABCDEFGHI"        -> oPA67H8m9vSBuxSWuOFBNQ==
 *   "0123456789abcdef" -> dH2+2xud1kpIPHpNmEyB+2pjSIhT5B3R
 */
const SECRET_KEY_SONG: string = 'ylzsxkwm';
const MASK32: bigint = (1n << 32n) - 1n;
const MASK64: bigint = (1n << 64n) - 1n;
const ROTLS: number[] = [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1];
const ROTMASK: bigint[] = [0n, 0x100001n, 0x300003n];

const E: number[] = [
  31, 0, 1, 2, 3, 4, -1, -1, 3, 4, 5, 6, 7, 8, -1, -1,
  7, 8, 9, 10, 11, 12, -1, -1, 11, 12, 13, 14, 15, 16, -1, -1,
  15, 16, 17, 18, 19, 20, -1, -1, 19, 20, 21, 22, 23, 24, -1, -1,
  23, 24, 25, 26, 27, 28, -1, -1, 27, 28, 29, 30, 31, 30, -1, -1
];

const IP1: number[] = [
  39, 7, 47, 15, 55, 23, 63, 31, 38, 6, 46, 14, 54, 22, 62, 30,
  37, 5, 45, 13, 53, 21, 61, 29, 36, 4, 44, 12, 52, 20, 60, 28,
  35, 3, 43, 11, 51, 19, 59, 27, 34, 2, 42, 10, 50, 18, 58, 26,
  33, 1, 41, 9, 49, 17, 57, 25, 32, 0, 40, 8, 48, 16, 56, 24
];

const IP2: number[] = [
  57, 49, 41, 33, 25, 17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3,
  61, 53, 45, 37, 29, 21, 13, 5, 63, 55, 47, 39, 31, 23, 15, 7,
  56, 48, 40, 32, 24, 16, 8, 0, 58, 50, 42, 34, 26, 18, 10, 2,
  60, 52, 44, 36, 28, 20, 12, 4, 62, 54, 46, 38, 30, 22, 14, 6
];

const PBOX: number[] = [
  15, 6, 19, 20, 28, 11, 27, 16, 0, 14, 22, 25, 4, 17, 30, 9,
  1, 7, 23, 13, 31, 26, 2, 8, 18, 12, 29, 5, 21, 10, 3, 24
];

const PC1: number[] = [
  56, 48, 40, 32, 24, 16, 8, 0, 57, 49, 41, 33, 25, 17, 9, 1,
  58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35, 62, 54, 46, 38,
  30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 60, 52, 44, 36,
  28, 20, 12, 4, 27, 19, 11, 3
];

const PC2: number[] = [
  13, 16, 10, 23, 0, 4, -1, -1, 2, 27, 14, 5, 20, 9, -1, -1,
  22, 18, 11, 3, 25, 7, -1, -1, 15, 6, 26, 19, 12, 1, -1, -1,
  40, 51, 30, 36, 46, 54, -1, -1, 29, 39, 50, 44, 32, 47, -1, -1,
  43, 48, 38, 55, 33, 52, -1, -1, 45, 41, 49, 35, 28, 31, -1, -1
];

const SBOX: number[][] = [
  [14, 4, 3, 15, 2, 13, 5, 3, 13, 14, 6, 9, 11, 2, 0, 5, 4, 1, 10, 12, 15, 6, 9, 10, 1, 8, 12, 7, 8, 11, 7, 0, 0, 15, 10, 5, 14, 4, 9, 10, 7, 8, 12, 3, 13, 1, 3, 6, 15, 12, 6, 11, 2, 9, 5, 0, 4, 2, 11, 14, 1, 7, 8, 13],
  [15, 0, 9, 5, 6, 10, 12, 9, 8, 7, 2, 12, 3, 13, 5, 2, 1, 14, 7, 8, 11, 4, 0, 3, 14, 11, 13, 6, 4, 1, 10, 15, 3, 13, 12, 11, 15, 3, 6, 0, 4, 10, 1, 7, 8, 4, 11, 14, 13, 8, 0, 6, 2, 15, 9, 5, 7, 1, 10, 12, 14, 2, 5, 9],
  [10, 13, 1, 11, 6, 8, 11, 5, 9, 4, 12, 2, 15, 3, 2, 14, 0, 6, 13, 1, 3, 15, 4, 10, 14, 9, 7, 12, 5, 0, 8, 7, 13, 1, 2, 4, 3, 6, 12, 11, 0, 13, 5, 14, 6, 8, 15, 2, 7, 10, 8, 15, 4, 9, 11, 5, 9, 0, 14, 3, 10, 7, 1, 12],
  [7, 10, 1, 15, 0, 12, 11, 5, 14, 9, 8, 3, 9, 7, 4, 8, 13, 6, 2, 1, 6, 11, 12, 2, 3, 0, 5, 14, 10, 13, 15, 4, 13, 3, 4, 9, 6, 10, 1, 12, 11, 0, 2, 5, 0, 13, 14, 2, 8, 15, 7, 4, 15, 1, 10, 7, 5, 6, 12, 11, 3, 8, 9, 14],
  [2, 4, 8, 15, 7, 10, 13, 6, 4, 1, 3, 12, 11, 7, 14, 0, 12, 2, 5, 9, 10, 13, 0, 3, 1, 11, 15, 5, 6, 8, 9, 14, 14, 11, 5, 6, 4, 1, 3, 10, 2, 12, 15, 0, 13, 2, 8, 5, 11, 8, 0, 15, 7, 14, 9, 4, 12, 7, 10, 9, 1, 13, 6, 3],
  [12, 9, 0, 7, 9, 2, 14, 1, 10, 15, 3, 4, 6, 12, 5, 11, 1, 14, 13, 0, 2, 8, 7, 13, 15, 5, 4, 10, 8, 3, 11, 6, 10, 4, 6, 11, 7, 9, 0, 6, 4, 2, 13, 1, 9, 15, 3, 8, 15, 3, 1, 14, 12, 5, 11, 0, 2, 12, 14, 7, 5, 10, 8, 13],
  [4, 1, 3, 10, 15, 12, 5, 0, 2, 11, 9, 6, 8, 7, 6, 9, 11, 4, 12, 15, 0, 3, 10, 5, 14, 13, 7, 8, 13, 14, 1, 2, 13, 6, 14, 9, 4, 1, 2, 14, 11, 13, 5, 0, 1, 10, 8, 3, 0, 11, 3, 5, 9, 4, 15, 2, 7, 8, 12, 15, 10, 7, 6, 12],
  [13, 7, 10, 0, 6, 9, 5, 15, 8, 4, 3, 10, 11, 14, 12, 5, 2, 11, 9, 6, 15, 12, 0, 3, 4, 1, 14, 13, 1, 2, 7, 8, 1, 2, 12, 15, 10, 4, 0, 3, 13, 14, 6, 9, 7, 8, 9, 6, 15, 1, 5, 12, 3, 10, 14, 5, 8, 7, 11, 0, 4, 13, 2, 11]
];

export class KuwoDes {
  /** 位变换：表里第 p 位取自 value 的第 table[p] 位；table[p] < 0 丢弃 */
  private static shuffle(table: number[], bits: number, value: bigint): bigint {
    let out: bigint = 0n;
    for (let p = 0; p < bits; p++) {
      const src: number = table[p];
      if (src >= 0 && ((value >> BigInt(src)) & 1n) !== 0n) {
        out |= (1n << BigInt(p));
      }
    }
    return out & MASK64;
  }

  private static makeSubKeys(keyint: bigint, mode: number): bigint[] {
    const keys: bigint[] = [];
    let cv: bigint = KuwoDes.shuffle(PC1, 56, keyint);
    for (let i = 0; i < 16; i++) {
      const amt: number = ROTLS[i];
      const mask: bigint = ROTMASK[amt];
      cv = (((cv & mask) << BigInt(28 - amt)) | ((cv & (MASK64 - mask)) >> BigInt(amt))) & MASK64;
      keys.push(KuwoDes.shuffle(PC2, 64, cv));
    }
    if (mode === 1) {
      const reversed: bigint[] = [];
      for (let k = 15; k >= 0; k--) {
        reversed.push(keys[k]);
      }
      return reversed;
    }
    return keys;
  }

  private static des64(keys: bigint[], block: bigint): bigint {
    const permuted: bigint = KuwoDes.shuffle(IP2, 64, block);
    let h0: bigint = permuted & MASK32;
    let h1: bigint = (permuted >> 32n) & MASK32;
    for (let i = 0; i < 16; i++) {
      const mixed: bigint = KuwoDes.shuffle(E, 64, h1) ^ keys[i];
      let bits: bigint = 0n;
      for (let b = 7; b >= 0; b--) {
        const idx: number = Number((mixed >> BigInt(b * 8)) & 0xFFn);
        bits = (bits << 4n) | BigInt(SBOX[b][idx] & 15);
      }
      const newH0: bigint = h1;
      const newH1: bigint = (h0 ^ KuwoDes.shuffle(PBOX, 32, bits)) & MASK32;
      h0 = newH0;
      h1 = newH1;
    }
    const pre: bigint = ((h0 & MASK32) << 32n) | (h1 & MASK32);
    return KuwoDes.shuffle(IP1, 64, pre) & MASK64;
  }

  private static keyFromString(key: string): bigint {
    const bs: Uint8Array = CryptoUtil.encodeUtf8(key);
    let value: bigint = 0n;
    const n: number = Math.min(8, bs.length);
    for (let i = 0; i < n; i++) {
      value |= BigInt(bs[i] & 0xFF) << BigInt(i * 8);
    }
    return value & MASK64;
  }

  private static appendBytes(out: number[], value: bigint): void {
    for (let k = 0; k < 8; k++) {
      out.push(Number((value >> BigInt(k * 8)) & 0xFFn));
    }
  }

  private static cryptBytes(msg: Uint8Array, mode: number): Uint8Array {
    const keys: bigint[] = KuwoDes.makeSubKeys(KuwoDes.keyFromString(SECRET_KEY_SONG), mode);
    const out: number[] = [];
    const total: number = msg.length;
    const fullblocks: number = Math.floor(total / 8);
    for (let m = 0; m < fullblocks; m++) {
      let block: bigint = 0n;
      for (let i = 0; i < 8; i++) {
        block |= BigInt(msg[m * 8 + i] & 0xFF) << BigInt(i * 8);
      }
      KuwoDes.appendBytes(out, KuwoDes.des64(keys, block & MASK64));
    }
    if ((total % 8) !== 0 || mode === 0) {
      let tail: bigint = 0n;
      for (let i = 0; i < (total % 8); i++) {
        tail |= BigInt(msg[fullblocks * 8 + i] & 0xFF) << BigInt(i * 8);
      }
      KuwoDes.appendBytes(out, KuwoDes.des64(keys, tail & MASK64));
    }
    return new Uint8Array(out);
  }

  /** 对外：encryptquery(utf8) = base64(crypt(mode=0)) */
  static encryptquery(query: string): string {
    const bytes: Uint8Array = KuwoDes.cryptBytes(CryptoUtil.encodeUtf8(query), 0);
    return CryptoUtil.base64Encode(bytes);
  }
}