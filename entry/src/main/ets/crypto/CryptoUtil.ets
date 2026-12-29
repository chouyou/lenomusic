import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/**
 * 通用加解密工具 —— 对应原 LenoMusic 的各音源 crypto 公共原语。
 *
 * 迁自源项目实现并做 ArkTS 化：
 *   - AES-128-CBC / PKCS7 : cryptoFramework.createCipher('AES128|CBC|PKCS7')（与 OpenSSL 一致）
 *   - MD5                 : cryptoFramework.createMd('MD5')
 *   - RSA 裸模幂 / PKCS1  : 原生 bigint（ArkTS 支持任意精度 bigint，已用金标验证算法）
 *   - base64 / hex / utf8 : @kit.ArkTS util
 *
 * 说明：RSA 走 bigint 自定义 modPow，是为精确复刻源项目“裸 RSA（网易）/PKCS#1 v1.5（QQ）”，
 *       cryptoFramework 的 RSA 需导入 ASN.1 公钥且带填充，不适用网易裸 RSA。
 */
export class CryptoUtil {
  // ==================== UTF-8 ====================
  static encodeUtf8(s: string): Uint8Array {
    return new util.TextEncoder().encodeInto(s);
  }

  static decodeUtf8(bytes: Uint8Array): string {
    return new util.TextDecoder().decodeToString(bytes);
  }

  // ==================== Base64 ====================
  static base64Encode(bytes: Uint8Array): string {
    return new util.Base64Helper().encodeToStringSync(bytes);
  }

  static base64Decode(s: string): Uint8Array {
    return new util.Base64Helper().decodeSync(s);
  }

  // ==================== Hex ====================
  static bytesToHex(bytes: Uint8Array): string {
    let out: string = '';
    for (let i = 0; i < bytes.length; i++) {
      const h: string = bytes[i].toString(16);
      out += h.length === 1 ? '0' + h : h;
    }
    return out;
  }

  static hexToBytes(hex: string): Uint8Array {
    const n: number = Math.floor(hex.length / 2);
    const out: Uint8Array = new Uint8Array(n);
    for (let i = 0; i < n; i++) {
      out[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
    }
    return out;
  }

  // ==================== AES-128-CBC / PKCS7 ====================
  static async aesCbcEncrypt(data: Uint8Array, key: Uint8Array, iv: Uint8Array): Promise<Uint8Array> {
    const gen: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator('AES128');
    const keyBlob: cryptoFramework.DataBlob = { data: key };
    const symKey: cryptoFramework.SymKey = await gen.convertKey(keyBlob);
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
    const ivSpec: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: { data: iv } };
    await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, ivSpec);
    const input: cryptoFramework.DataBlob = { data: data };
    const output: cryptoFramework.DataBlob = await cipher.doFinal(input);
    return output.data;
  }

  static async aesCbcDecrypt(data: Uint8Array, key: Uint8Array, iv: Uint8Array): Promise<Uint8Array> {
    const gen: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator('AES128');
    const keyBlob: cryptoFramework.DataBlob = { data: key };
    const symKey: cryptoFramework.SymKey = await gen.convertKey(keyBlob);
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
    const ivSpec: cryptoFramework.IvParamsSpec = { algName: 'IvParamsSpec', iv: { data: iv } };
    await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, ivSpec);
    const input: cryptoFramework.DataBlob = { data: data };
    const output: cryptoFramework.DataBlob = await cipher.doFinal(input);
    return output.data;
  }

  // ==================== MD5 ====================
  /** 返回小写十六进制 MD5 摘要 */
  static async md5Hex(data: Uint8Array): Promise<string> {
    const md: cryptoFramework.Md = cryptoFramework.createMd('MD5');
    const input: cryptoFramework.DataBlob = { data: data };
    await md.update(input);
    const digest: cryptoFramework.DataBlob = await md.digest();
    return CryptoUtil.bytesToHex(digest.data);
  }

  // ==================== BigInt ====================
  static hexToBigInt(hex: string): bigint {
    return hex.length === 0 ? 0n : BigInt('0x' + hex);
  }

  static bigIntToHex(value: bigint): string {
    return value.toString(16);
  }

  /** 模幂 base^exp mod mod（大端整数的快速幂） */
  static modPow(base: bigint, exp: bigint, mod: bigint): bigint {
    let result: bigint = 1n;
    let b: bigint = base % mod;
    let e: bigint = exp;
    while (e > 0n) {
      if ((e & 1n) === 1n) {
        result = (result * b) % mod;
      }
      b = (b * b) % mod;
      e = e >> 1n;
    }
    return result;
  }
}